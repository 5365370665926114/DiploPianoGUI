"use client";

import { useCallback, useEffect, useState } from "react";
import { api } from "@/lib/api";

interface Me { username: string; role: "owner" | "admin" | "viewer" }
interface LicenseRow { id: string; user_id: number; key_prefix: string; plan: string; status: string; identity_proof: string; created_at: string; expires_at: string | null; revoked_at: string | null; revocation_reason: string | null }
interface EventRow { id: string; event_type: string; roblox_user_id: number | null; license_id: string | null; created_at: string; metadata: unknown }
interface SongRow { id: string; title: string; artist: string | null; category: string | null; catalog_type: string; is_active: boolean; payload_format: string }
interface Limits { dailyPlayLimit: number | null; historyLimit: number; favoritesLimit: number }

const input = "w-full rounded-lg border border-line bg-coal px-3 py-2 text-sm outline-none focus:border-brand";
const btn = "rounded-lg bg-brand px-4 py-2 text-sm font-semibold hover:bg-brand-hover disabled:opacity-50";
const ghost = "rounded-lg border border-line bg-raised px-4 py-2 text-sm font-semibold hover:bg-line disabled:opacity-50";

export function AdminPanel() {
  const [me, setMe] = useState<Me | null | undefined>(undefined);
  const [tab, setTab] = useState<"licenses" | "events" | "songs" | "settings">("licenses");

  const loadMe = useCallback(async () => {
    const r = await api<Me>("/api/admin/session");
    setMe(r.ok ? r.data : null);
  }, []);
  // eslint-disable-next-line react-hooks/set-state-in-effect
  useEffect(() => { void loadMe(); }, [loadMe]);

  if (me === undefined) return <p className="text-dim">Carregando...</p>;
  if (me === null) return <Login onDone={loadMe} />;

  return (
    <div className="admin-shell">
      <div className="admin-topbar"><div className="flex items-center gap-3"><span className="brand-mark">D</span><div><p className="text-[10px] font-bold uppercase tracking-[.2em] text-brand">DIPLO / CONTROL</p><p className="text-xs text-white/40">Painel de operações</p></div></div><span className="admin-role">{me.role.toUpperCase()}</span></div>
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-semibold tracking-tight">Administração</h1>
          <p className="text-sm text-dim">{me.username} · {me.role}</p>
        </div>
        <button className={ghost} onClick={async () => { await api("/api/admin/logout", { method: "POST", body: {} }); setMe(null); }}>Sair</button>
      </div>
      <div role="tablist" className="admin-tabs mt-7 flex gap-2 overflow-x-auto">
        {(["licenses", "events", "songs", "settings"] as const).map((t) => (
          <button key={t} role="tab" aria-selected={tab === t} onClick={() => setTab(t)}
            className={`admin-tab px-4 py-3 text-sm ${tab === t ? "is-active" : "text-dim hover:text-fg"}`}>
            {{ licenses: "Licenças", events: "Eventos", songs: "Músicas", settings: "Planos" }[t]}
          </button>
        ))}
      </div>
      <div className="admin-content mt-6">
        {tab === "licenses" && <Licenses me={me} />}
        {tab === "events" && <Events />}
        {tab === "songs" && <Songs me={me} />}
        {tab === "settings" && <Settings me={me} />}
      </div>
    </div>
  );
}

function Login({ onDone }: { onDone: () => void }) {
  const [f, setF] = useState({ username: "", password: "", totp: "" });
  const [err, setErr] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  async function submit(e: React.FormEvent) {
    e.preventDefault();
    setBusy(true);
    const r = await api("/api/admin/login", { body: f });
    setBusy(false);
    if (!r.ok) return setErr(r.message);
    onDone();
  }
  return (
    <form onSubmit={submit} className="admin-login mx-auto mt-16 max-w-sm space-y-4 rounded-2xl border border-line bg-panel p-8">
      <h1 className="text-xl font-semibold">Acesso administrativo</h1>
      <label className="block text-sm">Usuário<input className={input} value={f.username} autoComplete="username" onChange={(e) => setF({ ...f, username: e.target.value })} required /></label>
      <label className="block text-sm">Senha<input className={input} type="password" autoComplete="current-password" value={f.password} onChange={(e) => setF({ ...f, password: e.target.value })} required minLength={8} /></label>
      <label className="block text-sm">Código do autenticador (MFA)<input className={input} inputMode="numeric" pattern="[0-9]{6}" maxLength={6} value={f.totp} onChange={(e) => setF({ ...f, totp: e.target.value })} required /></label>
      {err && <p role="alert" className="text-sm text-brand-hover">{err}</p>}
      <button className={`${btn} w-full`} disabled={busy}>{busy ? "Entrando..." : "Entrar"}</button>
      <p className="text-xs text-mute">Administradores são criados no servidor com <code>npx tsx scripts/create-admin.ts</code>.</p>
    </form>
  );
}

function Licenses({ me }: { me: Me }) {
  const [rows, setRows] = useState<LicenseRow[]>([]);
  const [userId, setUserId] = useState("");
  const [status, setStatus] = useState("");
  const [msg, setMsg] = useState<string | null>(null);
  const load = useCallback(async () => {
    const q = new URLSearchParams();
    if (userId) q.set("user_id", userId);
    if (status) q.set("status", status);
    const r = await api<{ items: LicenseRow[] }>(`/api/admin/licenses?${q}`);
    if (r.ok) setRows(r.data.items); else setMsg(r.message);
  }, [userId, status]);
  // eslint-disable-next-line react-hooks/set-state-in-effect
  useEffect(() => { void load(); }, [load]);
  async function revoke(id: string) {
    const reason = window.prompt("Motivo da revogação (obrigatório):");
    if (!reason || reason.trim().length < 3) return;
    if (!window.confirm("Revogar esta licença? A ação encerra todas as sessões ativas.")) return;
    const r = await api("/api/admin/licenses", { body: { license_id: id, reason, confirm: true } });
    setMsg(r.ok ? "Licença revogada." : r.message);
    void load();
  }
  return (
    <div>
      <div className="mb-4 flex flex-wrap gap-3">
        <input className={`${input} max-w-48`} placeholder="UserId" value={userId} onChange={(e) => setUserId(e.target.value.replace(/\D/g, ""))} />
        <select className={`${input} max-w-40`} value={status} onChange={(e) => setStatus(e.target.value)} aria-label="Status">
          <option value="">Todos</option><option value="active">Ativas</option><option value="revoked">Revogadas</option>
        </select>
      </div>
      {msg && <p role="status" className="mb-3 text-sm text-dim">{msg}</p>}
      <div className="overflow-x-auto rounded-xl border border-line">
        <table className="w-full text-left text-sm">
          <thead className="bg-coal text-xs uppercase text-mute"><tr><th className="p-3">UserId</th><th>Prefixo</th><th>Plano</th><th>Status</th><th>Prova</th><th>Criada</th><th /></tr></thead>
          <tbody>
            {rows.map((r) => (
              <tr key={r.id} className="border-t border-line">
                <td className="p-3 font-mono">{r.user_id}</td><td className="font-mono text-xs">{r.key_prefix}</td>
                <td>{r.plan}</td><td className={r.status === "active" ? "text-ok" : "text-mute"}>{r.status}{r.revocation_reason ? ` (${r.revocation_reason})` : ""}</td>
                <td className="text-xs text-dim">{r.identity_proof}</td><td className="text-xs text-dim">{new Date(r.created_at).toLocaleString()}</td>
                <td className="pr-3 text-right">{r.status === "active" && me.role !== "viewer" && <button className={ghost} onClick={() => revoke(r.id)}>Revogar</button>}</td>
              </tr>
            ))}
            {rows.length === 0 && <tr><td colSpan={7} className="p-6 text-center text-dim">Nenhuma licença encontrada.</td></tr>}
          </tbody>
        </table>
      </div>
    </div>
  );
}

function Events() {
  const [rows, setRows] = useState<EventRow[]>([]);
  const [type, setType] = useState("");
  useEffect(() => {
    void api<{ items: EventRow[] }>(`/api/admin/events?${type ? `type=${encodeURIComponent(type)}&` : ""}limit=100`).then((r) => r.ok && setRows(r.data.items));
  }, [type]);
  return (
    <div>
      <input className={`${input} mb-4 max-w-64`} placeholder="Filtrar por tipo (ex.: license, admin)" value={type} onChange={(e) => setType(e.target.value.toLowerCase().replace(/[^a-z_.]/g, ""))} />
      <ul className="divide-y divide-line rounded-xl border border-line text-sm">
        {rows.map((e) => (
          <li key={e.id} className="flex flex-wrap items-center justify-between gap-2 p-3">
            <span className="font-mono text-xs text-brand-hover">{e.event_type}</span>
            <span className="text-dim">{e.roblox_user_id ?? "—"}</span>
            <span className="max-w-md truncate text-xs text-mute">{JSON.stringify(e.metadata)}</span>
            <time className="text-xs text-mute">{new Date(e.created_at).toLocaleString()}</time>
          </li>
        ))}
        {rows.length === 0 && <li className="p-6 text-center text-dim">Sem eventos.</li>}
      </ul>
    </div>
  );
}

function Songs({ me }: { me: Me }) {
  const [rows, setRows] = useState<SongRow[]>([]);
  const [msg, setMsg] = useState<string | null>(null);
  const [f, setF] = useState({ id: "", title: "", artist: "", category: "", catalog_type: "official", payload_format: "original", cover_url: "", song_payload: "" });
  const load = useCallback(async () => {
    const r = await api<{ items: SongRow[] }>("/api/admin/songs");
    if (r.ok) setRows(r.data.items);
  }, []);
  // eslint-disable-next-line react-hooks/set-state-in-effect
  useEffect(() => { void load(); }, [load]);
  async function save(e: React.FormEvent) {
    e.preventDefault();
    const r = await api("/api/admin/songs", {
      body: { ...f, artist: f.artist || null, category: f.category || null, cover_url: f.cover_url || null, is_active: true },
    });
    setMsg(r.ok ? "Música salva." : r.message);
    if (r.ok) { setF({ ...f, id: "", title: "", song_payload: "" }); void load(); }
  }
  async function deactivate(id: string) {
    if (!window.confirm(`Desativar "${id}"? Ela some do catálogo.`)) return;
    const r = await api(`/api/admin/songs?id=${encodeURIComponent(id)}`, { method: "DELETE" });
    setMsg(r.ok ? "Música desativada." : r.message);
    void load();
  }
  return (
    <div className="grid gap-8 lg:grid-cols-[1fr_380px]">
      <div className="overflow-x-auto rounded-xl border border-line">
        <table className="w-full text-left text-sm">
          <thead className="bg-coal text-xs uppercase text-mute"><tr><th className="p-3">ID</th><th>Título</th><th>Catálogo</th><th>Ativa</th><th /></tr></thead>
          <tbody>
            {rows.map((s) => (
              <tr key={s.id} className="border-t border-line">
                <td className="p-3 font-mono text-xs">{s.id}</td><td>{s.title}{s.artist ? ` — ${s.artist}` : ""}</td><td>{s.catalog_type}</td><td>{s.is_active ? "sim" : "não"}</td>
                <td className="pr-3 text-right">{s.is_active && me.role !== "viewer" && <button className={ghost} onClick={() => deactivate(s.id)}>Desativar</button>}</td>
              </tr>
            ))}
            {rows.length === 0 && <tr><td colSpan={5} className="p-6 text-center text-dim">Catálogo vazio. Adicione músicas no formato do motor de piano original.</td></tr>}
          </tbody>
        </table>
      </div>
      {me.role !== "viewer" && (
        <form onSubmit={save} className="space-y-3 rounded-xl border border-line bg-panel p-5">
          <h2 className="font-semibold">Adicionar / atualizar música</h2>
          <input className={input} placeholder="ID estável (ex.: oficial-001)" value={f.id} onChange={(e) => setF({ ...f, id: e.target.value })} required pattern="[A-Za-z0-9_.:\-]{1,64}" />
          <input className={input} placeholder="Título" value={f.title} onChange={(e) => setF({ ...f, title: e.target.value })} required />
          <input className={input} placeholder="Artista (opcional)" value={f.artist} onChange={(e) => setF({ ...f, artist: e.target.value })} />
          <input className={input} placeholder="Categoria (opcional)" value={f.category} onChange={(e) => setF({ ...f, category: e.target.value })} />
          <select className={input} value={f.catalog_type} onChange={(e) => setF({ ...f, catalog_type: e.target.value })} aria-label="Catálogo">
            <option value="official">Oficial (FREE + PREMIUM)</option><option value="community">Comunidade (PREMIUM)</option>
          </select>
          <input className={input} placeholder="Formato do payload" value={f.payload_format} onChange={(e) => setF({ ...f, payload_format: e.target.value })} required />
          <input className={input} placeholder="URL da capa https:// (opcional)" value={f.cover_url} onChange={(e) => setF({ ...f, cover_url: e.target.value })} />
          <textarea className={`${input} h-32 font-mono text-xs`} placeholder="Payload da música (formato original do piano, armazenado sem alterações)" value={f.song_payload} onChange={(e) => setF({ ...f, song_payload: e.target.value })} required />
          <button className={btn}>Salvar música</button>
          {msg && <p role="status" className="text-sm text-dim">{msg}</p>}
        </form>
      )}
    </div>
  );
}

function Settings({ me }: { me: Me }) {
  const [limits, setLimits] = useState<{ free: Limits; premium: Limits } | null>(null);
  const [msg, setMsg] = useState<string | null>(null);
  useEffect(() => { void api<{ free: Limits; premium: Limits }>("/api/admin/settings").then((r) => r.ok && setLimits(r.data)); }, []);
  async function save(plan: "free" | "premium", l: Limits) {
    const r = await api("/api/admin/settings", { body: { plan, daily_play_limit: l.dailyPlayLimit, history_limit: l.historyLimit, favorites_limit: l.favoritesLimit } });
    setMsg(r.ok ? `Plano ${plan.toUpperCase()} atualizado.` : r.message);
  }
  if (!limits) return <p className="text-dim">Carregando...</p>;
  return (
    <div className="grid gap-6 md:grid-cols-2">
      {(["free", "premium"] as const).map((p) => (
        <div key={p} className="space-y-3 rounded-xl border border-line bg-panel p-5">
          <h2 className="font-semibold">{p.toUpperCase()}</h2>
          {([["dailyPlayLimit", "Sessões por dia (vazio = padrão do ambiente)"], ["historyLimit", "Histórico"], ["favoritesLimit", "Favoritos"]] as const).map(([k, label]) => (
            <label key={k} className="block text-sm text-dim">{label}
              <input className={input} type="number" min={1} value={limits[p][k] ?? ""} disabled={me.role !== "owner"}
                onChange={(e) => setLimits({ ...limits, [p]: { ...limits[p], [k]: e.target.value === "" ? null : Number(e.target.value) } })} />
            </label>
          ))}
          {me.role === "owner" ? <button className={btn} onClick={() => save(p, limits[p])}>Salvar</button> : <p className="text-xs text-mute">Somente o owner altera limites.</p>}
        </div>
      ))}
      {msg && <p role="status" className="text-sm text-dim md:col-span-2">{msg}</p>}
    </div>
  );
}
