import { planDefaults } from "@/server/config";
import { Portal } from "@/components/Portal";

export const dynamic = "force-dynamic";

const features = [
  { icon: "♫", title: "Biblioteca organizada", text: "Encontre músicas por nome, artista e categoria em uma interface feita para descobrir." },
  { icon: "◷", title: "Histórico e favoritos", text: "Volte rapidamente às faixas que você ouviu e mantenha suas escolhas por perto." },
  { icon: "⌁", title: "Player integrado", text: "Controles claros, fila de reprodução e acesso rápido sem sair da biblioteca." },
] as const;

const steps = [
  ["01", "Escolha seu plano", "Comece no FREE ou desbloqueie os recursos PREMIUM."],
  ["02", "Confirme sua conta", "Informe seu usuário Roblox e conclua a verificação solicitada."],
  ["03", "Copie sua chave", "A chave é exibida uma única vez. Guarde-a em um local seguro."],
  ["04", "Abra o DiploPiano", "Execute o script no executor e valide sua licença."],
] as const;

function Check({ children }: { children: React.ReactNode }) {
  return <li className="flex items-start gap-3 text-sm text-dim"><span aria-hidden className="mt-1 grid h-5 w-5 shrink-0 place-items-center rounded-full bg-brand/10 text-[11px] text-brand">✓</span><span>{children}</span></li>;
}

function SectionHeading({ eyebrow, title, text }: { eyebrow: string; title: string; text: string }) {
  return <div className="mx-auto mb-12 max-w-2xl text-center"><p className="mb-3 text-[11px] font-bold uppercase tracking-[.28em] text-brand">{eyebrow}</p><h2 className="text-3xl font-semibold tracking-[-.04em] sm:text-4xl">{title}</h2><p className="mt-4 text-sm leading-7 text-dim sm:text-base">{text}</p></div>;
}

function GuiPreview() {
  const songs = [
    ["01", "MOONLIGHT SONATA", "Ludwig van Beethoven", "60 BPM", "cover-a"],
    ["02", "MERRY-GO-ROUND", "Joe Hisaishi", "PIANO", "cover-b"],
    ["03", "RIVER FLOWS IN YOU", "Yiruma", "PIANO", "cover-c"],
  ] as const;
  return (
    <div className="preview-shell">
      <div className="preview-window">
        <div className="preview-topbar"><div className="flex items-center gap-2"><i /><i /><i /></div><span className="ml-4 text-[10px] font-semibold tracking-[.22em] text-white/40">DIPLO / MUSIC STUDIO</span><span className="ml-auto flex items-center gap-2 rounded-full border border-emerald-400/20 bg-emerald-400/[.07] px-3 py-1 text-[9px] font-semibold tracking-wider text-emerald-300"><b className="h-1.5 w-1.5 rounded-full bg-emerald-400" /> ONLINE</span></div>
        <div className="preview-body">
          <aside className="preview-sidebar"><div className="mb-8 flex items-center gap-3"><span className="grid h-9 w-9 place-items-center rounded-xl bg-brand text-sm font-black shadow-lg shadow-brand/20">D</span><span><b className="block text-xs tracking-widest">DIPLO</b><small className="text-[9px] tracking-[.2em] text-white/35">PIANO GUI</small></span></div><div className="space-y-2">{[["⌂","Início"],["♫","Script Hub"],["♡","Favoritos"],["◷","Histórico"],["⚙","Configurações"]].map(([ic,label],i)=><div key={label} className={i===1?"preview-nav active":"preview-nav"}><span>{ic}</span>{label}</div>)}</div><div className="mt-auto rounded-xl border border-white/[.07] bg-white/[.025] p-3"><small className="text-[9px] uppercase tracking-widest text-white/35">Seu plano</small><b className="mt-2 block text-xs">FREE MEMBER</b><div className="mt-3 h-1 overflow-hidden rounded-full bg-white/10"><div className="h-full w-2/3 rounded-full bg-brand" /></div><small className="mt-2 block text-[9px] text-white/35">Sessões disponíveis</small></div></aside>
          <div className="preview-content"><div className="flex flex-wrap items-end justify-between gap-3"><div><p className="text-[9px] font-bold uppercase tracking-[.25em] text-brand">SUA COLEÇÃO</p><h3 className="mt-2 text-xl font-semibold tracking-tight sm:text-2xl">Biblioteca musical</h3><p className="mt-1 text-[10px] text-white/35">Descubra sua próxima música.</p></div><span className="rounded-lg border border-white/10 bg-white/[.03] px-3 py-2 text-[10px] text-white/35">⌕ &nbsp; Buscar música...</span></div>
            <div className="mt-6 flex flex-wrap gap-2 border-b border-white/[.07] pb-4"><span className="preview-filter selected">Todas</span><span className="preview-filter">Clássicas</span><span className="preview-filter">Anime</span><span className="preview-filter">Games</span></div>
            <div className="mt-4 space-y-2">{songs.map(([n,title,artist,meta,cover])=><div key={title} className="preview-song"><span className={`preview-cover ${cover}`}>{n}</span><span className="min-w-0 flex-1"><b className="block truncate text-[10px] tracking-wide sm:text-xs">{title}</b><small className="mt-1 block truncate text-[9px] text-white/35">{artist}</small></span><small className="hidden text-[9px] text-white/30 sm:block">{meta}</small><span className="grid h-8 w-8 place-items-center rounded-full bg-brand text-[10px] shadow-lg shadow-brand/20">▶</span></div>)}</div>
            <div className="preview-player mt-5"><span className="grid h-10 w-10 place-items-center rounded-lg bg-gradient-to-br from-[#8d3545] to-[#24151d] text-lg">♫</span><span className="min-w-0 flex-1"><b className="block truncate text-[10px]">Moonlight Sonata</b><small className="text-[9px] text-white/35">Beethoven · Reprodução demonstrativa</small></span><span className="text-xs text-white/65">Ⅱ</span><span className="text-xs text-brand">♡</span><div className="absolute bottom-0 left-0 h-[2px] w-[38%] bg-brand shadow-[0_0_12px_#e53950]" /></div>
          </div>
        </div>
        <div className="flex items-center justify-between border-t border-white/[.06] bg-[#0b0c11] px-4 py-3"><small className="text-[8px] tracking-[.18em] text-white/25">DIPLOPIANOGUI · INTERFACE PREVIEW</small><small className="text-[8px] text-white/25">Prévia ilustrativa</small></div>
      </div>
      <div className="preview-glow" aria-hidden />
    </div>
  );
}

export default function HomePage() {
  const free = planDefaults("free");
  const premium = planDefaults("premium");
  return (
    <div className="site-shell">
      <header className="site-header"><div className="mx-auto flex max-w-7xl items-center justify-between px-5 py-4 sm:px-8">
        <a href="#top" className="flex items-center gap-3"><span className="brand-mark">D</span><span className="text-sm font-bold tracking-tight">DIPLO<span className="text-brand">PIANO</span><small className="mt-0.5 block text-[9px] font-medium tracking-[.22em] text-white/35">MUSIC EXPERIENCE</small></span></a>
        <nav aria-label="Principal" className="hidden items-center gap-8 text-xs font-medium text-dim md:flex"><a href="#recursos">Recursos</a><a href="#preview-gui">Interface</a><a href="#planos">Planos</a><a href="#como-usar">Como funciona</a></nav>
        <a href="#planos" className="site-header-cta">Começar agora <span>↗</span></a>
      </div></header>
      <main id="top">
        <section className="hero-section"><div className="hero-grid" aria-hidden /><div className="mx-auto grid max-w-7xl items-center gap-14 px-5 pb-20 pt-20 sm:px-8 lg:grid-cols-[.9fr_1.1fr] lg:gap-10 lg:pb-28 lg:pt-28">
          <div className="hero-copy"><div className="eyebrow"><span className="live-dot" /> EXPERIÊNCIA MUSICAL PARA ROBLOX</div><h1>Seu piano.<br/><span className="hero-gradient">Sua biblioteca.</span><br/>Seu ritmo.</h1><p className="mt-6 max-w-lg text-base leading-8 text-dim sm:text-lg">Uma central musical completa para encontrar, organizar e tocar suas músicas favoritas no Roblox.</p><div className="mt-9 flex flex-wrap gap-3"><a href="#planos" className="btn-primary">Explorar planos <span>↗</span></a><a href="#preview-gui" className="btn-secondary">Conhecer a interface <span>↓</span></a></div><div className="mt-10 flex flex-wrap items-center gap-x-7 gap-y-3 border-t border-white/[.08] pt-6 text-[11px] text-white/45"><span><b className="mr-2 text-brand">✓</b>Biblioteca integrada</span><span><b className="mr-2 text-brand">✓</b>Player dedicado</span><span><b className="mr-2 text-brand">✓</b>Chave vinculada à conta</span></div></div>
          <div className="hero-visual"><div className="hero-orbit orbit-one" /><div className="hero-orbit orbit-two" /><div className="hero-note note-one">♪</div><div className="hero-note note-two">♫</div><GuiPreview /></div>
        </div></section>
        <section id="recursos" className="mx-auto max-w-7xl px-5 py-20 sm:px-8"><SectionHeading eyebrow="Feito para ouvir melhor" title="Tudo em um só lugar" text="Uma interface pensada para deixar a experiência simples: menos procura, mais música."/><div className="grid gap-4 md:grid-cols-3">{features.map((f,i)=><article key={f.title} className="feature-card" style={{animationDelay:`${i*100}ms`}}><span className="feature-icon">{f.icon}</span><h3 className="mt-6 text-lg font-semibold">{f.title}</h3><p className="mt-3 text-sm leading-7 text-dim">{f.text}</p><span className="feature-index">0{i+1}</span></article>)}</div></section>
        <section id="preview-gui" className="preview-section"><div className="mx-auto max-w-7xl px-5 py-20 sm:px-8"><SectionHeading eyebrow="Por dentro do Diplo" title="Uma GUI feita para sua música" text="Conheça a organização da biblioteca, a navegação e o player antes de gerar sua chave."/><GuiPreview /></div></section>
        <section id="planos" className="mx-auto max-w-7xl px-5 py-24 sm:px-8"><SectionHeading eyebrow="Escolha sua experiência" title="Comece grátis. Evolua quando quiser." text="Os recursos e limites são aplicados pelo servidor conforme o plano da sua licença."/><div className="mx-auto grid max-w-4xl gap-5 md:grid-cols-2">
          <article className="plan-card"><div className="flex items-center justify-between"><span className="plan-label">STARTER</span><span className="plan-tag">GRATUITO</span></div><h3 className="mt-5 text-3xl font-semibold">FREE</h3><p className="mt-2 text-sm text-dim">Para começar a explorar.</p><ul className="mt-8 flex-1 space-y-4"><Check>Até {free.dailyPlayLimit} sessões por dia</Check><Check>Histórico das últimas {free.historyLimit} músicas</Check><Check>Biblioteca oficial</Check><Check>Até {free.favoritesLimit} favoritos</Check><li className="border-t border-white/[.08] pt-4 text-sm text-white/35">Biblioteca da comunidade não incluída</li></ul><a href="#assistente" data-plan="free" className="plan-button plan-button-muted" id="cta-free">Gerar chave FREE <span>→</span></a></article>
          <article className="plan-card plan-card-premium"><div className="premium-aura" aria-hidden/><div className="relative flex items-center justify-between"><span className="plan-label text-brand">EXPERIÊNCIA COMPLETA</span><span className="plan-tag plan-tag-premium">PREMIUM</span></div><h3 className="relative mt-5 text-3xl font-semibold">PREMIUM</h3><p className="relative mt-2 text-sm text-dim">Mais liberdade para sua biblioteca.</p><ul className="relative mt-8 flex-1 space-y-4"><Check>Sem cota diária de reprodução</Check><Check>Biblioteca oficial e da comunidade</Check><Check>Histórico ampliado: {premium.historyLimit}</Check><Check>Favoritos ampliados: {premium.favoritesLimit}</Check></ul><a href="#assistente" data-plan="premium" className="plan-button plan-button-primary" id="cta-premium">Desbloquear PREMIUM <span>→</span></a></article>
        </div></section>
        <section id="como-usar" className="how-section"><div className="mx-auto max-w-7xl px-5 py-20 sm:px-8"><SectionHeading eyebrow="Comece em poucos passos" title="Do portal ao piano" text="O processo de ativação foi organizado para confirmar sua conta e liberar a licença correta."/><ol className="grid gap-4 sm:grid-cols-2 lg:grid-cols-4">{steps.map(([n,title,desc])=><li key={n} className="step-card"><span className="step-number">{n}</span><h3 className="mt-6 font-semibold">{title}</h3><p className="mt-2 text-sm leading-6 text-dim">{desc}</p></li>)}</ol></div></section>
        <section id="assistente" className="mx-auto max-w-4xl scroll-mt-20 px-5 py-24 sm:px-8"><div className="mb-10 text-center"><p className="mb-3 text-[11px] font-bold uppercase tracking-[.28em] text-brand">ATIVAÇÃO SEGURA</p><h2 className="text-3xl font-semibold tracking-tight sm:text-4xl">Ative seu DiploPiano</h2><p className="mx-auto mt-4 max-w-xl text-sm leading-7 text-dim">Use seu nome de usuário público. Nunca solicitamos senha, cookie ou código de login do Roblox.</p></div><Portal /></section>
        <section id="limites" className="mx-auto max-w-7xl px-5 pb-20 sm:px-8"><div className="security-card"><span className="security-icon">⌑</span><div><p className="text-[10px] font-bold uppercase tracking-[.24em] text-brand">TRANSPARÊNCIA</p><h2 className="mt-2 text-lg font-semibold">Segurança e limites claros</h2><p className="mt-2 max-w-3xl text-sm leading-7 text-dim">O servidor controla plano, cota, catálogo e histórico. Como executores rodam código no ambiente do usuário, nenhum cliente é inviolável; a chave é vinculada ao UserId verificado para reduzir compartilhamento casual.</p></div></div></section>
      </main>
      <footer className="site-footer"><div className="mx-auto flex max-w-7xl flex-col gap-4 px-5 py-8 text-xs text-white/35 sm:flex-row sm:items-center sm:justify-between sm:px-8"><span>© {new Date().getFullYear()} DiploPianoGUI. Todos os direitos reservados.</span><span>Não afiliado à Roblox Corporation.</span></div></footer>
    </div>
  );
}
