/**
 * Central, server-only configuration. Values are read lazily (at call time) so
 * tests can override process.env. Nothing here is ever sent to the browser or
 * the executor.
 */

export type Plan = "free" | "premium";
export type ProofMode = "profile_challenge" | "required" | "disabled";

export class ConfigError extends Error {
  constructor(public readonly variable: string, message?: string) {
    super(message ?? `Missing or invalid server configuration: ${variable}`);
    this.name = "ConfigError";
  }
}

export function env(name: string): string | undefined {
  const v = process.env[name];
  return v && v.trim() ? v.trim() : undefined;
}

export function intEnv(name: string, fallback: number): number {
  const v = env(name);
  if (v === undefined) return fallback;
  const n = Number(v);
  if (!Number.isInteger(n) || n < 0) throw new ConfigError(name, `${name} must be a non-negative integer`);
  return n;
}

/** Secrets must exist and have enough length. We never fabricate defaults. */
export function secret(name: string, minLength = 32): string {
  const v = env(name);
  if (!v || v.length < minLength) throw new ConfigError(name);
  return v;
}

export function proofMode(): ProofMode {
  const v = env("ROBLOX_IDENTITY_PROOF_MODE") ?? "required";
  if (v === "required" || v === "profile_challenge" || v === "disabled") return v;
  throw new ConfigError("ROBLOX_IDENTITY_PROOF_MODE", "ROBLOX_IDENTITY_PROOF_MODE must be profile_challenge|required|disabled");
}

/** Is a profile challenge mandatory to receive a license of this plan? */
export function proofRequiredFor(plan: Plan): boolean {
  const mode = proofMode();
  if (mode === "required") return true;
  if (mode === "profile_challenge") return plan === "premium";
  return false;
}

export function usageTimezone(): string {
  return env("USAGE_TIMEZONE") ?? "America/Sao_Paulo";
}

export interface PlanLimits {
  /** null = unlimited */
  dailyPlayLimit: number | null;
  historyLimit: number;
  favoritesLimit: number;
  communityAccess: boolean;
  /** license lifetime in days (null = no fixed expiry) */
  licenseTtlDays: number | null;
}

/** Defaults from env. Admin overrides (diplo_plan_settings) are merged in plans.ts. */
export function planDefaults(plan: Plan): PlanLimits {
  if (plan === "free") {
    return {
      dailyPlayLimit: intEnv("FREE_DAILY_PLAY_LIMIT", 100),
      historyLimit: intEnv("FREE_HISTORY_LIMIT", 10),
      favoritesLimit: intEnv("FREE_FAVORITES_LIMIT", 25),
      communityAccess: false,
      licenseTtlDays: 30,
    };
  }
  return {
    dailyPlayLimit: null,
    historyLimit: intEnv("PREMIUM_HISTORY_LIMIT", 200) || 200,
    favoritesLimit: intEnv("PREMIUM_FAVORITES_LIMIT", 500),
    communityAccess: true,
    licenseTtlDays: null,
  };
}

export const TIMINGS = {
  accessTokenSeconds: 10 * 60,
  maxActiveSessionsPerLicense: 3,
  deliveryTtlSeconds: 15 * 60,
  challengeTtlSeconds: 10 * 60,
  challengeMaxAttempts: 12,
  identityProofValiditySeconds: 30 * 60,
  playTicketTtlSeconds: 120,
  gamepassPositiveCacheSeconds: 5 * 60,
  gamepassNegativeCacheSeconds: 60,
  /** re-check Game Pass ownership of Premium licenses at most this often */
  premiumRevalidateSeconds: 6 * 60 * 60,
  /** if the revalidation is inconclusive, keep Premium only this long after last confirmed ownership */
  premiumGraceSeconds: 48 * 60 * 60,
} as const;

export function allowedOrigins(): string[] {
  const list: string[] = [];
  const site = env("NEXT_PUBLIC_SITE_URL");
  if (site) list.push(site.replace(/\/+$/, ""));
  const extra = env("ALLOWED_WEB_ORIGINS");
  if (extra) for (const o of extra.split(",")) if (o.trim()) list.push(o.trim().replace(/\/+$/, ""));
  return list;
}

export function gamepassConfig(): { gamepassId: string; url: string | null; apiKey: string | null } | null {
  const id = env("ROBLOX_PREMIUM_GAMEPASS_ID");
  if (!id || !/^[0-9]{1,18}$/.test(id)) return null;
  const url = env("ROBLOX_GAMEPASS_URL") ?? null;
  return { gamepassId: id, url, apiKey: env("ROBLOX_OPEN_CLOUD_API_KEY") ?? null };
}

/** The official purchase URL must point to roblox.com and contain the configured id. */
export function validatedGamepassUrl(): string | null {
  const cfg = gamepassConfig();
  if (!cfg || !cfg.url) return null;
  try {
    const u = new URL(cfg.url);
    const hostOk = u.protocol === "https:" && (u.hostname === "www.roblox.com" || u.hostname === "roblox.com");
    const idOk = new RegExp(`/(game-pass|catalog)/${cfg.gamepassId}(/|$)`).test(u.pathname);
    return hostOk && idOk ? u.toString() : null;
  } catch {
    return null;
  }
}
