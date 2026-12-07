import { and, desc, eq, gt, isNull, sql } from "drizzle-orm";
import { db } from "@/db";
import { identityChallenges, robloxAccounts } from "@/db/schema";
import { proofRequiredFor, TIMINGS, type Plan } from "./config";
import { base32, hmacHex } from "./crypto";
import { ApiError } from "./http";
import { fetchProfileDescription } from "./roblox";
import { randomBytes } from "node:crypto";

export function newNonce(): string {
  const raw = base32(randomBytes(10)); // 80 bits, 16 chars
  return `DIPLO-${raw.slice(0, 4)}-${raw.slice(4, 8)}-${raw.slice(8, 12)}-${raw.slice(12, 16)}`;
}

const NONCE_RE = /^DIPLO-[0-9A-HJKMNP-TV-Z]{4}(-[0-9A-HJKMNP-TV-Z]{4}){3}$/;
export function isNonce(v: string): boolean {
  return NONCE_RE.test(v);
}

/** Creates a single-use nonce and invalidates older pending challenges of the same user. */
export async function createChallenge(userId: number, now = new Date()): Promise<{ nonce: string; expiresAt: Date }> {
  const nonce = newNonce();
  const expiresAt = new Date(now.getTime() + TIMINGS.challengeTtlSeconds * 1000);
  await db.transaction(async (tx) => {
    await tx
      .update(identityChallenges)
      .set({ expiresAt: now })
      .where(and(eq(identityChallenges.robloxUserId, userId), isNull(identityChallenges.consumedAt), gt(identityChallenges.expiresAt, now)));
    await tx.insert(identityChallenges).values({
      robloxUserId: userId,
      challengeHash: hmacHex("challenge", nonce),
      expiresAt,
    });
  });
  return { nonce, expiresAt };
}

export async function verifyChallenge(userId: number, nonce: string, now = new Date()): Promise<{ verifiedAt: Date }> {
  if (!isNonce(nonce)) throw new ApiError(400, "VALIDATION_ERROR", "Invalid challenge code.");
  const hash = hmacHex("challenge", nonce);
  const [ch] = await db
    .select()
    .from(identityChallenges)
    .where(and(eq(identityChallenges.challengeHash, hash), eq(identityChallenges.robloxUserId, userId)))
    .limit(1);
  if (!ch) throw new ApiError(404, "CHALLENGE_NOT_FOUND", "Challenge not found for this account. Create a new one.");
  if (ch.consumedAt) throw new ApiError(409, "CHALLENGE_ALREADY_USED", "This code was already used. Create a new one.");
  if (ch.expiresAt <= now) throw new ApiError(410, "CHALLENGE_EXPIRED", "This code expired. Create a new one.");
  if (ch.attemptCount >= TIMINGS.challengeMaxAttempts) {
    throw new ApiError(429, "CHALLENGE_TOO_MANY_ATTEMPTS", "Too many attempts for this code. Create a new one.");
  }
  await db.update(identityChallenges).set({ attemptCount: sql`${identityChallenges.attemptCount} + 1` }).where(eq(identityChallenges.id, ch.id));

  const description = await fetchProfileDescription(userId);
  if (description === null) {
    throw new ApiError(
      422,
      "PROFILE_DESCRIPTION_UNAVAILABLE",
      "Roblox did not expose your profile description (private or unavailable). Account ownership cannot be proven this way; try again later.",
    );
  }
  if (!description.includes(nonce)) {
    throw new ApiError(422, "CHALLENGE_NOT_IN_PROFILE", "The code was not found in your public profile description yet.");
  }
  // atomic single-use consumption
  const consumed = await db
    .update(identityChallenges)
    .set({ consumedAt: now })
    .where(and(eq(identityChallenges.id, ch.id), isNull(identityChallenges.consumedAt)))
    .returning({ id: identityChallenges.id });
  if (consumed.length === 0) throw new ApiError(409, "CHALLENGE_ALREADY_USED", "This code was already used. Create a new one.");
  await db
    .update(robloxAccounts)
    .set({ identityVerifiedAt: now, identityProofMethod: "profile_challenge", updatedAt: now })
    .where(eq(robloxAccounts.robloxUserId, userId));
  return { verifiedAt: now };
}

export async function hasRecentProof(userId: number, now = new Date()): Promise<boolean> {
  const [acc] = await db
    .select({ at: robloxAccounts.identityVerifiedAt })
    .from(robloxAccounts)
    .where(eq(robloxAccounts.robloxUserId, userId))
    .orderBy(desc(robloxAccounts.updatedAt))
    .limit(1);
  if (!acc?.at) return false;
  return now.getTime() - acc.at.getTime() <= TIMINGS.identityProofValiditySeconds * 1000;
}

/** Throws 403 when the configured mode demands a recent proof for this plan. */
export async function assertIdentityProof(userId: number, plan: Plan, now = new Date()): Promise<"profile_challenge" | "unverified"> {
  const proven = await hasRecentProof(userId, now);
  if (proofRequiredFor(plan) && !proven) {
    throw new ApiError(403, "IDENTITY_PROOF_REQUIRED", "Prove control of this Roblox account first (profile code).");
  }
  return proven ? "profile_challenge" : "unverified";
}
