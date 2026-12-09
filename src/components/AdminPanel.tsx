"use client";

import { useCallback, useEffect, useState } from "react";
import { api } from "@/lib/api";

interface Me { username: string; role: "owner" | "admin" | "viewer" }
interface LicenseRow { id: string; user_id: number; key_prefix: string; plan: string; status: string; identity_proof: string; created_at: string; expires_at: string | null; revoked_at: string | null; revocation_reason: string | null }
interface EventRow { id: string; event_type: string; roblox_user_id: number | null; license_id: string | null; created_at: string; metadata: unknown }
interface SongRow { id: string; title: string; artist: string | null; category: string | null; catalog_type: string; is_active: boolean; payload_format: string; bpm: number | null; source_url: string | null }
interface Limits { dailyPlayLimit: number | null; historyLimit: number; favoritesLimit: number }

const input = "w-full rounded-lg border border-line bg-coal px-3 py-2 text-sm outline-none focus:border-brand";
const btn = "rounded-lg bg-brand px-4 py-2 text-sm font-semibold hover:bg-brand-hover disabled:opacity-50";
const ghost = "rounded-lg border border-line bg-raised px-4 py-2 text-sm font-semibold hover:bg-line disabled:opacity-50";

export function AdminPanel() {
  const [me, setMe] = useState<Me | null | undefined>(undefined);
  const [tab, setTab] = useState<"overview" | "licenses" | "users" | "events" | "songs" | "settings">("overview");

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
        {(["overview", "licenses", "users", "events", "songs", "settings"] as const).map((t) => (
          <button key={t} role="tab" aria-selected={tab === t} onClick={() => setTab(t)}
            className={`admin-tab px-4 py-3 text-sm ${tab === t ? "is-active" : "text-dim hover:text-fg"}`}>
            {{ overview: "Visão geral", licenses: "Licenças", users: "Usuários", events: "Eventos", songs: "Músicas", settings: "Planos" }[t]}
          </button>
        ))}
      </div>
      <div className="admin-content mt-6">
        {tab === "overview" && <Overview />}\n        {tab === "licenses" && <Licenses me={me} />}\n        {tab === "users" && <Users me={me} />}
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
  const [importBusy, setImportBusy] = useState(false);
  const [f, setF] = useState({ id: "", title: "", artist: "", category: "", catalog_type: "official", payload_format: "original", cover_url: "", bpm: "", source_url: "", song_payload: "" });
  const load = useCallback(async () => {
    const r = await api<{ items: SongRow[] }>("/api/admin/songs");
    if (r.ok) setRows(r.data.items);
  }, []);
  // eslint-disable-next-line react-hooks/set-state-in-effect
  useEffect(() => { void load(); }, [load]);
  async function save(e: React.FormEvent) {
    e.preventDefault();
    const r = await api("/api/admin/songs", {
      body: { ...f, artist: f.artist || null, category: f.category || null, cover_url: f.cover_url || null, bpm: f.bpm ? Number(f.bpm) : null, source_url: f.source_url || null, is_active: true },
    });
    setMsg(r.ok ? "Música salva." : r.message);
    if (r.ok) { setF({ ...f, id: "", title: "", song_payload: "" }); void load(); }
  }
  async function importTalentless() {
    if (!window.confirm("Importar as 11 músicas públicas do TALENTLESS? Os registros existentes serão atualizados.")) return;
    setImportBusy(true);
    const r = await api<{ imported: number; credit: string }>("/api/admin/songs/import-talentless", { method: "POST", body: {} });
    setImportBusy(false);
    setMsg(r.ok ? `${r.data.imported} músicas TALENTLESS importadas. Créditos: ${r.data.credit}.` : r.message);
    if (r.ok) void load();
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
          <thead className="bg-coal text-xs uppercase text-mute"><tr><th className="p-3">ID</th><th>Título</th><th>Catálogo</th><th>BPM</th><th>Fonte</th><th>Ativa</th><th /></tr></thead>
          <tbody>
            {rows.map((s) => (
              <tr key={s.id} className="border-t border-line">
                <td className="p-3 font-mono text-xs">{s.id}</td><td>{s.title}{s.artist ? ` — ${s.artist}` : ""}</td><td>{s.catalog_type}</td><td>{s.bpm ? `${s.bpm} BPM` : "—"}</td><td>{s.source_url ? "TALENTLESS" : "—"}</td><td>{s.is_active ? "sim" : "não"}</td>
                <td className="pr-3 text-right">{s.is_active && me.role !== "viewer" && <button className={ghost} onClick={() => deactivate(s.id)}>Desativar</button>}</td>
              </tr>
            ))}
            {rows.length === 0 && <tr><td colSpan={7} className="p-6 text-center text-dim">Catálogo vazio. Adicione músicas no formato do motor de piano original.</td></tr>}
          </tbody>
        </table>
      </div>
      {me.role !== "viewer" && (
        <form onSubmit={save} className="space-y-3 rounded-xl border border-line bg-panel p-5">
          <h2 className="font-semibold">Adicionar / atualizar música</h2>
          <button type="button" className={`${ghost} w-full`} disabled={importBusy} onClick={() => void importTalentless()}>{importBusy ? "Importando..." : "Importar catálogo TALENTLESS (11 músicas)"}</button>
          <input className={input} placeholder="ID estável (ex.: oficial-001)" value={f.id} onChange={(e) => setF({ ...f, id: e.target.value })} required pattern="[A-Za-z0-9_.:\-]{1,64}" />
          <input className={input} placeholder="Título" value={f.title} onChange={(e) => setF({ ...f, title: e.target.value })} required />
          <input className={input} placeholder="Artista (opcional)" value={f.artist} onChange={(e) => setF({ ...f, artist: e.target.value })} />
          <input className={input} placeholder="Categoria (opcional)" value={f.category} onChange={(e) => setF({ ...f, category: e.target.value })} />
          <select className={input} value={f.catalog_type} onChange={(e) => setF({ ...f, catalog_type: e.target.value })} aria-label="Catálogo">
            <option value="official">Oficial (FREE + PREMIUM)</option><option value="community">Comunidade (PREMIUM)</option>
          </select>
          <input className={input} placeholder="Formato do payload" value={f.payload_format} onChange={(e) => setF({ ...f, payload_format: e.target.value })} required />
          <input className={input} placeholder="BPM (opcional)" type="number" min={20} max={300} value={f.bpm} onChange={(e) => setF({ ...f, bpm: e.target.value })} />
          <input className={input} placeholder="URL da fonte https:// (opcional)" value={f.source_url} onChange={(e) => setF({ ...f, source_url: e.target.value })} />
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


interface OverviewData {
  total_users: number; banned_users: number; active_licenses: number; premium_licenses: number;
  free_licenses: number; online_now: number; plays_today: number;
}
function Overview() {
  const [data, setData] = useState<OverviewData | null>(null);
  const [error, setError] = useState("");
  const load = useCallback(async () => {
    const r = await api<OverviewData>("/api/admin/overview");
    if (r.ok) { setData(r.data); setError(""); } else setError(r.message);
  }, []);
  useEffect(() => { void load(); const id = window.setInterval(() => void load(), 15000); return () => window.clearInterval(id); }, [load]);
  if (!data) return <p className="text-dim">{error || "Carregando estatísticas..."}</p>;
  const cards = [
    ["Usuários cadastrados", data.total_users], ["Banidos", data.banned_users], ["Online agora", data.online_now],
    ["Licenças ativas", data.active_licenses], ["Premium", data.premium_licenses],
    ["Free", data.free_licenses], ["Músicas tocadas hoje", data.plays_today],
  ];
  return <section>
    <div className="mb-5 flex items-center justify-between"><div><h2 className="text-lg font-semibold">Visão geral</h2><p className="text-xs text-dim">Atualização automática a cada 15 segundos</p></div><button className={ghost} onClick={() => void load()}>Atualizar</button></div>
    <div className="grid gap-3 sm:grid-cols-2 xl:grid-cols-3">
      {cards.map(([label, value]) => <article key={String(label)} className="rounded-xl border border-line bg-panel p-5"><p className="text-xs uppercase tracking-wider text-mute">{label}</p><p className="mt-2 text-3xl font-semibold tabular-nums">{Number(value).toLocaleString("pt-BR")}</p></article>)}
    </div>
    {error && <p className="mt-3 text-sm text-dim">{error}</p>}
  </section>;
}

interface UserRow {
  user_id: number; username: string; display_name: string; banned: boolean; online: boolean;
  license: { plan: string; status: string; key_prefix: string; expires_at: string | null } | null;
}
function Users({ me }: { me: Me }) {
  const [rows, setRows] = useState<UserRow[]>([]);
  const [search, setSearch] = useState("");
  const [userId, setUserId] = useState("");
  const [plan, setPlan] = useState<"free" | "premium">("premium");
  const [key, setKey] = useState("");
  const [message, setMessage] = useState("");
  const [busy, setBusy] = useState(false);
  const load = useCallback(async () => {
    const q = new URLSearchParams();
    if (/^\d+$/.test(search)) q.set("user_id", search);
    else if (search) q.set("search", search);
    const r = await api<{ items: UserRow[] }>(`/api/admin/users?${q}`);
    if (r.ok) setRows(r.data.items); else setMessage(r.message);
  }, [search]);
  useEffect(() => { void load(); }, [load]);
  async function issue() {
    if (!/^\d+$/.test(userId)) return setMessage("Informe um Roblox UserId válido.");
    setBusy(true); setKey("");
    const r = await api<{ key: string; plan: string; expires_at: string | null }>("/api/admin/keys", { body: { user_id: Number(userId), plan } });
    setBusy(false);
    if (!r.ok) return setMessage(r.message);
    setKey(r.data.key);
    setMessage(`Key ${r.data.plan.toUpperCase()} gerada. Copie agora; ela só é exibida nesta resposta.`);
    void load();
  }
  async function toggleBan(u: UserRow) {
    const action = u.banned ? "unban" : "ban";
    const reason = window.prompt(u.banned ? "Motivo do desbanimento:" : "Motivo do banimento:");
    if (reason === null) return;
    if (!window.confirm(u.banned ? "Desbanir esta conta? Será necessário emitir uma nova key." : "Banir esta conta e encerrar suas licenças/sessões?")) return;
    const r = await api("/api/admin/users", { body: { action, user_id: u.user_id, reason: reason || (u.banned ? "Revisão administrativa" : "Sem motivo informado") } });
    setMessage(r.ok ? (u.banned ? "Usuário desbanido. Gere uma nova key para restaurar o acesso." : "Usuário banido e sessões revogadas.") : r.message);
    void load();
  }
  return <div className="space-y-6">
    <section className="rounded-xl border border-line bg-panel p-5">
      <h2 className="mb-3 font-semibold">Gerar licença manualmente</h2>
      <p className="mb-3 text-xs text-dim">A conta precisa já estar cadastrada/verificada no portal. Premium é permanente e não exige Game Pass nesta emissão administrativa.</p>
      <div className="flex flex-wrap gap-2">
        <input className={input + " max-w-56"} placeholder="Roblox UserId" inputMode="numeric" value={userId} onChange={e => setUserId(e.target.value.replace(/\D/g, ""))}/>
        <select className={input + " max-w-36"} value={plan} onChange={e => setPlan(e.target.value as "free" | "premium")}><option value="premium">Premium</option><option value="free">Free</option></select>
        <button className={btn} disabled={busy || me.role === "viewer"} onClick={() => void issue()}>{busy ? "Gerando..." : "Gerar key"}</button>
      </div>
      {key && <div className="mt-4 rounded-lg border border-brand/40 bg-coal p-3"><p className="mb-2 text-xs text-mute">KEY GERADA — COPIE E GUARDE</p><code className="block break-all text-sm text-white">{key}</code><button className={ghost + " mt-3"} onClick={() => { void navigator.clipboard.writeText(key); setMessage("Key copiada."); }}>Copiar key</button></div>}
      {message && <p role="status" className="mt-3 text-sm text-dim">{message}</p>}
    </section>
    <section>
      <div className="mb-3 flex flex-wrap items-center justify-between gap-3"><div><h2 className="font-semibold">Contas Roblox</h2><p className="text-xs text-dim">Até 100 contas mais recentes</p></div><input className={input + " max-w-64"} placeholder="Buscar UserId ou username" value={search} onChange={e => setSearch(e.target.value)}/></div>
      <div className="overflow-x-auto rounded-xl border border-line"><table className="w-full text-left text-sm">
        <thead className="bg-coal text-xs uppercase text-mute"><tr><th className="p-3">Usuário</th><th>UserId</th><th>Licença</th><th>Presença</th><th>Status</th><th/></tr></thead>
        <tbody>{rows.map(u => <tr key={u.user_id} className="border-t border-line">
          <td className="p-3"><span className="font-medium">{u.display_name}</span><span className="block text-xs text-dim">@{u.username}</span></td>
          <td className="font-mono text-xs">{u.user_id}</td>
          <td className="text-xs">{u.license ? <>{u.license.plan.toUpperCase()} · {u.license.key_prefix}</> : "Sem licença"}</td>
          <td className={u.banned ? "text-brand-hover" : "text-ok"}>{u.banned ? "Banido" : "Ativo"}</td>
          <td className="pr-3 text-right">{me.role !== "viewer" && <button className={ghost} onClick={() => void toggleBan(u)}>{u.banned ? "Desbanir" : "Banir"}</button>}</td>
        </tr>)}{rows.length === 0 && <tr><td colSpan={6} className="p-6 text-center text-dim">Nenhuma conta encontrada.</td></tr>}</tbody>
      </table></div>
    </section>
  </div>;
}
