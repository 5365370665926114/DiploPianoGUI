import type { Metadata, Viewport } from "next";
import type { ReactNode } from "react";
import "./globals.css";

export const metadata: Metadata = {
  title: "DiploPianoGUI — Music Hub para Roblox",
  description: "Descubra, organize e toque suas músicas favoritas no Roblox com a biblioteca e o player do DiploPianoGUI.",
};

export const viewport: Viewport = { themeColor: "#08090c", colorScheme: "dark" };

export default function RootLayout({ children }: { children: ReactNode }) {
  return (
    <html lang="pt-BR">
      <body className="min-h-screen bg-ink text-fg antialiased">{children}</body>
    </html>
  );
}
