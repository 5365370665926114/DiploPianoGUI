#!/usr/bin/env node
/**
 * Bundles executor/src/** into ONE standalone Luau file: executor/dist/DiploPianoGUI.lua
 *   node executor/build.mjs                       (placeholder API base; the portal fills it on download)
 *   DIPLO_API_BASE=https://your.site node executor/build.mjs
 *
 * The build also: syntax-checks every module and the bundle (luaparse), and fails on patterns that
 * must never appear in the executor client (remote code loading, Studio-only dependencies...).
 */
import { createHash } from "node:crypto";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import luaparse from "luaparse";

const root = path.dirname(fileURLToPath(import.meta.url));
const src = path.join(root, "src");
const ORDER = [
  "config", "modules/Signal", "modules/Cleanup", "modules/Theme", "modules/RuntimeCapabilities",
  "modules/Settings", "modules/ApiClient", "modules/LicenseManager", "modules/MusicCatalog",
  "modules/Favorites", "modules/History", "modules/MusicPlayer", "modules/Components",
  "modules/Notifications", "modules/Navigation", "modules/Interface", "modules/Pages",
  "engine/OriginalPiano", "modules/Bootstrap",
];
const FORBIDDEN = [
  [/\bloadstring\b/, "loadstring (remote/dynamic code)"],
  [/\bHttpGet\b/, "HttpGet"],
  [/\bStarterGui\b|\bStarterPlayer\b|\bReplicatedStorage\b|\bServerScriptService\b|\bServerStorage\b/, "Studio-only service"],
  [/require\s*\(\s*script/, "require(script...)"],
  [/ROBLOSECURITY|\.ROBLOSECURITY/i, "cookie access"],
  [/OPEN_CLOUD|x-api-key/i, "server secret reference"],
];

function check(name, code) {
  try {
    luaparse.parse(code, { luaVersion: "5.1" });
  } catch (e) {
    console.error(`Syntax error in ${name}: ${e.message}`);
    process.exit(1);
  }
  for (const [re, label] of FORBIDDEN) {
    if (re.test(code)) {
      console.error(`Forbidden pattern in ${name}: ${label}`);
      process.exit(1);
    }
  }
}

let apiBase = process.env.DIPLO_API_BASE?.replace(/\/+$/, "");
if (apiBase && !/^https:\/\/[A-Za-z0-9.-]+(:\d+)?$/.test(apiBase) && !/^http:\/\/localhost(:\d+)?$/.test(apiBase)) {
  console.error("DIPLO_API_BASE must be an https origin (or http://localhost)");
  process.exit(1);
}

const parts = [];
for (const name of ORDER) {
  const modName = path.basename(name);
  let code = readFileSync(path.join(src, `${name}.lua`), "utf8");
  if (modName === "config" && apiBase) code = code.replace("__DIPLO_API_BASE__", apiBase);
  check(name, code);
  parts.push(`__mods[${JSON.stringify(modName)}] = function(require)\n${code}\nend\n`);
}
const entry = readFileSync(path.join(src, "DiploPianoGUI.lua"), "utf8");
check("DiploPianoGUI", entry);

const version = /Version = "([^"]+)"/.exec(readFileSync(path.join(src, "config.lua"), "utf8"))?.[1] ?? "dev";
const bundle = `--[[
  DiploPianoGUI v${version}  -  standalone executor script (single file, no Roblox Studio required)
  Run it directly in your Roblox executor. It builds its whole interface at runtime.
  It does NOT load remote code. Network use: only the DiploPiano portal API (license + music services).
  Third-party UI libraries: none embedded (see executor/third_party/NOTICE.md).
]]
local __mods, __cache = {}, {}
local function __require(name)
	local cached = __cache[name]
	if cached ~= nil then return cached end
	local factory = __mods[name]
	if not factory then error("DiploPianoGUI: missing module " .. tostring(name)) end
	local value = factory(__require)
	if value == nil then value = true end
	__cache[name] = value
	return value
end

${parts.join("\n")}
local function __main(require)
${entry}
end
__main(__require)
`;
check("bundle", bundle);
mkdirSync(path.join(root, "dist"), { recursive: true });
writeFileSync(path.join(root, "dist", "DiploPianoGUI.lua"), bundle);
const sha = createHash("sha256").update(bundle).digest("hex");
console.log(`Built executor/dist/DiploPianoGUI.lua (${bundle.length} bytes, sha256 ${sha})`);
console.log(apiBase ? `API base: ${apiBase}` : "API base: placeholder (the portal substitutes its own URL on download)");
