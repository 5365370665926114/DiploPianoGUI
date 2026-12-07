import crypto from "node:crypto";
import { ConfigError, env, secret, type Plan } from "./config";

/* ---------- hashing (HMAC with dedicated secret + domain separation) ---------- */

export function hmacHex(purpose: string, data: string): string {
  return crypto.createHmac("sha256", secret("LICENSE_HASH_SECRET")).update(`${purpose}\u0000${data}`).digest("hex");
}

export function sha256Hex(data: string | Buffer): string {
  return crypto.createHash("sha256").update(data).digest("hex");
}

/* ---------- license keys ---------- */

const CROCKFORD = "0123456789ABCDEFGHJKMNPQRSTVWXYZ";
const RFC4648 = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";

export function base32(buf: Buffer, alphabet: string = CROCKFORD): string {
  let bits = 0;
  let value = 0;
  let out = "";
  for (const byte of buf) {
    value = (value << 8) | byte;
    bits += 8;
    while (bits >= 5) {
      out += alphabet[(value >>> (bits - 5)) & 31];
      bits -= 5;
    }
  }
  if (bits > 0) out += alphabet[(value << (5 - bits)) & 31];
  return out;
}

/** 32 random bytes = 256 bits of entropy, encoded in 13 groups of 4 chars (52 chars). */
export function generateLicenseKey(plan: Plan): { key: string; prefix: string } {
  const body = base32(crypto.randomBytes(32));
  const groups = body.match(/.{1,4}/g) ?? [];
  const key = `DPL-${plan.toUpperCase()}-${groups.join("-")}`;
  return { key, prefix: `DPL-${plan.toUpperCase()}-${groups[0]}` };
}

export function normalizeKey(raw: string): string {
  return raw.trim().toUpperCase().replace(/\s+/g, "");
}

export const LICENSE_KEY_REGEX = /^DPL-(FREE|PREMIUM)-([0-9A-HJKMNP-TV-Z]{4}-){12}[0-9A-HJKMNP-TV-Z]{4}$/;

export function hashLicenseKey(raw: string): string {
  return hmacHex("license-key", normalizeKey(raw));
}

export function randomToken(bytes = 24): string {
  return crypto.randomBytes(bytes).toString("base64url");
}

/* ---------- authenticated encryption for short-lived data ---------- */

function subKey(label: string): Buffer {
  const raw = env("LICENSE_ENCRYPTION_KEY");
  if (!raw) throw new ConfigError("LICENSE_ENCRYPTION_KEY");
  const master = Buffer.from(raw, "base64");
  if (master.length < 32) throw new ConfigError("LICENSE_ENCRYPTION_KEY", "LICENSE_ENCRYPTION_KEY must be >= 32 bytes, base64-encoded");
  return Buffer.from(crypto.hkdfSync("sha256", master, Buffer.alloc(0), `diplo:${label}`, 32));
}

export function encryptSecret(label: string, plaintext: string): string {
  const iv = crypto.randomBytes(12);
  const cipher = crypto.createCipheriv("aes-256-gcm", subKey(label), iv);
  const enc = Buffer.concat([cipher.update(plaintext, "utf8"), cipher.final()]);
  return ["v1", iv.toString("base64url"), cipher.getAuthTag().toString("base64url"), enc.toString("base64url")].join(".");
}

export function decryptSecret(label: string, blob: string): string {
  const [v, iv, tag, data] = blob.split(".");
  if (v !== "v1" || !iv || !tag || !data) throw new Error("bad ciphertext");
  const d = crypto.createDecipheriv("aes-256-gcm", subKey(label), Buffer.from(iv, "base64url"));
  d.setAuthTag(Buffer.from(tag, "base64url"));
  return Buffer.concat([d.update(Buffer.from(data, "base64url")), d.final()]).toString("utf8");
}

/* ---------- signed tokens (separate secrets per purpose) ---------- */

export function signPayload(secretName: "LICENSE_TOKEN_SECRET" | "ADMIN_AUTH_SECRET", payload: Record<string, unknown>): string {
  const body = Buffer.from(JSON.stringify(payload)).toString("base64url");
  const sig = crypto.createHmac("sha256", secret(secretName)).update(`v1.${body}`).digest("base64url");
  return `v1.${body}.${sig}`;
}

export function verifyPayload<T = Record<string, unknown>>(secretName: "LICENSE_TOKEN_SECRET" | "ADMIN_AUTH_SECRET", token: string): T | null {
  const parts = token.split(".");
  if (parts.length !== 3 || parts[0] !== "v1") return null;
  const expected = crypto.createHmac("sha256", secret(secretName)).update(`v1.${parts[1]}`).digest();
  let given: Buffer;
  try {
    given = Buffer.from(parts[2], "base64url");
  } catch {
    return null;
  }
  // canonical encoding only: reject alternative base64url spellings of the same bytes
  if (given.toString("base64url") !== parts[2]) return null;
  if (given.length !== expected.length || !crypto.timingSafeEqual(given, expected)) return null;
  try {
    return JSON.parse(Buffer.from(parts[1], "base64url").toString("utf8")) as T;
  } catch {
    return null;
  }
}

/* ---------- admin passwords (scrypt) & TOTP (RFC 6238) ---------- */

export function hashPassword(password: string): string {
  const salt = crypto.randomBytes(16);
  const hash = crypto.scryptSync(password, salt, 64, { N: 16384, r: 8, p: 1 });
  return `scrypt$${salt.toString("base64url")}$${hash.toString("base64url")}`;
}

export function verifyPassword(password: string, stored: string): boolean {
  const [alg, s, h] = stored.split("$");
  if (alg !== "scrypt" || !s || !h) return false;
  const expected = Buffer.from(h, "base64url");
  const actual = crypto.scryptSync(password, Buffer.from(s, "base64url"), expected.length, { N: 16384, r: 8, p: 1 });
  return crypto.timingSafeEqual(actual, expected);
}

export function generateTotpSecret(): string {
  return base32(crypto.randomBytes(20), RFC4648); // authenticator apps expect RFC 4648
}

function base32Decode(s: string): Buffer {
  let bits = 0;
  let value = 0;
  const out: number[] = [];
  for (const ch of s.toUpperCase()) {
    const idx = RFC4648.indexOf(ch);
    if (idx < 0) continue;
    value = (value << 5) | idx;
    bits += 5;
    if (bits >= 8) {
      out.push((value >>> (bits - 8)) & 255);
      bits -= 8;
    }
  }
  return Buffer.from(out);
}

export function totpCode(secretB32: string, atMs: number): string {
  const counter = Math.floor(atMs / 1000 / 30);
  const buf = Buffer.alloc(8);
  buf.writeBigUInt64BE(BigInt(counter));
  const h = crypto.createHmac("sha1", base32Decode(secretB32)).update(buf).digest();
  const off = h[h.length - 1] & 0xf;
  const code = ((h[off] & 0x7f) << 24) | (h[off + 1] << 16) | (h[off + 2] << 8) | h[off + 3];
  return String(code % 1_000_000).padStart(6, "0");
}

export function verifyTotp(secretB32: string, code: string, nowMs = Date.now()): boolean {
  if (!/^[0-9]{6}$/.test(code)) return false;
  for (const drift of [-30_000, 0, 30_000]) {
    const expected = totpCode(secretB32, nowMs + drift);
    if (crypto.timingSafeEqual(Buffer.from(expected), Buffer.from(code))) return true;
  }
  return false;
}
