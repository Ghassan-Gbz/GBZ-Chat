import { createContext, useCallback, useContext, useEffect, useMemo, useRef, useState, type ReactNode } from "react";
import { onAuthStateChanged, reload, type User } from "firebase/auth";
import { doc, onSnapshot } from "firebase/firestore";
import { auth, db } from "../firebase";
import { DEFAULT_CONFIG, DEFAULT_PRIVACY, type AppConfig, type UserProfile } from "../types";
import { ACCENTS, friendlyError } from "../lib/util";

type ProfileState = "loading" | "ready" | "missing" | "error";
interface Toast { id: number; msg: string; kind: "ok" | "err" }

interface Ctx {
  user: User | null;
  authReady: boolean;
  profile: UserProfile | null;
  profileState: ProfileState;
  profileError: string;
  config: AppConfig;
  theme: "dark" | "light";
  setTheme: (t: "dark" | "light") => void;
  accent: string;
  setAccent: (a: string) => void;
  toast: (msg: string, kind?: "ok" | "err") => void;
  fail: (e: unknown) => void;
  refreshUser: () => Promise<void>;
  retry: () => void;
  online: boolean;
}

const C = createContext<Ctx>(null as unknown as Ctx);
export const useApp = () => useContext(C);

export function AppProvider({ children }: { children: ReactNode }) {
  const [user, setUser] = useState<User | null>(null);
  const [authReady, setAuthReady] = useState(false);
  const [profile, setProfile] = useState<UserProfile | null>(null);
  const [profileState, setPS] = useState<ProfileState>("loading");
  const [profileError, setPE] = useState("");
  const [config, setConfig] = useState<AppConfig>(DEFAULT_CONFIG);
  const [toasts, setToasts] = useState<Toast[]>([]);
  const [nonce, setNonce] = useState(0);
  const [online, setOnline] = useState(navigator.onLine);
  const [theme, setThemeS] = useState<"dark" | "light">(() => (localStorage.getItem("gbz.theme") as "light") || "dark");
  const [accent, setAccentS] = useState<string>(() => localStorage.getItem("gbz.accent") || "Violet");
  const tid = useRef(0);

  // theme + accent
  useEffect(() => {
    document.documentElement.classList.toggle("light", theme === "light");
    document.documentElement.style.setProperty("--accent", ACCENTS[accent] || ACCENTS.Violet);
  }, [theme, accent]);
  const setTheme = (t: "dark" | "light") => { localStorage.setItem("gbz.theme", t); setThemeS(t); };
  const setAccent = (a: string) => { localStorage.setItem("gbz.accent", a); setAccentS(a); };

  // connectivity
  useEffect(() => {
    const on = () => setOnline(true), off = () => setOnline(false);
    window.addEventListener("online", on);
    window.addEventListener("offline", off);
    return () => { window.removeEventListener("online", on); window.removeEventListener("offline", off); };
  }, []);

  // auth state (persistent via Firebase local persistence)
  useEffect(() => onAuthStateChanged(auth, (u) => { setUser(u); setAuthReady(true); if (!u) { setProfile(null); setPS("loading"); } }), []);

  // public config (app name, feature flags)
  useEffect(
    () =>
      onSnapshot(
        doc(db, "app_config", "public"),
        (s) => {
          const d = s.data() as Partial<AppConfig> | undefined;
          setConfig({ ...DEFAULT_CONFIG, ...d, features: { ...DEFAULT_CONFIG.features, ...(d?.features || {}) } });
        },
        () => {}
      ),
    []
  );
  useEffect(() => { document.title = config.appName; }, [config.appName]);

  // own profile (with timeout so we never spin forever)
  const uid = user?.uid;
  useEffect(() => {
    if (!uid) return;
    setPS("loading");
    let got = false;
    const timer = setTimeout(() => {
      if (!got) { setPE("Timed out while loading your profile. Check your connection."); setPS("error"); }
    }, 12000);
    const unsub = onSnapshot(
      doc(db, "users", uid),
      (s) => {
        got = true;
        clearTimeout(timer);
        if (!s.exists()) { setProfile(null); setPS("missing"); return; }
        const d = s.data();
        setProfile({ id: s.id, ...d, privacy: { ...DEFAULT_PRIVACY, ...(d.privacy || {}) } } as UserProfile);
        setPS("ready");
      },
      (e) => { got = true; clearTimeout(timer); setPE(friendlyError(e)); setPS("error"); }
    );
    return () => { clearTimeout(timer); unsub(); };
  }, [uid, nonce]);

  const toast = useCallback((msg: string, kind: "ok" | "err" = "ok") => {
    const id = ++tid.current;
    setToasts((t) => [...t, { id, msg, kind }]);
    setTimeout(() => setToasts((t) => t.filter((x) => x.id !== id)), 4200);
  }, []);
  const fail = useCallback((e: unknown) => toast(friendlyError(e), "err"), [toast]);

  const refreshUser = useCallback(async () => {
    const u = auth.currentUser;
    if (!u) return;
    await reload(u);
    await u.getIdToken(true); // refresh email_verified claim used by the security rules
    setUser(Object.assign(Object.create(Object.getPrototypeOf(u)), u));
  }, []);

  const value = useMemo<Ctx>(
    () => ({ user, authReady, profile, profileState, profileError, config, theme, setTheme, accent, setAccent, toast, fail, refreshUser, retry: () => setNonce((n) => n + 1), online }),
    [user, authReady, profile, profileState, profileError, config, theme, accent, toast, fail, refreshUser, online]
  );

  return (
    <C.Provider value={value}>
      {children}
      <div className="fixed bottom-20 md:bottom-6 left-1/2 -translate-x-1/2 z-[100] flex flex-col gap-2 items-center pointer-events-none w-[92vw] max-w-sm">
        {toasts.map((t) => (
          <div key={t.id} className={`anim-pop pointer-events-auto w-full rounded-2xl px-4 py-3 text-sm shadow-2xl border ${t.kind === "err" ? "bg-red-500/15 border-red-500/40 text-red-300 backdrop-blur" : "bg-panel2 border-line text-ink"}`}>
            {t.msg}
          </div>
        ))}
      </div>
    </C.Provider>
  );
}
