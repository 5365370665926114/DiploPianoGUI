import { planDefaults } from "@/server/config";
import { Portal } from "@/components/Portal";

export const dynamic = "force-dynamic";

function Check({ children }: { children: React.ReactNode }) {
  return (
    <li className="flex items-start gap-3 text-sm text-dim">
      <span aria-hidden className="mt-1.5 h-1.5 w-1.5 shrink-0 rounded-full bg-brand" />
      <span>{children}</span>
    </li>
  );
}

export default function HomePage() {
  const free = planDefaults("free");
  const premium = planDefaults("premium");

  return (
    <div>
      <header className="border-b border-line/70 bg-ink/80 backdrop-blur">
        <div className="mx-auto flex max-w-6xl items-center justify-between px-6 py-4">
          <a href="#top" className="flex items-center gap-3 font-semibold tracking-tight">
            <span className="grid h-8 w-8 place-items-center rounded-lg bg-brand text-sm font-bold">D</span>
            DiploPiano
          </a>
          <nav aria-label="Principal" className="flex items-center gap-6 text-sm text-dim">
            <a className="hover:text-fg" href="#planos">Planos</a>
            <a className="hover:text-fg" href="#como-usar">Como usar</a>
            <a className="hover:text-fg" href="#limites">Transparência</a>
          </nav>
        </div>
      </header>

      <main id="top">
        <section className="mx-auto max-w-6xl px-6 pb-14 pt-20 sm:pt-28">
          <p className="mb-5 inline-flex items-center gap-2 rounded-full border border-line bg-panel px-3 py-1 text-xs text-dim">
            <span className="h-1.5 w-1.5 rounded-full bg-brand" /> Para executores Roblox · sem Roblox Studio
          </p>
          <h1 className="max-w-3xl text-5xl font-semibold leading-[1.05] tracking-tight sm:text-6xl">DiploPianoGUI</h1>
          <p className="mt-5 max-w-xl text-lg text-dim">Sua biblioteca musical para tocar no Roblox.</p>
          <div className="mt-9 flex flex-wrap gap-3">
            <a href="#planos" className="rounded-lg bg-brand px-5 py-3 text-sm font-semibold transition hover:bg-brand-hover active:bg-brand-press">
              Começar agora
            </a>
            <a href="/api/executor/download" className="rounded-lg border border-line bg-panel px-5 py-3 text-sm font-semibold text-fg transition hover:bg-raised">
              Baixar script (.lua)
            </a>
          </div>
        </section>

      <section id="preview-gui" aria-labelledby="preview-h" className="mx-auto max-w-6xl px-6 pb-12 pt-4">
        <div className="mb-7 flex flex-wrap items-end justify-between gap-4">
          <div>
            <p className="mb-2 text-xs font-semibold uppercase tracking-[0.2em] text-brand">Interface em destaque</p>
            <h2 id="preview-h" className="text-3xl font-semibold tracking-tight sm:text-4xl">Veja o DiploPianoGUI por dentro</h2>
            <p className="mt-3 max-w-xl text-sm leading-6 text-dim">Uma prévia visual da biblioteca, dos controles e do player — antes de gerar sua chave.</p>
          </div>
          <span className="rounded-full border border-line bg-panel px-3 py-1.5 text-xs text-mute">Prévia ilustrativa · interface desktop</span>
        </div>

        <div className="group relative mx-auto max-w-5xl overflow-hidden rounded-2xl border border-white/10 bg-[#08090d] shadow-[0_30px_100px_rgba(0,0,0,.55)]">
          <div aria-hidden className="pointer-events-none absolute -inset-1 bg-brand/5 opacity-0 blur-2xl transition duration-700 group-hover:opacity-100" />
          <div className="flex h-10 items-center gap-2 border-b border-white/[0.07] bg-[#101117] px-4">
            <span className="h-2.5 w-2.5 rounded-full bg-[#ff5d62]" /><span className="h-2.5 w-2.5 rounded-full bg-[#e5ad4e]" /><span className="h-2.5 w-2.5 rounded-full bg-[#54bd83]" />
            <span className="ml-3 text-[10px] font-medium tracking-[0.18em] text-white/35">DIPLO PIANO · MUSIC HUB</span>
            <span className="ml-auto rounded-md border border-white/10 px-2 py-1 text-[9px] text-white/40">ONLINE</span>
          </div>
          <div className="grid min-h-[350px] grid-cols-[68px_1fr] sm:grid-cols-[185px_1fr]">
            <aside className="border-r border-white/[0.06] bg-[#0d0e13] p-2 sm:p-4">
              <div className="mb-7 hidden items-center gap-2 sm:flex">
                <div className="grid h-8 w-8 place-items-center rounded-lg bg-brand text-xs font-black">D</div>
                <div><p className="text-xs font-bold tracking-wide">DIPLO</p><p className="text-[9px] tracking-[0.2em] text-white/35">MUSIC STUDIO</p></div>
              </div>
              <div className="space-y-2 text-[10px] sm:text-xs">
                {[
                  ["⌂","Início"],["♫","Biblioteca"],["◷","Histórico"],["♡","Favoritos"],["▦","Comunidade"]
                ].map(([icon,label],i)=><div key={label} className={`flex items-center gap-3 rounded-lg px-2 py-2.5 ${i===1?"bg-brand/15 text-brand":"text-white/45"}"><span className="w-4 text-center text-sm">{icon}</span><span className="hidden sm:inline">{label}</span>{i===1&&<span className="ml-auto hidden h-1.5 w-1.5 rounded-full bg-brand sm:block" />}</div>)}
              </div>
              <div className="mt-8 hidden rounded-xl border border-white/[0.06] bg-white/[0.02] p-3 sm:block"><p className="text-[9px] uppercase tracking-widest text-white/30">Sua conta</p><p className="mt-2 text-xs font-medium">Plano FREE</p><div className="mt-2 h-1 overflow-hidden rounded-full bg-white/10"><div className="h-full w-2/3 rounded-full bg-brand" /></div><p className="mt-1 text-[9px] text-white/35">Sessões disponíveis</p></div>
            </aside>
            <div className="min-w-0 p-4 sm:p-7">
              <div className="flex flex-wrap items-center justify-between gap-3">
                <div><p className="text-[9px] uppercase tracking-[0.22em] text-brand">Sua coleção</p><h3 className="mt-1 text-xl font-semibold tracking-tight sm:text-2xl">Biblioteca musical</h3></div>
                <div className="rounded-lg border border-white/10 bg-white/[0.03] px-3 py-2 text-[10px] text-white/35">⌕ <span className="ml-2">Buscar música...</span></div>
              </div>
              <div className="mt-5 flex gap-2 border-b border-white/[0.07] pb-3 text-[10px] sm:text-xs"><span className="rounded-md bg-white/10 px-3 py-1.5 text-white">Todas</span><span className="px-2 py-1.5 text-white/35">Clássicas</span><span className="px-2 py-1.5 text-white/35">Anime</span><span className="px-2 py-1.5 text-white/35">Games</span></div>
              <div className="mt-4 space-y-2">
                {[
                  ["01","MOONLIGHT SONATA","Ludwig van Beethoven","BPM 60","#6d526f"],
                  ["02","MERRY-GO-ROUND","Joe Hisaishi","BPM ี้ย"," #725b43"],
                  ["03","RIVER FLOWS IN YOU","Yiruma","BPM ไม่"," #315c66"]
                ].map(([n,title,artist,meta,tone],i)=><div key={title} className={`flex items-center gap-3 rounded-xl border px-2.5 py-2.5 transition duration-300 hover:translate-x-1 hover:border-brand/40 sm:px-3 ${i===0?"border-brand/25 bg-brand/[0.06]":"border-white/[0.06] bg-white/[0.015]"}`}>
                  <div className="grid h-9 w-9 shrink-0 place-items-center rounded-lg text-[10px] font-bold text-white/80 sm:h-11 sm:w-11" style={{background:`linear-gradient(145deg,${tone.trim()},#15151c)`}}>{n}</div>
                  <div className="min-w-0 flex-1"><p className="truncate text-[10px] font-semibold tracking-wide sm:text-xs">{title}</p><p className="mt-1 truncate text-[9px] text-white/35 sm:text-[10px]">{artist}</p></div>
                  <span className="hidden text-[9px] text-white/30 sm:block">{meta.replace("BPM 60","BPM 60").replace("BPM ี้ย","BPM —").replace("BPM ไม่","BPM —")}</span><span className="grid h-7 w-7 place-items-center rounded-full bg-brand text-[10px] text-white transition hover:scale-110">▶</span>
                </div>)}
              </div>
              <div className="mt-5 rounded-xl border border-white/[0.07] bg-[#111219] p-3 sm:p-4">
                <div className="flex items-center gap-3"><div className="grid h-9 w-9 place-items-center rounded-lg bg-gradient-to-br from-[#795e82] to-[#24202b] text-xs">♫</div><div className="min-w-0 flex-1"><p className="truncate text-[10px] font-semibold">Moonlight Sonata</p><p className="mt-1 text-[9px] text-white/35">Beethoven · Reprodução demonstrativa</p></div><span className="text-xs text-white/60">Ⅱ</span><span className="text-xs text-brand">♡</span></div>
                <div className="mt-3 flex items-center gap-2"><span className="text-[8px] text-white/30">1:24</span><div className="h-1 flex-1 overflow-hidden rounded-full bg-white/10"><div className="h-full w-[38%] rounded-full bg-brand" /></div><span className="text-[8px] text-white/30">3:46</span></div>
              </div>
            </div>
          </div>
          <div className="flex items-center justify-between border-t border-white/[0.06] bg-[#0c0d12] px-4 py-3"><span className="text-[9px] text-white/30">DIPLOPIANOGUI · PREVIEW</span><span className="text-[9px] text-white/35">Visual demonstrativo, não conectado ao Roblox</span></div>
        </div>
      </section>

        <section id="planos" aria-labelledby="planos-h" className="mx-auto max-w-6xl px-6 py-10">
          <h2 id="planos-h" className="sr-only">Planos</h2>
          <div className="grid gap-5 md:grid-cols-2">
            <article className="flex flex-col rounded-2xl border border-line bg-panel p-8">
              <p className="text-xs font-medium uppercase tracking-[0.14em] text-mute">FREE</p>
              <p className="mt-2 text-3xl font-semibold">Gratuito</p>
              <ul className="mt-6 flex-1 space-y-3">
                <Check>Até {free.dailyPlayLimit} sessões de reprodução iniciadas por dia</Check>
                <Check>Histórico das últimas {free.historyLimit} músicas</Check>
                <Check>Biblioteca oficial</Check>
                <Check>Sem biblioteca da comunidade</Check>
                <Check>Favoritos (até {free.favoritesLimit})</Check>
              </ul>
              <a href="#assistente" data-plan="free" className="mt-8 rounded-lg bg-raised px-5 py-3 text-center text-sm font-semibold transition hover:bg-line" id="cta-free">
                GERAR CHAVE FREE
              </a>
            </article>

            <article className="relative flex flex-col overflow-hidden rounded-2xl border border-brand/50 bg-panel p-8">
              <div aria-hidden className="pointer-events-none absolute -right-24 -top-24 h-64 w-64 rounded-full bg-brand/10 blur-3xl" />
              <p className="text-xs font-medium uppercase tracking-[0.14em] text-brand">PREMIUM</p>
              <p className="mt-2 text-3xl font-semibold">Sem limite diário</p>
              <ul className="mt-6 flex-1 space-y-3">
                <Check>Sem cota diária de reprodução</Check>
                <Check>Biblioteca oficial</Check>
                <Check>Biblioteca da comunidade</Check>
                <Check>Histórico ampliado (até {premium.historyLimit})</Check>
                <Check>Favoritos ampliados (até {premium.favoritesLimit})</Check>
              </ul>
              <a href="#assistente" data-plan="premium" className="mt-8 rounded-lg bg-brand px-5 py-3 text-center text-sm font-semibold transition hover:bg-brand-hover active:bg-brand-press" id="cta-premium">
                DESBLOQUEAR PREMIUM
              </a>
            </article>
          </div>
        </section>

        <section id="assistente" aria-labelledby="assistente-h" className="mx-auto max-w-3xl scroll-mt-8 px-6 py-14">
          <h2 id="assistente-h" className="text-2xl font-semibold tracking-tight">Obtenha sua chave</h2>
          <p className="mt-2 text-sm text-dim">Use somente o nome de usuário público. Nunca pedimos senha, cookie ou código de login do Roblox.</p>
          <Portal />
        </section>

        <section id="como-usar" className="mx-auto max-w-6xl px-6 py-14">
          <h2 className="text-2xl font-semibold tracking-tight">Como usar no executor</h2>
          <ol className="mt-6 grid gap-4 md:grid-cols-4">
            {[
              ["1", "Gere a chave", "Escolha FREE ou PREMIUM, confirme sua conta e copie a chave (mostrada uma única vez)."],
              ["2", "Baixe o script", "O arquivo DiploPianoGUI.lua é único e independente. Nada para criar no Studio."],
              ["3", "Execute", "Abra o arquivo no seu executor e execute. A interface é criada em tempo real."],
              ["4", "Informe a chave", "O servidor valida a licença e libera somente os recursos do seu plano."],
            ].map(([n, t, d]) => (
              <li key={n} className="rounded-xl border border-line bg-panel p-5">
                <span className="text-xs font-semibold text-brand">PASSO {n}</span>
                <p className="mt-2 font-medium">{t}</p>
                <p className="mt-1 text-sm text-dim">{d}</p>
              </li>
            ))}
          </ol>
        </section>

        <section id="limites" className="mx-auto max-w-6xl px-6 pb-24 pt-6">
          <div className="rounded-2xl border border-line bg-coal p-8">
            <h2 className="text-xl font-semibold tracking-tight">Transparência sobre segurança</h2>
            <div className="mt-4 grid gap-6 text-sm text-dim md:grid-cols-2">
              <p>
                Executores rodam no computador do usuário, então nenhum código cliente é inviolável. O servidor decide plano, cota, catálogo e
                histórico a cada requisição; o cliente nunca é a fonte da verdade.
              </p>
              <p>
                Sua chave fica vinculada ao UserId verificado no portal, o que reduz o compartilhamento casual. Dentro do executor, esse vínculo
                é uma checagem de consistência, não uma autenticação forte do Roblox. A contagem de uma música depende da confirmação enviada pelo cliente.
              </p>
            </div>
          </div>
        </section>
      </main>

      <footer className="border-t border-line/70 py-8 text-center text-xs text-mute">
        DiploPianoGUI — não afiliado à Roblox Corporation. © {new Date().getFullYear()}
      </footer>
    </div>
  );
}
