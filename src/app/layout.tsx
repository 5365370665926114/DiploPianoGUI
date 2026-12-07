import type { Metadata, Viewport } from "next";
import type { ReactNode } from "react";
import "./globals.css";

export const metadata: Metadata = {
  title: "DiploPianoGUI — Sua biblioteca musical para tocar no Roblox",
  description: "Gere sua chave FREE ou desbloqueie o Premium para usar o DiploPianoGUI no seu executor Roblox.",
};

export const viewport: Viewport = { themeColor: "#090a0d", colorScheme: "dark" };

export default function RootLayout({ children }: { children: ReactNode }) {
  return (
    <html lang="pt-BR">
      <body className="min-h-screen bg-ink text-fg antialiased">{children}</body>
    </html>
  );
}
