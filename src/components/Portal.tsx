"use client";

import { useCallback, useEffect, useRef, useState } from "react";
import { api, newIdempotencyKey } from "@/lib/api";

type Plan = "free" | "premium";
type Step = "plan" | "username" | "confirm" | "proof" | "issue" | "key" | "done";

interface Profile {
  user_id: number;
  username: string;
  display_name: string;
  avatar_url: string | null;
}
interface PortalConfig {
  proof_mode: string;
  proof_required: { free: boolean; premium: boolean };
  premium_available: boolean;
  gamepass_url: string | null;
}
interface Issued {
  license_key: string;
  key_prefix: string;
  plan: Plan;
  expires_at: string | null;
  delivery_expires_at: string;
}

const btnPrimary =
  "rounded-lg bg-brand px-5 py-2.5 text-sm font-semibold text-fg transition hover:bg-brand-hover active:bg-brand-press disabled:cursor-not-allowed disabled:opacity-50";
const btnGhost =
  "rounded-lg border border-line bg-raised px-5 py-2.5 text-sm font-semibold text-fg transition hover:bg-line disabled:cursor-not-allowed disabled:opacity-50";

export function Portal() {
  const [cfg, setCfg] = useState<PortalConfig | null>(null);
  const [plan, setPlan] = useState<Plan | null>(null);
  const [step, setStep] = useState<Step>("plan");
  const [username, setUsername] = useState("");
  const [profile, setProfile] = useState<Profile | null>(null);
  const [nonce, setNonce] = useState<string | null>(null);
  const [proofOk, setProofOk] = useState(false);
  const [issued, setIssued] = useState<Issued | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);
  const [copied, setCopied] = useState(false);
  const idem = useRef<string>(newIdempotencyKey());
  const keyBox = useRef<HTMLTextAreaElement>(null);

  useEffect(() => {
    void api<PortalConfig>("/api/portal/config").then((r) => r.ok && setCfg(r.data));
  }, []);

  const choose = useCallback((p: Plan) => {
    setPlan(p);
    setStep("username");
    setError(null);
    setNotice(null);
    setProfile(null);
    setProofOk(false);
    setNonce(null);
    setIssued(null);
    idem.current = newIdempotencyKey();
  }, []);

  // landing page CTAs (server-rendered links) pick the plan
  useEffect(() => {
    const handler = (e: MouseEvent) => {
      const el = (e.target as HTMLElement).closest<HTMLElement>("[data-plan]");
      if (el?.dataset.plan === "free" || el?.dataset.plan === "premium") choose(el.dataset.plan);
    };
    document.addEventListener("click", handler);
    return () => document.removeEventListener("click", handler);
  }, [choose]);

  const proofRequired = plan && cfg ? cfg.proof_required[plan] : true;
  const progressIndex = step === "done" || step === "key" ? 3 : step === "issue" || step === "proof" ? 2 : step === "confirm" || step === "username" ? 1 : 0;

  async function lookup(e: React.FormEvent) {
    e.preventDefault();
    setBusy(true);
    setError(null);
    const r = await api<Profile>("/api/roblox/lookup", { body: { username: username.trim() } });
    setBusy(false);
    if (!r.ok) return setError(r.message);
    setProfile(r.data);
    setStep("confirm");
  }

  function afterConfirm() {
    setStep(proofRequired && !proofOk ? "proof" : "issue");
  }

  async function createChallenge() {
    if (!profile) return;
    setBusy(true);
    setError(null);
    const r = await api<{ nonce: string }>("/api/roblox/challenge/create", { body: { user_id: profile.user_id } });
    setBusy(false);
    if (!r.ok) return setError(r.message);
    setNonce(r.data.nonce);
  }

  async function verifyChallenge() {
    if (!profile || !nonce) return;
    setBusy(true);
    setError(null);
    const r = await api<{ verified: boolean }>("/api/roblox/challenge/verify", { body: { user_id: profile.user_id, nonce } });
    setBusy(false);
    if (!r.ok) return setError(r.message);
    setProofOk(true);
    setNonce(null);
    setNotice("Conta verificada. Você já pode remover o código da descrição do seu perfil.");
    setStep("issue");
  }

  async function issue() {
    if (!profile || !plan) return;
    setBusy(true);
    setError(null);
    setNotice(null);
    const path = plan === "free" ? "/api/license/create-free" : "/api/license/verify-premium";
    const r = await api<Issued & { verified?: boolean; status?: string; message?: string }>(path, {
      body: { user_id: profile.user_id, idempotency_key: idem.current }, // same key on retry => same key, never two licenses
    });
    setBusy(false);
    if (!r.ok) {
      if (r.code === "IDENTITY_PROOF_REQUIRED") {
        setProofOk(false);
        setStep("proof");
      }
      return setError(r.message);
    }
    if (r.data.verified === false) return setNotice(r.data.message ?? "Game Pass não encontrada.");
    setIssued(r.data);
    setStep("key");
  }

  async function copyKey() {
    if (!issued) return;
    try {
      await navigator.clipboard.writeText(issued.license_key);
      setCopied(true);
    } catch {
      keyBox.current?.select();
      setNotice("Seu navegador bloqueou a cópia automática. A chave foi selecionada: use Ctrl+C.");
    }
  }

  async function acknowledge() {
    if (!issued) return;
    setBusy(true);
    await api("/api/license/acknowledge", { body: { license_key: issued.license_key } });
    setBusy(false);
    setIssued(null); // the key leaves memory; it cannot be shown again
    setStep("done");
  }

  function reset() {
    setPlan(null);
    setStep("plan");
    setProfile(null);
    setUsername("");
    setError(null);
    setNotice(null);
    setIssued(null);
  }

  return (
    <div className="portal-card mt-8" aria-live="polite">
      <div className="mb-7 flex flex-wrap items-start justify-between gap-4"><div><p className="text-[10px] font-bold uppercase tracking-[.22em] text-brand">PORTAL DE ATIVAÇÃO</p><h3 className="mt-2 text-xl font-semibold tracking-tight">Sua licença DiploPiano</h3><p className="mt-1 text-xs text-dim">Ativação segura, guiada passo a passo.</p></div><span className="rounded-full border border-white/10 bg-white/[.03] px-3 py-1.5 text-[9px] font-semibold tracking-wider text-white/45">ETAPA {progressIndex + 1} / 4</span></div>
      <div className="portal-progress" aria-label="Progresso da ativação">{["Plano","Conta","Verificação","Chave"].map((label,i)=><div key={label} className={i <= progressIndex ? "portal-progress-step is-active" : "portal-progress-step"}><span>{i < progressIndex ? "✓" : "0" + (i+1)}</span><small>{label}</small></div>)}</div>
      {step === "plan" && (
        <div>
          <p className="text-sm text-dim">Escolha o plano para começar:</p>
          <div className="mt-4 flex flex-wrap gap-3">
            <button className={btnGhost} onClick={() => choose("free")}>Plano FREE</button>
            <button className={btnPrimary} onClick={() => choose("premium")}>Plano PREMIUM</button>
          </div>
        </div>
      )}

      {plan && step !== "plan" && step !== "done" && (
        <div className="mb-6 flex items-center justify-between text-xs text-mute">
          <span>
            Plano <strong className={plan === "premium" ? "text-brand" : "text-fg"}>{plan.toUpperCase()}</strong>
            {profile ? ` · ${profile.username}` : ""}
          </span>
          <button className="underline underline-offset-4 hover:text-fg" onClick={reset}>Recomeçar</button>
        </div>
      )}

      {step === "username" && (
        <form onSubmit={lookup} className="space-y-4">
          <label htmlFor="username" className="block text-sm font-medium">Seu nome de usuário do Roblox</label>
          <input
            id="username"
            value={username}
            onChange={(e) => setUsername(e.target.value)}
            autoComplete="off"
            autoCapitalize="off"
            spellCheck={false}
            required
            minLength={3}
            maxLength={20}
            pattern="[A-Za-z0-9_]{3,20}"
            placeholder="ex.: Builderman"
            className="w-full rounded-lg border border-line bg-coal px-4 py-3 text-sm outline-none transition focus:border-brand"
          />
          <button className={btnPrimary} disabled={busy}>{busy ? "Consultando..." : "Buscar perfil"}</button>
        </form>
      )}

      {step === "confirm" && profile && (
        <div>
          <p className="text-sm font-medium">Esta é sua conta Roblox?</p>
          <div className="mt-4 flex items-center gap-4 rounded-xl border border-line bg-coal p-4">
            {profile.avatar_url ? (
              // eslint-disable-next-line @next/next/no-img-element
              <img src={profile.avatar_url} alt={`Avatar de ${profile.username}`} width={72} height={72} className="h-18 w-18 rounded-lg bg-raised" />
            ) : (
              <div className="grid h-[72px] w-[72px] place-items-center rounded-lg bg-raised text-xs text-mute" aria-label="Avatar indisponível">sem avatar</div>
            )}
            <dl className="text-sm">
              <dt className="sr-only">Usuário</dt>
              <dd className="text-lg font-semibold">{profile.username}</dd>
              <dt className="sr-only">Display Name</dt>
              <dd className="text-dim">{profile.display_name}</dd>
              <dt className="sr-only">UserId</dt>
              <dd className="font-mono text-xs text-mute">UserId {profile.user_id}</dd>
            </dl>
          </div>
          <p className="mt-3 text-xs text-mute">Esta confirmação é visual: ela, sozinha, não prova que a conta é sua.</p>
          <div className="mt-5 flex gap-3">
            <button className={btnPrimary} onClick={afterConfirm}>Sim, é minha conta</button>
            <button className={btnGhost} onClick={() => setStep("username")}>Não, voltar</button>
          </div>
        </div>
      )}

      {step === "proof" && profile && (
        <div className="space-y-4">
          <p className="text-sm font-medium">Prove que você controla esta conta</p>
          <ol className="list-decimal space-y-1 pl-5 text-sm text-dim">
            <li>Gere um código de uso único (vale por 10 minutos).</li>
            <li>Cole-o temporariamente na descrição (&quot;About&quot;) do seu perfil Roblox.</li>
            <li>Volte e clique em verificar. Depois você pode apagar o código.</li>
          </ol>
          {!nonce ? (
            <button className={btnPrimary} onClick={createChallenge} disabled={busy}>{busy ? "Gerando..." : "Gerar código"}</button>
          ) : (
            <>
              <div className="rounded-lg border border-line bg-coal p-4 text-center font-mono text-lg tracking-wider" data-testid="nonce">{nonce}</div>
              <div className="flex gap-3">
                <button className={btnPrimary} onClick={verifyChallenge} disabled={busy}>{busy ? "Verificando..." : "Já coloquei, verificar"}</button>
                <button className={btnGhost} onClick={() => navigator.clipboard?.writeText(nonce)}>Copiar código</button>
              </div>
            </>
          )}
          <p className="text-xs text-mute">Se sua descrição estiver privada ou indisponível, não conseguimos verificar a conta — nunca contornamos a privacidade do Roblox.</p>
        </div>
      )}

      {step === "issue" && profile && plan === "free" && (
        <div className="space-y-4">
          <p className="text-sm font-medium">Tudo certo. Gere sua chave FREE.</p>
          <p className="text-sm text-dim">Uma chave por dia por conta. Ela é exibida apenas uma vez.</p>
          <button className={btnPrimary} onClick={issue} disabled={busy}>{busy ? "Gerando..." : "Gerar chave FREE"}</button>
        </div>
      )}

      {step === "issue" && profile && plan === "premium" && (
        <div className="space-y-4">
          <p className="text-sm font-medium">Libere o Premium com a Game Pass</p>
          {cfg && !cfg.premium_available ? (
            <p className="rounded-lg border border-warn/40 bg-warn/10 p-4 text-sm text-warn">
              O Premium ainda não foi configurado pelo proprietário (Game Pass, URL ou API Key ausentes). Nada será liberado até lá.
            </p>
          ) : (
            <>
              <ol className="list-decimal space-y-1 pl-5 text-sm text-dim">
                <li>Compre a Game Pass na página oficial do Roblox.</li>
                <li>Seu inventário precisa estar público para a verificação.</li>
                <li>Volte e clique em verificar compra.</li>
              </ol>
              <div className="flex flex-wrap gap-3">
                {cfg?.gamepass_url && (
                  <a className={btnPrimary} href={cfg.gamepass_url} target="_blank" rel="noopener noreferrer">Comprar Game Pass</a>
                )}
                <button className={btnGhost} onClick={issue} disabled={busy}>{busy ? "Verificando..." : "Já comprei, verificar"}</button>
              </div>
            </>
          )}
        </div>
      )}

      {step === "key" && issued && (
        <div className="space-y-4">
          <p className="text-sm font-medium">Sua chave {issued.plan.toUpperCase()}</p>
          <textarea
            ref={keyBox}
            readOnly
            rows={3}
            value={issued.license_key}
            aria-label="Chave de licença"
            onFocus={(e) => e.currentTarget.select()}
            className="w-full resize-none rounded-lg border border-brand/40 bg-coal p-4 font-mono text-sm leading-relaxed outline-none"
          />
          <p className="rounded-lg border border-warn/40 bg-warn/10 p-3 text-xs text-warn">
            Copie agora: por segurança só guardamos um hash da chave e ela não poderá ser mostrada de novo.
          </p>
          <div className="flex flex-wrap gap-3">
            <button className={btnPrimary} onClick={copyKey}>{copied ? "Copiada ✓" : "Copiar chave"}</button>
            <button className={btnGhost} onClick={acknowledge} disabled={busy || !copied} title={copied ? "" : "Copie a chave primeiro"}>
              {busy ? "Confirmando..." : "Já copiei minha chave"}
            </button>
          </div>
        </div>
      )}

      {step === "done" && (
        <div className="space-y-4">
          <p className="text-lg font-semibold">Chave confirmada ✓</p>
          <ol className="list-decimal space-y-1 pl-5 text-sm text-dim">
            <li>Copie o comando de carregamento abaixo.</li>
            <li>Cole e execute no seu executor Roblox.</li>
            <li>O script será carregado pelo link oficial do DiploPianoGUI.</li>
          </ol>
          <div className="flex flex-wrap gap-3">
            <button
              className={btnPrimary}
              onClick={async () => {
                const command = `loadstring(game:HttpGet("${window.location.origin}/api/executor/download"))()`;
                try {
                  await navigator.clipboard.writeText(command);
                  setNotice("Link do script copiado! Cole o comando no executor.");
                } catch {
                  setNotice(command);
                }
              }}
            >
              Copiar link do script
            </button>
            <button className={btnGhost} onClick={reset}>Voltar</button>
          </div>
        </div>
      )}

      {error && <p role="alert" className="mt-5 rounded-lg border border-brand/40 bg-brand/10 p-3 text-sm text-brand-hover">{error}</p>}
      {notice && <p className="mt-5 rounded-lg border border-line bg-coal p-3 text-sm text-dim">{notice}</p>}
    </div>
  );
}
