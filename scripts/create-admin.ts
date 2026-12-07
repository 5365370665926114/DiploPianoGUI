/**
 * Creates (or prints instructions for) an administrator with password + TOTP (MFA).
 * Usage:  npx tsx scripts/create-admin.ts <username> [owner|admin|viewer]
 * The password and TOTP secret are generated here and printed ONCE. Store them in a password manager.
 */
import "dotenv/config";
import { randomBytes } from "node:crypto";
import { createAdmin } from "../src/server/admin";
import { generateTotpSecret } from "../src/server/crypto";
import { pool } from "../src/db";

async function main() {
  const username = process.argv[2];
  const role = (process.argv[3] ?? "owner") as "owner" | "admin" | "viewer";
  if (!username || !["owner", "admin", "viewer"].includes(role)) {
    console.error("Usage: npx tsx scripts/create-admin.ts <username> [owner|admin|viewer]");
    process.exit(1);
  }
  const password = randomBytes(18).toString("base64url");
  const totp = generateTotpSecret();
  await createAdmin(username, password, totp, role);
  console.log(`Admin created: ${username} (${role})`);
  console.log(`Password:    ${password}`);
  console.log(`TOTP secret: ${totp}   (add to an authenticator app: otpauth://totp/DiploPiano:${username}?secret=${totp}&issuer=DiploPiano)`);
  await pool.end();
}
main().catch((e) => {
  console.error(e instanceof Error ? e.message : e);
  process.exit(1);
});
