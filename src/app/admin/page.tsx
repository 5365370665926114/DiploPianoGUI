import type { Metadata } from "next";
import { AdminPanel } from "@/components/AdminPanel";

export const metadata: Metadata = { title: "DiploPiano — Administração", robots: { index: false, follow: false } };

export default function AdminPage() {
  return (
    <main className="mx-auto max-w-6xl px-6 py-10">
      <AdminPanel />
    </main>
  );
}
