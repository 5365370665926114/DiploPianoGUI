/**
 * Executor client tests.
 *  1. Static: the bundle parses as Lua, is self-contained, and has no forbidden patterns.
 *  2. Smoke: the REAL bundle is executed in a Lua VM (fengari) against a Roblox/executor mock
 *     (tests/lua/*.lua). This verifies control flow only; it is NOT a substitute for testing in real executors.
 * Run: node executor/build.mjs && npx tsx --test tests/executor.test.ts
 */
import assert from "node:assert/strict";
import { createRequire } from "node:module";
import { readFileSync } from "node:fs";
import { describe, it } from "node:test";
import path from "node:path";

const require = createRequire(import.meta.url);
const luaparse = require("luaparse");
const fengari = require("fengari");
const { lua, lauxlib, lualib, to_luastring, to_jsstring } = fengari;

const root = process.cwd();
const bundleRaw = readFileSync(path.join(root, "executor/dist/DiploPianoGUI.lua"), "utf8");
const bundle = bundleRaw.split("__DIPLO_API_BASE__").join("https://portal.test");

describe("executor bundle (static)", () => {
  it("parses as Lua and is a single self-contained file", () => {
    luaparse.parse(bundleRaw, { luaVersion: "5.1" });
    assert.ok(bundleRaw.includes("__mods[\"Bootstrap\"]"));
    assert.ok(!/\brequire\s*\(\s*script/.test(bundleRaw));
  });
  it("contains no remote code loading, Studio-only dependencies, secrets or cookie access", () => {
    for (const re of [/loadstring/, /HttpGet/, /StarterGui|StarterPlayer|ReplicatedStorage|ServerScriptService|ServerStorage/, /ROBLOSECURITY/i, /x-api-key/i, /webhook/i, /discord\.com/i]) {
      assert.ok(!re.test(bundleRaw), `forbidden pattern ${re}`);
    }
  });
  it("embeds no third-party URLs (only the portal origin is ever contacted)", () => {
    const urls = [...bundleRaw.matchAll(/https?:\/\/[^\s"')]+/g)].map((m) => m[0]);
    for (const u of urls) assert.ok(/^http:\/\/(localhost|127)/.test(u) || u === "https://", `unexpected URL in bundle: ${u}`);
  });
  it("keeps the placeholder when not configured (client refuses to run unconfigured)", () => {
    assert.ok(bundleRaw.includes("__DIPLO_API_BASE__"));
  });
});

describe("executor bundle (smoke in Lua VM with Roblox mock)", () => {
  it("passes the full scenario", () => {
    const L = lauxlib.luaL_newstate();
    lualib.luaL_openlibs(L);
    const exec = (code: string, name: string) => {
      const buf = to_luastring(code);
      if (lauxlib.luaL_loadbuffer(L, buf, buf.length, to_luastring(`=${name}`)) !== lua.LUA_OK) {
        throw new Error(`load ${name}: ${to_jsstring(lua.lua_tostring(L, -1))}`);
      }
      if (lua.lua_pcall(L, 0, 1, 0) !== lua.LUA_OK) {
        throw new Error(`run ${name}: ${to_jsstring(lua.lua_tostring(L, -1))}`);
      }
    };
    exec(readFileSync(path.join(root, "tests/lua/roblox_mock.lua"), "utf8"), "mock");
    lua.lua_pop(L, 1);
    lua.lua_pushstring(L, to_luastring(bundle));
    lua.lua_setglobal(L, to_luastring("BUNDLE"));
    exec(readFileSync(path.join(root, "tests/lua/scenario.lua"), "utf8"), "scenario");
    const report = to_jsstring(lua.lua_tostring(L, -1));
    console.log(report);
    const failures = report.split("\n").filter((l: string) => l.startsWith("FAIL"));
    assert.deepEqual(failures, []);
    assert.ok(report.split("\n").filter((l: string) => l.startsWith("PASS")).length >= 25);
  });
});
