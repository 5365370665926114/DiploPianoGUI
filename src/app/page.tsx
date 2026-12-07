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
