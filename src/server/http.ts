import { randomUUID } from "node:crypto";
import { ZodError, type ZodTypeAny, type z } from "zod";
import { allowedOrigins, ConfigError } from "./config";
import { hmacHex } from "./crypto";
import { rateLimit } from "./ratelimit";

export class ApiError extends Error {
  constructor(
    public readonly status: number,
    public readonly code: string,
    message: string,
    public readonly extra?: { retryAfter?: number; headers?: Record<string, string> },
  ) {
    super(message);
    this.name = "ApiError";
  }
}

export interface RouteCtx {
  req: Request;
  requestId: string;
  ip: string;
  /** Throws 429 when exceeded. `id` is hashed before it is stored. */
  limit(scope: string, id: string, max: number, windowSeconds: number): Promise<void>;
}

const BASE_HEADERS = {
  "Cache-Control": "no-store",
  "X-Content-Type-Options": "nosniff",
};

export function clientIp(req: Request): string {
  const fwd = req.headers.get("x-forwarded-for");
  if (fwd) return fwd.split(",")[0].trim().slice(0, 64);
  return (req.headers.get("x-real-ip") ?? "0.0.0.0").slice(0, 64);
}

function checkOrigin(req: Request) {
  const origin = req.headers.get("origin");
  if (!origin) return; // the executor (HttpService) and server-to-server callers do not send Origin
  const host = req.headers.get("host");
  let originHost = "";
  try {
    originHost = new URL(origin).host;
  } catch {
    throw new ApiError(403, "ORIGIN_NOT_ALLOWED", "Origin not allowed.");
  }
  if (host && originHost === host) return;
  if (allowedOrigins().includes(origin.replace(/\/+$/, ""))) return;
  throw new ApiError(403, "ORIGIN_NOT_ALLOWED", "Origin not allowed.");
}

export function ok(data: unknown, status = 200): Response {
  return Response.json({ ok: true, data }, { status, headers: BASE_HEADERS });
}

export async function readJson<S extends ZodTypeAny>(req: Request, schema: S, maxBytes = 16 * 1024): Promise<z.infer<S>> {
  const declared = Number(req.headers.get("content-length") ?? "0");
  if (declared > maxBytes) throw new ApiError(413, "PAYLOAD_TOO_LARGE", "Request body too large.");
  const text = await req.text();
  if (Buffer.byteLength(text) > maxBytes) throw new ApiError(413, "PAYLOAD_TOO_LARGE", "Request body too large.");
  let json: unknown;
  try {
    json = text.length ? JSON.parse(text) : {};
  } catch {
    throw new ApiError(400, "INVALID_JSON", "Request body must be valid JSON.");
  }
  return schema.parse(json);
}

export function readQuery<S extends ZodTypeAny>(req: Request, schema: S): z.infer<S> {
  const url = new URL(req.url);
  const obj: Record<string, string> = {};
  for (const [k, v] of url.searchParams) {
    if (k in obj) throw new ApiError(400, "VALIDATION_ERROR", `Duplicate query parameter: ${k}`);
    obj[k] = v;
  }
  return schema.parse(obj);
}

export function route(handler: (ctx: RouteCtx) => Promise<Response | unknown>) {
  return async (req: Request): Promise<Response> => {
    const requestId = randomUUID();
    const ip = clientIp(req);
    const headers: Record<string, string> = { ...BASE_HEADERS, "X-Request-Id": requestId };
    try {
      if (req.method !== "GET" && req.method !== "HEAD") checkOrigin(req);
      const ctx: RouteCtx = {
        req,
        requestId,
        ip,
        limit: (scope, id, max, windowSeconds) => rateLimit(scope, id, max, windowSeconds),
      };
      const result = await handler(ctx);
      if (result instanceof Response) {
        result.headers.set("X-Request-Id", requestId);
        return result;
      }
      return Response.json({ ok: true, data: result }, { status: 200, headers });
    } catch (err) {
      return errorResponse(err, requestId, headers);
    }
  };
}

function errorResponse(err: unknown, requestId: string, headers: Record<string, string>): Response {
  const body = (status: number, code: string, message: string, extra?: ApiError["extra"]) => {
    const h = { ...headers, ...(extra?.headers ?? {}) };
    if (extra?.retryAfter) h["Retry-After"] = String(extra.retryAfter);
    return Response.json({ ok: false, error: { code, message, request_id: requestId } }, { status, headers: h });
  };
  if (err instanceof ApiError) return body(err.status, err.code, err.message, err.extra);
  if (err instanceof ZodError) {
    const detail = err.issues.slice(0, 5).map((i) => `${i.path.join(".") || "body"}: ${i.message}`).join("; ");
    return body(400, "VALIDATION_ERROR", `Invalid request. ${detail}`);
  }
  if (err instanceof ConfigError) {
    console.error(`[${requestId}] config error: ${err.variable}`);
    return body(503, "SERVICE_NOT_CONFIGURED", "The service is not configured yet. Contact the administrator.");
  }
  // Never log request bodies, tokens or keys; only the error message.
  console.error(`[${requestId}] unhandled error:`, err instanceof Error ? err.message : "unknown");
  return body(500, "INTERNAL_ERROR", "Internal error. Quote the request id when reporting.");
}

export function ipHash(ip: string): string {
  return hmacHex("ip", ip);
}

export function bearer(req: Request): string | null {
  const h = req.headers.get("authorization");
  if (!h) return null;
  const m = /^Bearer\s+([A-Za-z0-9._-]{20,2048})$/.exec(h);
  return m ? m[1] : null;
}
