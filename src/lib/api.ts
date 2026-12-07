export type ApiResult<T> = { ok: true; data: T } | { ok: false; code: string; message: string };

/** Browser helper for the portal's own API. Secrets never pass through here. */
export async function api<T>(path: string, init?: { method?: string; body?: unknown }): Promise<ApiResult<T>> {
  try {
    const res = await fetch(path, {
      method: init?.method ?? (init?.body !== undefined ? "POST" : "GET"),
      headers: init?.body !== undefined ? { "Content-Type": "application/json" } : undefined,
      body: init?.body !== undefined ? JSON.stringify(init.body) : undefined,
      credentials: "same-origin",
    });
    const json = (await res.json()) as { ok: boolean; data?: T; error?: { code: string; message: string } };
    if (json.ok) return { ok: true, data: json.data as T };
    return { ok: false, code: json.error?.code ?? "ERROR", message: json.error?.message ?? "Unexpected error." };
  } catch {
    return { ok: false, code: "NETWORK", message: "Could not reach the server. Check your connection." };
  }
}

export function newIdempotencyKey(): string {
  return crypto.randomUUID().replace(/-/g, "");
}
