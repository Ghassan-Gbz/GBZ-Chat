import { useEffect, useRef, useState, type FormEvent } from "react";
import { createUserWithEmailAndPassword, sendEmailVerification, sendPasswordResetEmail, signInWithEmailAndPassword, signOut } from "firebase/auth";
import { Lock, Mail, MailCheck, MessageCircle, ShieldAlert, ShieldCheck, UserRound } from "lucide-react";
import { auth } from "../firebase";
import { useApp } from "../context/AppContext";
import { Btn, Input, Spinner } from "../components/ui";
import { createProfile, isUsernameFree } from "../lib/api";
import { friendlyError, usernameError } from "../lib/util";

function Shell({ children }: { children: React.ReactNode }) {
  const { config } = useApp();
  return (
    <div className="min-h-full flex items-center justify-center p-4 relative overflow-hidden">
      <div className="absolute -top-40 -left-32 w-96 h-96 rounded-full bg-accent/25 blur-3xl" />
      <div className="absolute -bottom-40 -right-32 w-96 h-96 rounded-full bg-sky-500/15 blur-3xl" />
      <div className="relative w-full max-w-md anim-fade-up">
        <div className="flex flex-col items-center mb-6">
          <div className="w-16 h-16 rounded-3xl bg-accent text-accent-fg flex items-center justify-center shadow-2xl shadow-accent/40 mb-3">
            <MessageCircle size={30} />
          </div>
          <h1 className="text-2xl font-extrabold tracking-tight">{config.appName}</h1>
          <p className="text-xs text-muted mt-1">Developed by Ghassan Bin Zia</p>
        </div>
        <div className="bg-panel border border-line rounded-3xl p-6 shadow-2xl">{children}</div>
      </div>
    </div>
  );
}

export function AuthScreen() {
  const { config, fail, toast } = useApp();
  const [mode, setMode] = useState<"login" | "register" | "reset">("login");
  const [email, setEmail] = useState("");
  const [pw, setPw] = useState("");
  const [pw2, setPw2] = useState("");
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState("");

  async function submit(e: FormEvent) {
    e.preventDefault();
    setErr("");
    if (mode === "register" && pw !== pw2) return setErr("Passwords do not match.");
    if (mode === "register" && !config.features.registrations) return setErr("Registrations are currently closed.");
    setBusy(true);
    try {
      if (mode === "login") await signInWithEmailAndPassword(auth, email.trim(), pw);
      else if (mode === "register") {
        const cred = await createUserWithEmailAndPassword(auth, email.trim(), pw);
        sendEmailVerification(cred.user).catch(() => {});
      } else {
        await sendPasswordResetEmail(auth, email.trim());
        toast("If that account exists, a reset link is on its way.");
        setMode("login");
      }
    } catch (ex) {
      setErr(friendlyError(ex));
      if ((ex as { code?: string }).code?.startsWith("auth/network")) fail(ex);
    } finally {
      setBusy(false);
    }
  }

  return (
    <Shell>
      <div className="flex bg-panel2 rounded-2xl p-1 mb-5">
        {(["login", "register"] as const).map((m) => (
          <button key={m} onClick={() => { setMode(m); setErr(""); }} className={`flex-1 py-2 text-sm font-semibold rounded-xl transition ${mode === m || (mode === "reset" && m === "login") ? "bg-panel text-ink shadow" : "text-muted"}`}>
            {m === "login" ? "Sign in" : "Create account"}
          </button>
        ))}
      </div>
      <form onSubmit={submit} className="space-y-4">
        {mode === "reset" && <p className="text-sm text-muted">Enter your e-mail and we'll send a password reset link.</p>}
        <Input label="E-mail" type="email" required autoComplete="email" value={email} onChange={(e) => setEmail(e.target.value)} placeholder="you@example.com" />
        {mode !== "reset" && <Input label="Password" type="password" required minLength={6} autoComplete={mode === "login" ? "current-password" : "new-password"} value={pw} onChange={(e) => setPw(e.target.value)} placeholder="••••••••" />}
        {mode === "register" && <Input label="Confirm password" type="password" required minLength={6} autoComplete="new-password" value={pw2} onChange={(e) => setPw2(e.target.value)} placeholder="••••••••" />}
        {err && <div className="text-sm text-red-300 bg-red-500/10 border border-red-500/30 rounded-xl px-3 py-2">{err}</div>}
        <Btn type="submit" loading={busy} className="w-full">
          {mode === "login" ? <><Lock size={16} /> Sign in</> : mode === "register" ? <><UserRound size={16} /> Create account</> : <><Mail size={16} /> Send reset link</>}
        </Btn>
        {mode === "login" && (
          <button type="button" onClick={() => setMode("reset")} className="w-full text-center text-xs text-muted hover:text-accent">Forgot password?</button>
        )}
        {mode === "reset" && (
          <button type="button" onClick={() => setMode("login")} className="w-full text-center text-xs text-muted hover:text-accent">Back to sign in</button>
        )}
      </form>
      <p className="text-[11px] text-muted text-center mt-5 leading-relaxed">
        Your e-mail is only used for sign-in and is never shown to other users. Messages are not end-to-end encrypted yet.
      </p>
    </Shell>
  );
}

export function SetupProfile() {
  const { user, fail } = useApp();
  const [username, setUsername] = useState("");
  const [name, setName] = useState("");
  const [state, setState] = useState<"idle" | "checking" | "free" | "taken">("idle");
  const [busy, setBusy] = useState(false);
  const tm = useRef<number | undefined>(undefined);
  const err = username ? usernameError(username) : null;

  useEffect(() => {
    window.clearTimeout(tm.current);
    if (!username || err) return setState("idle");
    setState("checking");
    tm.current = window.setTimeout(async () => {
      try { setState((await isUsernameFree(username)) ? "free" : "taken"); } catch { setState("idle"); }
    }, 400);
    return () => window.clearTimeout(tm.current);
  }, [username, err]);

  async function save(e: FormEvent) {
    e.preventDefault();
    if (!user) return;
    setBusy(true);
    try {
      await createProfile(user.uid, username, name || username);
    } catch (ex) {
      if ((ex as { code?: string }).code === "permission-denied") setState("taken");
      fail(ex);
    } finally {
      setBusy(false);
    }
  }

  return (
    <Shell>
      <h2 className="text-lg font-bold mb-1">Choose your identity</h2>
      <p className="text-sm text-muted mb-5">Pick a unique username so people can find you. Your e-mail stays private.</p>
      <form onSubmit={save} className="space-y-4">
        <Input label="Username" value={username} onChange={(e) => setUsername(e.target.value.trim())} placeholder="ghassan123" maxLength={30} autoCapitalize="none" error={err || (state === "taken" ? "That username is taken" : null)} hint={state === "checking" ? "Checking availability…" : state === "free" ? "✓ Available" : "3–30 characters · letters, numbers, underscore · starts with a letter"} />
        <Input label="Display name" value={name} onChange={(e) => setName(e.target.value)} placeholder="Your name" maxLength={50} />
        <Btn type="submit" loading={busy} disabled={!!err || !username || state === "taken"} className="w-full">Continue</Btn>
        <button type="button" onClick={() => signOut(auth)} className="w-full text-xs text-muted hover:text-accent">Sign out</button>
      </form>
    </Shell>
  );
}

export function VerifyScreen() {
  const { user, refreshUser, toast, fail } = useApp();
  const [busy, setBusy] = useState(false);
  const [cool, setCool] = useState(0);

  useEffect(() => {
    if (cool <= 0) return;
    const t = setTimeout(() => setCool(cool - 1), 1000);
    return () => clearTimeout(t);
  }, [cool]);

  // poll gently so verification is picked up automatically
  useEffect(() => {
    const t = setInterval(() => { refreshUser().catch(() => {}); }, 6000);
    return () => clearInterval(t);
  }, [refreshUser]);

  return (
    <Shell>
      <div className="flex flex-col items-center text-center gap-3">
        <div className="w-14 h-14 rounded-2xl bg-accent/15 text-accent flex items-center justify-center"><MailCheck size={28} /></div>
        <h2 className="text-lg font-bold">Verify your e-mail</h2>
        <p className="text-sm text-muted">We sent a verification link to <b className="text-ink">{user?.email}</b>. Open it, then come back — this page updates automatically.</p>
        <Btn className="w-full" loading={busy} onClick={async () => { setBusy(true); try { await refreshUser(); if (!auth.currentUser?.emailVerified) toast("Not verified yet."); } catch (e) { fail(e); } finally { setBusy(false); } }}>
          <ShieldCheck size={16} /> I've verified
        </Btn>
        <Btn variant="soft" className="w-full" disabled={cool > 0} onClick={async () => { try { await sendEmailVerification(auth.currentUser!); setCool(60); toast("Verification e-mail sent."); } catch (e) { fail(e); } }}>
          {cool > 0 ? `Resend in ${cool}s` : "Resend e-mail"}
        </Btn>
        <button onClick={() => signOut(auth)} className="text-xs text-muted hover:text-accent">Sign out</button>
      </div>
    </Shell>
  );
}

export function BlockedScreen({ status, reason }: { status: string; reason?: string }) {
  return (
    <Shell>
      <div className="flex flex-col items-center text-center gap-3">
        <div className="w-14 h-14 rounded-2xl bg-red-500/15 text-red-400 flex items-center justify-center"><ShieldAlert size={28} /></div>
        <h2 className="text-lg font-bold">Account {status}</h2>
        <p className="text-sm text-muted">{reason || "Your account has been restricted by an administrator."}</p>
        <Btn variant="soft" onClick={() => signOut(auth)}>Sign out</Btn>
      </div>
    </Shell>
  );
}

export function Splash({ text, onRetry }: { text?: string; onRetry?: () => void }) {
  return (
    <div className="h-full flex flex-col items-center justify-center gap-4 text-muted">
      <div className="w-14 h-14 rounded-3xl bg-accent text-accent-fg flex items-center justify-center animate-pulse"><MessageCircle size={26} /></div>
      {text ? <p className="text-sm text-center max-w-xs px-6">{text}</p> : <Spinner />}
      {onRetry && (
        <div className="flex gap-2">
          <Btn onClick={onRetry}>Retry</Btn>
          <Btn variant="soft" onClick={() => signOut(auth)}>Sign out</Btn>
        </div>
      )}
    </div>
  );
}
