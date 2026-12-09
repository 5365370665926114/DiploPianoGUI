import luaparse from "luaparse";
import { ApiError } from "@/server/http";

export interface TalentlessAction {
  type: "keypress" | "rest" | "adjustVelocity" | "pedalDown" | "pedalUp" | "finishedSong";
  keys?: string;
  beats?: number | "short";
  velocity?: number;
}

const SOURCE_ORIGIN = "https://hellohellohell0.com/talentless-raw/SONGS/";
const MAX_SOURCE_BYTES = 1_500_000;
const MAX_ACTIONS = 120_000;

function decodeLuaString(raw: string): string {
  const long = /^\\[(=*)\\[([\\s\\S]*)\\]\\1\\]$/.exec(raw);
  if (long) return long[2].replace(/^\\r?\\n/, "");
  const quote = raw[0];
  if ((quote !== '"' && quote !== "'") || raw[raw.length - 1] !== quote) throw new Error("Literal Lua inválido.");
  const input = raw.slice(1, -1);
  let out = "";
  for (let i = 0; i < input.length; i++) {
    const ch = input[i];
    if (ch !== "\\\\") { out += ch; continue; }
    const next = input[++i];
    if (next === undefined) throw new Error("Escape Lua incompleto.");
    const simple: Record<string, string> = { a: "\\u0007", b: "\\b", f: "\\f", n: "\\n", r: "\\r", t: "\\t", v: "\\u000b", "\\\\": "\\\\", '"': '"', "'": "'" };
    if (next in simple) { out += simple[next]; continue; }
    if (next === "z") { while (i + 1 < input.length && /\\s/.test(input[i + 1])) i++; continue; }
    if (next === "x") {
      const hex = input.slice(i + 1, i + 3);
      if (!/^[0-9a-fA-F]{2}$/.test(hex)) throw new Error("Escape hexadecimal Lua inválido.");
      out += String.fromCharCode(parseInt(hex, 16)); i += 2; continue;
    }
    if (/[0-9]/.test(next)) {
      let digits = next;
      while (digits.length < 3 && /[0-9]/.test(input[i + 1] ?? "")) digits += input[++i];
      const code = Number(digits);
      if (code > 255) throw new Error("Escape decimal Lua fora do intervalo.");
      out += String.fromCharCode(code); continue;
    }
    if (next === "\\n") { out += "\\n"; continue; }
    out += next;
  }
  return out;
}

function evaluate(node: any, variables: Map<string, unknown>): unknown {
  if (!node || typeof node !== "object") throw new Error("Expressão Lua inválida.");
  switch (node.type) {
    case "NumericLiteral": return node.value;
    case "StringLiteral": return typeof node.value === "string" ? node.value : decodeLuaString(node.raw);
    case "BooleanLiteral": return node.value;
    case "NilLiteral": return null;
    case "Identifier":
      if (variables.has(node.name)) return variables.get(node.name);
      throw new Error(`Variável Lua não suportada: ${node.name}`);
    case "UnaryExpression": {
      const v = evaluate(node.argument, variables);
      if (typeof v !== "number") throw new Error("Operação unária não numérica.");
      if (node.operator === "-") return -v;
      if (node.operator === "+") return v;
      throw new Error("Operador unário não permitido.");
    }
    case "BinaryExpression": {
      const a = evaluate(node.left, variables);
      const b = evaluate(node.right, variables);
      if (node.operator === "..") return String(a) + String(b);
      if (typeof a !== "number" || typeof b !== "number") throw new Error("Cálculo Lua inválido.");
      switch (node.operator) {
        case "+": return a + b;
        case "-": return a - b;
        case "*": return a * b;
        case "/": return a / b;
        case "%": return a % b;
        case "^": return a ** b;
        default: throw new Error("Operador Lua não permitido.");
      }
    }
    default: throw new Error(`Expressão Lua não suportada: ${node.type}`);
  }
}

export function parseTalentlessSource(source: string, defaultBpm: number) {
  let bpm = defaultBpm;
  const variables = new Map<string, unknown>([["bpm", bpm]]);
  const actions: TalentlessAction[] = [];
  const add = (action: TalentlessAction) => {
    if (actions.length >= MAX_ACTIONS) throw new Error("A música excede o limite de eventos.");
    actions.push(action);
  };

  const statements = (body: any[]) => {
    for (const statement of body) {
      if (statement.type === "EmptyStatement") continue;
      if (statement.type === "DoStatement") {
        statements(statement.body ?? []);
        continue;
      }
      if (statement.type === "LocalStatement" || statement.type === "AssignmentStatement") {
        const names = (statement.variables ?? []).map((v: any) => v.type === "Identifier" ? v.name : "");
        const values = (statement.init ?? []).map((v: any) => evaluate(v, variables));
        if (!names.length || names.some((n: string) => !n)) throw new Error("Atribuição Lua não suportada.");
        names.forEach((name: string, i: number) => {
          const value = values[i];
          if (value === undefined) throw new Error("Atribuição sem valor não suportada.");
          variables.set(name, value);
          if (name === "bpm") {
            if (typeof value !== "number" || value < 20 || value > 300) throw new Error("BPM fora do intervalo permitido.");
            bpm = value;
          }
        });
        continue;
      }
      if (statement.type !== "CallStatement" || statement.expression?.type !== "CallExpression") {
        throw new Error(`Instrução Lua não suportada: ${statement.type}`);
      }
      const call = statement.expression;
      if (call.base?.type !== "Identifier") throw new Error("Chamada Lua não permitida.");
      const name = call.base.name as string;
      const args = (call.arguments ?? []).map((arg: any) => evaluate(arg, variables));
      if (name === "print" || name === "warn") continue;
      if (name === "keypress" || name === "pressKey" || name === "keysequence16") {
        const keys = args[0];
        const beats = args[1];
        if (typeof keys !== "string" || !keys.length || keys.length > 32) throw new Error("Teclas da música inválidas.");
        if (!(typeof beats === "number" && Number.isFinite(beats) && beats >= 0 && beats <= 64) && beats !== "short") {
          throw new Error("Duração de nota inválida.");
        }
        add({ type: "keypress", keys, beats: beats as number | "short" });
      } else if (name === "rest") {
        const beats = args[0];
        if (typeof beats !== "number" || !Number.isFinite(beats) || beats < 0 || beats > 256) throw new Error("Pausa musical inválida.");
        add({ type: "rest", beats });
      } else if (name === "adjustVelocity") {
        const velocity = args[0];
        if (typeof velocity !== "number" || velocity < 0 || velocity > 1) throw new Error("Velocidade de nota inválida.");
        add({ type: "adjustVelocity", velocity });
      } else if (name === "pedalDown") {
        add({ type: "pedalDown" });
      } else if (name === "pedalUp") {
        add({ type: "pedalUp" });
      } else if (name === "finishedSong") {
        add({ type: "finishedSong" });
      } else {
        throw new Error(`Comando TALENTLESS não reconhecido: ${name}`);
      }
    }
  };

  const ast = luaparse.parse(source, { luaVersion: "5.1", comments: false }) as any;
  statements(ast.body ?? []);
  if (actions.length === 0) throw new Error("O arquivo TALENTLESS não contém eventos de música.");
  return { bpm, actions };
}

export async function fetchTalentlessPayload(slug: string, defaultBpm: number) {
  if (!/^[A-Z0-9_]{1,80}$/.test(slug)) throw new ApiError(400, "INVALID_SOURCE_ID", "Identificador TALENTLESS inválido.");
  const url = SOURCE_ORIGIN + slug;
  let response: Response;
  try {
    response = await fetch(url, { cache: "force-cache", next: { revalidate: 3600 }, redirect: "error", signal: AbortSignal.timeout(10_000) });
  } catch {
    throw new ApiError(502, "SOURCE_UNAVAILABLE", "Não foi possível acessar o arquivo oficial do TALENTLESS.");
  }
  if (!response.ok) throw new ApiError(502, "SOURCE_UNAVAILABLE", `O arquivo TALENTLESS ${slug} não está disponível (HTTP ${response.status}).`);
  const declaredSize = Number(response.headers.get("content-length") ?? "0");
  if (declaredSize > MAX_SOURCE_BYTES) throw new ApiError(502, "SOURCE_INVALID", "O arquivo TALENTLESS excede o limite permitido.");
  const source = (await response.text()).replace(/^\\uFEFF/, "");
  if (!source || new TextEncoder().encode(source).byteLength > MAX_SOURCE_BYTES) {
    throw new ApiError(502, "SOURCE_INVALID", "O arquivo TALENTLESS está vazio ou excede o limite permitido.");
  }
  try {
    const parsed = parseTalentlessSource(source, defaultBpm);
    return {
      payload: JSON.stringify({ version: 1, bpm: parsed.bpm, actions: parsed.actions }),
      bpm: parsed.bpm,
      source_url: url,
      payload_format: "diplo_talentless_v1",
    };
  } catch (error) {
    throw new ApiError(422, "SOURCE_FORMAT_UNSUPPORTED", error instanceof Error ? error.message : "Formato de música TALENTLESS não suportado.");
  }
}
