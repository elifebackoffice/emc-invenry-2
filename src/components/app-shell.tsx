import { useEffect, useState, type FormEvent, type ReactNode } from "react";
import { useQueryClient } from "@tanstack/react-query";
import { Link, useNavigate, useRouter } from "@tanstack/react-router";
import { Boxes, CircleUserRound, LogOut, Settings2 } from "lucide-react";

import { Button } from "@/components/ui/button";
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog";
import { Input } from "@/components/ui/input";
import { supabase } from "@/integrations/supabase/client";
import type { Tables } from "@/integrations/supabase/types";

type AccountProfile = Pick<Tables<"profiles">, "display_name" | "avatar_url" | "preferences">;

export function AppShell({ children }: { children: ReactNode }) {
  const queryClient = useQueryClient();
  const navigate = useNavigate();
  const router = useRouter();
  const [user, setUser] = useState<{ id: string; email: string | undefined } | null>(null);
  const [profile, setProfile] = useState<AccountProfile | null>(null);
  const [profileOpen, setProfileOpen] = useState(false);
  const [displayName, setDisplayName] = useState("");
  const [savingProfile, setSavingProfile] = useState(false);
  const [profileMessage, setProfileMessage] = useState("");
  const [isAdmin, setIsAdmin] = useState(false);

  useEffect(() => {
    let active = true;
    void supabase.auth.getUser().then(({ data }) => {
      if (active) setUser(data.user ? { id: data.user.id, email: data.user.email } : null);
    });

    const { data: { subscription } } = supabase.auth.onAuthStateChange((event, session) => {
      if (event !== "SIGNED_IN" && event !== "SIGNED_OUT" && event !== "USER_UPDATED") return;
      const nextUser = session?.user;
      setUser(nextUser ? { id: nextUser.id, email: nextUser.email } : null);
      if (event === "SIGNED_OUT") {
        setProfile(null);
        setIsAdmin(false);
      } else {
        void queryClient.invalidateQueries();
      }
      void router.invalidate();
    });

    return () => {
      active = false;
      subscription.unsubscribe();
    };
  }, [queryClient, router]);

  useEffect(() => {
    if (!user?.id) {
      setProfile(null);
      setIsAdmin(false);
      return;
    }

    let active = true;
    void Promise.all([
      supabase.from("profiles").select("display_name, avatar_url, preferences").eq("user_id", user.id).maybeSingle(),
      supabase.from("user_roles").select("role").eq("user_id", user.id).eq("role", "admin").maybeSingle(),
    ]).then(([profileResult, roleResult]) => {
      if (!active) return;
      if (profileResult.data) setProfile(profileResult.data);
      setIsAdmin(roleResult.data?.role === "admin");
    });

    return () => {
      active = false;
    };
  }, [user?.id]);

  useEffect(() => {
    setDisplayName(profile?.display_name ?? "");
  }, [profile?.display_name, profileOpen]);

  async function signOut() {
    await queryClient.cancelQueries();
    queryClient.clear();
    await supabase.auth.signOut();
    await navigate({ to: "/auth", search: { from: "home" }, replace: true });
  }

  async function saveProfile(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!user) return;
    setSavingProfile(true);
    setProfileMessage("");
    const { data, error } = await supabase
      .from("profiles")
      .update({ display_name: displayName.trim() || null })
      .eq("user_id", user.id)
      .select("display_name, avatar_url, preferences")
      .maybeSingle();
    if (error || !data) {
      setProfileMessage("Your profile could not be saved. Try again.");
    } else {
      setProfile(data);
      setProfileMessage("Profile saved.");
    }
    setSavingProfile(false);
  }

  return (
    <div className="min-h-screen bg-background">
      <header className="sticky top-0 z-30 border-b bg-card/95 backdrop-blur">
        <div className="mx-auto flex h-[4.25rem] max-w-7xl items-center justify-between gap-4 px-4 sm:px-6">
          <Link className="flex min-w-0 items-center gap-3" to="/">
            <span className="flex size-9 shrink-0 items-center justify-center rounded-md bg-primary text-primary-foreground">
              <Boxes className="size-5" aria-hidden="true" />
            </span>
            <span className="min-w-0">
              <span className="block truncate text-sm font-semibold text-foreground">Supply Ledger</span>
              <span className="hidden text-xs text-muted-foreground sm:block">Supplier operations</span>
            </span>
          </Link>
          <div className="flex shrink-0 items-center gap-1 sm:gap-2">
            {user ? (
              <>
                {isAdmin ? <Button asChild size="sm" variant="outline"><Link to="/admin">Admin panel</Link></Button> : null}
                <Button aria-label="Edit profile" onClick={() => { setProfileMessage(""); setProfileOpen(true); }} size="icon" title="Edit profile" variant="ghost">
                  <CircleUserRound aria-hidden="true" />
                </Button>
                <Button aria-label="Sign out" onClick={() => void signOut()} size="icon" title="Sign out" variant="ghost">
                  <LogOut aria-hidden="true" />
                </Button>
              </>
            ) : (
              <Button asChild size="sm" variant="outline">
                <Link to="/auth" search={{ from: "home" }}>Sign in</Link>
              </Button>
            )}
          </div>
        </div>
      </header>
      {children}

      <Dialog open={profileOpen} onOpenChange={setProfileOpen}>
        <DialogContent>
          <DialogHeader>
            <div className="flex size-10 items-center justify-center rounded-md bg-secondary text-secondary-foreground"><Settings2 className="size-5" aria-hidden="true" /></div>
            <DialogTitle className="mt-3">Account profile</DialogTitle>
            <DialogDescription>{user?.email}</DialogDescription>
          </DialogHeader>
          <form className="space-y-4" onSubmit={saveProfile}>
            <label className="block space-y-2 text-sm font-medium text-foreground">
              Display name
              <Input autoComplete="name" onChange={(event) => setDisplayName(event.currentTarget.value)} value={displayName} />
            </label>
            {profileMessage ? <p className="text-sm text-muted-foreground" role="status">{profileMessage}</p> : null}
            <DialogFooter>
              <Button disabled={savingProfile} type="submit">{savingProfile ? "Saving…" : "Save profile"}</Button>
            </DialogFooter>
          </form>
        </DialogContent>
      </Dialog>
    </div>
  );
}