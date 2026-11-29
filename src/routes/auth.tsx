import { useEffect, useState, type FormEvent } from "react";
import { createFileRoute, useNavigate } from "@tanstack/react-router";
import { ArrowRight, ShieldCheck } from "lucide-react";

import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { supabase } from "@/integrations/supabase/client";

export const Route = createFileRoute("/auth")({
  ssr: false,
  validateSearch: (search: Record<string, unknown>) => ({ from: search["from"] === "admin" ? "admin" as const : "home" as const }),
  head: () => ({
    meta: [
      { title: "Sign in | Supply Ledger" },
      { name: "description", content: "Sign in to your Supply Ledger account." },
      { property: "og:title", content: "Sign in | Supply Ledger" },
      { property: "og:description", content: "Sign in to Supply Ledger." },
      { property: "og:type", content: "website" },
      { name: "twitter:card", content: "summary_large_image" },
    ],
  }),
  component: AuthPage,
});

function AuthPage() {
  const { from } = Route.useSearch();
  const navigate = useNavigate();
  const [mode, setMode] = useState<"sign-in" | "create-account">("sign-in");
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [displayName, setDisplayName] = useState("");
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState("");
  const [error, setError] = useState("");

  useEffect(() => {
    let active = true;
    void supabase.auth.getSession().then(async ({ data }) => {
      if (!data.session || !active) return;
      const destination = await signedInDestination(data.session.user.id, from);
      if (active) await navigate({ to: destination, replace: true });
    });
    return () => {
      active = false;
    };
  }, [from, navigate]);

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setBusy(true);
    setMessage("");
    setError("");

    try {
      if (mode === "sign-in") {
        const { data, error: signInError } = await supabase.auth.signInWithPassword({ email, password });
        if (signInError) throw signInError;
        const destination = await signedInDestination(data.user.id, from);
        await navigate({ to: destination, replace: true });
      } else {
        const { data, error: signUpError } = await supabase.auth.signUp({
          email,
          password,
          options: {
            emailRedirectTo: window.location.origin,
            data: { full_name: displayName.trim() },
          },
        });
        if (signUpError) throw signUpError;
        if (!data.session || !data.user) {
          setMessage("Check your email to confirm your account, then sign in.");
        } else {
          const destination = await signedInDestination(data.user.id, "home");
          await navigate({ to: destination, replace: true });
        }
      }
    } catch (submitError) {
      setError(submitError instanceof Error ? submitError.message : "Unable to continue. Try again.");
    } finally {
      setBusy(false);
    }
  }

  const creating = mode === "create-account";

  return (
    <main className="mx-auto flex min-h-[calc(100vh-4.25rem)] w-full max-w-7xl items-center justify-center px-4 py-12 sm:px-6">
      <section className="w-full max-w-md border bg-card p-6 shadow-sm sm:p-8">
        <div className="flex size-11 items-center justify-center rounded-md bg-primary text-primary-foreground">
          <ShieldCheck className="size-5" aria-hidden="true" />
        </div>
        <p className="mt-6 text-xs font-semibold uppercase tracking-[0.12em] text-primary">Supply Ledger</p>
        <h1 className="mt-2 text-2xl font-semibold text-foreground">{creating ? "Create your account" : "Sign in"}</h1>
        <p className="mt-2 text-sm text-muted-foreground">
          {creating ? "Your account includes a private profile." : from === "admin" ? "Sign in to continue to administration." : "Sign in to manage your account."}
        </p>

        <div className="mt-6 flex border-b" role="tablist" aria-label="Account access">
          <button className={`border-b-2 px-3 py-2 text-sm font-medium ${!creating ? "border-primary text-primary" : "border-transparent text-muted-foreground"}`} onClick={() => { setMode("sign-in"); setMessage(""); setError(""); }} role="tab" aria-selected={!creating} type="button">Sign in</button>
          <button className={`border-b-2 px-3 py-2 text-sm font-medium ${creating ? "border-primary text-primary" : "border-transparent text-muted-foreground"}`} onClick={() => { setMode("create-account"); setMessage(""); setError(""); }} role="tab" aria-selected={creating} type="button">Create account</button>
        </div>

        <form className="mt-6 space-y-4" onSubmit={submit}>
          {creating ? (
            <label className="block space-y-2 text-sm font-medium text-foreground">
              Display name
              <Input autoComplete="name" onChange={(event) => setDisplayName(event.currentTarget.value)} required value={displayName} />
            </label>
          ) : null}
          <label className="block space-y-2 text-sm font-medium text-foreground">
            Email address
            <Input autoComplete="email" onChange={(event) => setEmail(event.currentTarget.value)} required type="email" value={email} />
          </label>
          <label className="block space-y-2 text-sm font-medium text-foreground">
            Password
            <Input autoComplete={creating ? "new-password" : "current-password"} minLength={6} onChange={(event) => setPassword(event.currentTarget.value)} required type="password" value={password} />
          </label>
          {message ? <p className="rounded-md bg-status-good-soft px-3 py-2 text-sm text-status-good" role="status">{message}</p> : null}
          {error ? <p className="rounded-md bg-status-danger-soft px-3 py-2 text-sm text-status-danger" role="alert">{error}</p> : null}
          <Button className="w-full" disabled={busy} type="submit">
            {busy ? "Please wait…" : creating ? "Create account" : "Sign in"}
            <ArrowRight className="size-4" aria-hidden="true" />
          </Button>
        </form>
      </section>
    </main>
  );
}

async function signedInDestination(userId: string, from: "admin" | "home") {
  if (from !== "admin") return "/" as const;
  const { data } = await supabase
    .from("user_roles")
    .select("role")
    .eq("user_id", userId)
    .eq("role", "admin")
    .maybeSingle();
  return data?.role === "admin" ? ("/admin" as const) : ("/" as const);
}