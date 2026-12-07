import { eq } from "drizzle-orm";
import { db } from "@/db";
import { admins } from "@/db/schema";
import { decryptSecret, encryptSecret, hashPassword, signPayload, verifyPayload, verifyPassword, verifyTotp } from "./crypto";
import { ApiError } from "./http";
import { logEvent } from "./licenses";

export const ADMIN_COOKIE = "dp_admin";
const SESSION_SECONDS = 2 * 60 * 60;

export type AdminRole = "owner" | "admin" | "viewer";
export interface AdminCtx {
  id: string;
  username: string;
  role: AdminRole;
}

// used to equalise timing when the user does not exist
const DUMMY_HASH = hashPassword("dummy-password-for-timing");

export async function adminLogin(username: string, password: string, totp: string): Promise<{ cookie: string; admin: AdminCtx }> {
  const [row] = await db.select().from(admins).where(eq(admins.username, username.toLowerCase())).limit(1);
  const passOk = verifyPassword(password, row?.passwordHash ?? DUMMY_HASH);
  let totpOk = false;
  if (row) {
    try {
      totpOk = verifyTotp(decryptSecret("admin-totp", row.totpSecretEnc), totp);
    } catch {
      totpOk = false;
    }
  }
  if (!row || !passOk || !totpOk) {
    await logEvent("admin.login_failed", { metadata: { username: username.slice(0, 32) } });
    throw new ApiError(401, "INVALID_CREDENTIALS", "Invalid credentials or code.");
  }
  const exp = Math.floor(Date.now() / 1000) + SESSION_SECONDS;
  const token = signPayload("ADMIN_AUTH_SECRET", { aid: row.id, exp });
  await logEvent("admin.login", { metadata: { admin: row.username } });
  return { cookie: token, admin: { id: row.id, username: row.username, role: row.role as AdminRole } };
}

export function adminCookieHeader(token: string | null): string {
  const secure = process.env.NODE_ENV === "production" ? "; Secure" : "";
  if (token === null) return `${ADMIN_COOKIE}=; Path=/api/admin; HttpOnly; SameSite=Strict; Max-Age=0${secure}`;
  return `${ADMIN_COOKIE}=${token}; Path=/api/admin; HttpOnly; SameSite=Strict; Max-Age=${SESSION_SECONDS}${secure}`;
}

function readCookie(req: Request, name: string): string | null {
  const raw = req.headers.get("cookie");
  if (!raw) return null;
  for (const part of raw.split(";")) {
    const [k, ...v] = part.trim().split("=");
    if (k === name) return v.join("=");
  }
  return null;
}

/** Verifies the signed cookie AND re-reads the admin row (role is never taken from the client). */
export async function requireAdmin(req: Request, minRole: AdminRole = "viewer"): Promise<AdminCtx> {
  const token = readCookie(req, ADMIN_COOKIE);
  const p = token ? verifyPayload<{ aid: string; exp: number }>("ADMIN_AUTH_SECRET", token) : null;
  if (!p || typeof p.exp !== "number" || p.exp * 1000 <= Date.now()) throw new ApiError(401, "ADMIN_AUTH_REQUIRED", "Admin authentication required.");
  const [row] = await db.select().from(admins).where(eq(admins.id, p.aid)).limit(1);
  if (!row) throw new ApiError(401, "ADMIN_AUTH_REQUIRED", "Admin authentication required.");
  const rank: Record<AdminRole, number> = { viewer: 1, admin: 2, owner: 3 };
  if (rank[row.role as AdminRole] < rank[minRole]) throw new ApiError(403, "FORBIDDEN", "Insufficient role.");
  return { id: row.id, username: row.username, role: row.role as AdminRole };
}

export async function createAdmin(username: string, password: string, totpSecret: string, role: AdminRole = "owner") {
  await db.insert(admins).values({
    username: username.toLowerCase(),
    passwordHash: hashPassword(password),
    totpSecretEnc: encryptSecret("admin-totp", totpSecret),
    role,
  });
}
