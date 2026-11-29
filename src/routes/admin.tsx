import { useEffect, useState } from "react";
import { createFileRoute, Link, useNavigate } from "@tanstack/react-router";

import { Button } from "@/components/ui/button";
import { supabase } from "@/integrations/supabase/client";

export const Route = createFileRoute("/admin")({
  ssr: false,
  head: () => ({
    meta: [
      { title: "Administration | Supply Ledger" },
      { name: "description", content: "Administrator access for the Supply Ledger workspace." },
      { property: "og:title", content: "Administration | Supply Ledger" },
      { property: "og:description", content: "Administrator access for the Supply Ledger workspace." },
      { property: "og:type", content: "website" },
      { name: "twitter:card", content: "summary_large_image" },
    ],
  }),
  component: AdminPage,
});

function AdminPage() {
  const navigate = useNavigate();
  const [authorized, setAuthorized] = useState<boolean | null>(null);

  useEffect(() => {
    let active = true;

    async function checkAccess() {
      const { data: { user } } = await supabase.auth.getUser();
      if (!user) {
        if (active) await navigate({ to: "/auth", search: { from: "admin" }, replace: true });
        return;
      }

      const { data, error } = await supabase
        .from("user_roles")
        .select("role")
        .eq("user_id", user.id)
        .eq("role", "admin")
        .maybeSingle();

      if (active) setAuthorized(!error && data?.role === "admin");
    }

    void checkAccess();
    return () => {
      active = false;
    };
  }, [navigate]);

  if (authorized === null) {
    return <main className="mx-auto w-full max-w-7xl px-4 py-10 sm:px-6" aria-busy="true">Checking administrator access…</main>;
  }

  if (!authorized) {
    return (
      <main className="mx-auto w-full max-w-7xl px-4 py-10 sm:px-6">
        <h1 className="text-2xl font-semibold text-foreground">Access restricted</h1>
        <p className="mt-2 text-sm text-muted-foreground">Administrator access is required to open this area.</p>
        <Button asChild className="mt-6" variant="outline"><Link to="/">Back to suppliers</Link></Button>
      </main>
    );
  }

  return (
    <main className="mx-auto w-full max-w-7xl px-4 py-10 sm:px-6">
      <p className="text-xs font-semibold uppercase tracking-[0.12em] text-primary">Supply Ledger</p>
      <h1 className="mt-2 text-3xl font-semibold text-foreground">Administration</h1>
      <p className="mt-2 text-sm text-muted-foreground">Administrator access is active for this account.</p>
    </main>
  );
}