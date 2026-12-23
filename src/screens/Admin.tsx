import { useCallback, useEffect, useState } from "react";
import { collection, doc, getCountFromServer, getDoc, getDocs, limit, orderBy, query, where } from "firebase/firestore";
import { ArrowLeft, Ban, BarChart3, FileText, Flag, Lock, Settings2, Users } from "lucide-react";
import { db } from "../firebase";
import { useApp } from "../context/AppContext";
import { audit, latestUsers, reviewReport, saveConfig, searchUsers, setUserStatus } from "../lib/api";
import { go } from "../lib/router";
import { Avatar, Btn, Empty, Input, Spinner, Toggle } from "../components/ui";
import { useUser } from "../lib/useUser";
import { ms, timeShort } from "../lib/util";
import type { AppConfig, UserProfile } from "../types";
import { cn } from "../utils/cn";

interface Report { id: string; reporterId: string; targetId: string; reason: string; status: string; createdAt?: { toMillis: () => number } }
interface Log { id: string; adminId: string; action: string; target: string; detail: string; createdAt?: { toMillis: () => number } }
type Tab = "overview" | "users" | "reports" | "config" | "audit";

function Name({ uid }: { uid: string }) {
  const u = useUser(uid);
  return <>{u ? `${u.displayName} (@${u.username})` : uid.slice(0, 8) + "…"}</>;
}

export function Admin() {
  const { user, config } = useApp();
  const [ok, setOk] = useState<boolean | null>(null);
  const [tab, setTab] = useState<Tab>("overview");

  // Authorisation is decided by Firestore security rules: only a user whose uid has a document in /admins can read it.
  useEffect(() => {
    getDoc(doc(db, "admins", user!.uid)).then((s) => setOk(s.exists())).catch(() => setOk(false));
  }, [user]);

  if (ok === null) return <div className="h-full flex items-center justify-center"><Spinner /></div>;
  if (!ok)
    return (
      <div className="h-full flex items-center justify-center">
        <Empty icon={<Lock size={28} />} title="Page not found" action={<Btn variant="soft" onClick={() => go("settings")}>Go back</Btn>} />
      </div>
    );

  const tabs: [Tab, string, typeof Users][] = [["overview", "Overview", BarChart3], ["users", "Users", Users], ["reports", "Reports", Flag], ["config", "App settings", Settings2], ["audit", "Audit log", FileText]];
  return (
    <div className="h-full flex flex-col bg-bg">
      <header className="flex items-center gap-3 px-4 py-3 bg-panel border-b border-line">
        <button onClick={() => go("settings")} className="p-2 -ml-2 rounded-full hover:bg-panel2" aria-label="Back"><ArrowLeft size={20} /></button>
        <div className="flex-1"><h1 className="font-bold">{config.appName} · Owner console</h1><p className="text-xs text-muted">Admins cannot read private messages.</p></div>
      </header>
      <div className="flex gap-1 px-3 py-2 overflow-x-auto bg-panel border-b border-line">
        {tabs.map(([k, l, I]) => (
          <button key={k} onClick={() => setTab(k)} className={cn("flex items-center gap-1.5 px-3 py-2 rounded-xl text-sm font-medium whitespace-nowrap", tab === k ? "bg-accent text-accent-fg" : "text-muted hover:bg-panel2")}><I size={15} />{l}</button>
        ))}
      </div>
      <div className="flex-1 overflow-y-auto p-4"><div className="max-w-3xl mx-auto">
        {tab === "overview" && <Overview />}
        {tab === "users" && <UsersTab />}
        {tab === "reports" && <ReportsTab />}
        {tab === "config" && <ConfigTab />}
        {tab === "audit" && <AuditTab />}
      </div></div>
    </div>
  );
}

function Overview() {
  const [s, setS] = useState<Record<string, number> | null>(null);
  const [err, setErr] = useState("");
  useEffect(() => {
    const c = async (q: Parameters<typeof getCountFromServer>[0]) => (await getCountFromServer(q)).data().count;
    Promise.all([
      c(collection(db, "users")),
      c(query(collection(db, "users"), where("status", "==", "suspended"))),
      c(query(collection(db, "users"), where("status", "==", "banned"))),
      c(query(collection(db, "reports"), where("status", "==", "open"))),
      c(collection(db, "statuses")),
    ]).then(([users, suspended, banned, openReports, statuses]) => setS({ users, suspended, banned, openReports, statuses })).catch((e) => setErr(e.message));
  }, []);
  if (err) return <p className="text-red-300 text-sm">{err}</p>;
  if (!s) return <Spinner />;
  const cards: [string, number][] = [["Registered users", s.users], ["Suspended", s.suspended], ["Banned", s.banned], ["Open reports", s.openReports], ["Status posts (stored)", s.statuses]];
  return (
    <div>
      <div className="grid grid-cols-2 md:grid-cols-3 gap-3">
        {cards.map(([l, n]) => <div key={l} className="bg-panel border border-line rounded-3xl p-4 anim-fade-up"><p className="text-3xl font-extrabold">{n}</p><p className="text-xs text-muted mt-1">{l}</p></div>)}
      </div>
      <p className="text-xs text-muted mt-4">Counts use Firestore aggregate queries (1 read per 1,000 documents). Message counts are intentionally not available to administrators.</p>
    </div>
  );
}

function UserRow({ u, adminId, onChange }: { u: UserProfile; adminId: string; onChange: () => void }) {
  const { fail, toast } = useApp();
  const [reason, setReason] = useState("");
  const [open, setOpen] = useState(false);
  const act = async (st: UserProfile["status"]) => {
    try { await setUserStatus(adminId, u.id, st, st === "active" ? "" : reason || "Violation of terms"); toast(`User ${st}`); onChange(); setOpen(false); } catch (e) { fail(e); }
  };
  return (
    <div className="bg-panel border border-line rounded-2xl p-3">
      <div className="flex items-center gap-3">
        <Avatar name={u.displayName} seed={u.id} size={38} />
        <div className="flex-1 min-w-0"><p className="text-sm font-semibold truncate">{u.displayName}</p><p className="text-xs text-muted">@{u.username} · joined {ms(u.createdAt) ? new Date(ms(u.createdAt)).toLocaleDateString() : "—"}</p></div>
        <span className={cn("text-[11px] px-2 py-0.5 rounded-full font-semibold", u.status === "active" ? "bg-emerald-500/15 text-emerald-400" : u.status === "banned" ? "bg-red-500/15 text-red-400" : "bg-amber-500/15 text-amber-300")}>{u.status}</span>
        <Btn variant="ghost" className="!px-2 !py-1.5" onClick={() => setOpen(!open)} aria-label="Manage"><Ban size={16} /></Btn>
      </div>
      {open && (
        <div className="mt-3 space-y-2 anim-fade-up">
          <Input placeholder="Reason (shown to the user)" value={reason} onChange={(e) => setReason(e.target.value)} />
          <div className="flex gap-2 flex-wrap">
            {u.status !== "active" && <Btn variant="soft" onClick={() => act("active")}>Restore</Btn>}
            {u.status !== "suspended" && <Btn variant="soft" onClick={() => act("suspended")}>Suspend</Btn>}
            {u.status !== "banned" && <Btn variant="danger" onClick={() => act("banned")}>Ban</Btn>}
          </div>
        </div>
      )}
    </div>
  );
}

function UsersTab() {
  const { user, fail } = useApp();
  const [list, setList] = useState<UserProfile[] | null>(null);
  const [q, setQ] = useState("");
  const load = useCallback(() => {
    (q.trim().length >= 2 ? searchUsers(q, 25).catch(() => latestUsers()) : latestUsers()).then(setList).catch((e) => { fail(e); setList([]); });
  }, [q, fail]);
  useEffect(() => { const t = setTimeout(load, 300); return () => clearTimeout(t); }, [load]);
  return (
    <div className="space-y-3">
      <Input placeholder="Search by username prefix (active users only) — empty shows newest 50" value={q} onChange={(e) => setQ(e.target.value)} />
      {!list ? <Spinner /> : list.map((u) => <UserRow key={u.id} u={u} adminId={user!.uid} onChange={load} />)}
    </div>
  );
}

function ReportsTab() {
  const { user, fail, toast } = useApp();
  const [list, setList] = useState<Report[] | null>(null);
  const [showAll, setShowAll] = useState(false);
  const load = useCallback(() => {
    const base = collection(db, "reports");
    getDocs(showAll ? query(base, orderBy("createdAt", "desc"), limit(50)) : query(base, where("status", "==", "open"), orderBy("createdAt", "desc"), limit(50)))
      .then((s) => setList(s.docs.map((d) => ({ id: d.id, ...d.data() }) as Report)))
      .catch((e) => { fail(e); setList([]); });
  }, [showAll, fail]);
  useEffect(load, [load]);
  return (
    <div className="space-y-3">
      <div className="flex items-center justify-between"><p className="text-sm text-muted">{showAll ? "All reports" : "Open reports"}</p><Btn variant="soft" className="!py-1.5 text-xs" onClick={() => setShowAll(!showAll)}>{showAll ? "Show open only" : "Show all"}</Btn></div>
      {!list ? <Spinner /> : list.length === 0 ? <Empty icon={<Flag size={26} />} title="No reports" /> : list.map((r) => (
        <div key={r.id} className="bg-panel border border-line rounded-2xl p-4 space-y-2 anim-fade-up">
          <div className="flex justify-between text-xs text-muted"><span>{r.createdAt ? timeShort(r.createdAt.toMillis()) : ""}</span><span className="uppercase font-semibold">{r.status}</span></div>
          <p className="text-sm"><b>Reported:</b> <Name uid={r.targetId} /></p>
          <p className="text-xs text-muted">By <Name uid={r.reporterId} /></p>
          <p className="text-sm bg-panel2 rounded-xl p-3">{r.reason}</p>
          {r.status === "open" && (
            <div className="flex gap-2 flex-wrap">
              {(["dismissed", "reviewed", "actioned"] as const).map((s) => (
                <Btn key={s} variant="soft" className="!py-1.5 text-xs capitalize" onClick={async () => { try { await reviewReport(user!.uid, r.id, s, s); toast(`Report ${s}`); load(); } catch (e) { fail(e); } }}>{s === "actioned" ? "Mark actioned" : s === "reviewed" ? "Mark reviewed" : "Dismiss"}</Btn>
              ))}
            </div>
          )}
        </div>
      ))}
    </div>
  );
}

function ConfigTab() {
  const { config, user, fail, toast } = useApp();
  const [cfg, setCfg] = useState<AppConfig>(config);
  const [busy, setBusy] = useState(false);
  const f = (k: keyof AppConfig["features"], label: string, hint: string) => (
    <div key={k} className="flex items-center justify-between gap-4 py-3">
      <div><p className="text-sm font-medium">{label}</p><p className="text-xs text-muted">{hint}</p></div>
      <Toggle checked={cfg.features[k]} onChange={(v) => setCfg({ ...cfg, features: { ...cfg.features, [k]: v } })} />
    </div>
  );
  return (
    <div className="space-y-4 bg-panel border border-line rounded-3xl p-5">
      <Input label="App name" value={cfg.appName} onChange={(e) => setCfg({ ...cfg, appName: e.target.value })} maxLength={40} />
      <Input label="Global announcement (optional)" value={cfg.announcement || ""} onChange={(e) => setCfg({ ...cfg, announcement: e.target.value })} maxLength={200} />
      <div className="divide-y divide-line">
        {f("registrations", "Allow new registrations", "Client-side switch; closing registration in Firebase Auth settings is the hard lock.")}
        {f("groups", "Group chats", "Hide the Groups tab for everyone.")}
        {f("statuses", "Status / Updates", "Hide the Updates tab for everyone.")}
        {f("pushRelay", "Push relay queue", "Enable only when your external push relay is deployed (docs/NOTIFICATIONS_AND_E2EE.md).")}
      </div>
      <Btn loading={busy} className="w-full" onClick={async () => { setBusy(true); try { await saveConfig(user!.uid, cfg); toast("Settings saved"); } catch (e) { fail(e); } finally { setBusy(false); } }}>Save settings</Btn>
    </div>
  );
}

function AuditTab() {
  const [list, setList] = useState<Log[] | null>(null);
  const { user } = useApp();
  useEffect(() => {
    getDocs(query(collection(db, "admin_audit_logs"), orderBy("createdAt", "desc"), limit(60))).then((s) => setList(s.docs.map((d) => ({ id: d.id, ...d.data() }) as Log))).catch(() => setList([]));
    audit(user!.uid, "audit.view", "admin_audit_logs").catch(() => {});
  }, [user]);
  if (!list) return <Spinner />;
  if (!list.length) return <Empty icon={<FileText size={26} />} title="No audit entries yet" />;
  return (
    <div className="space-y-2">
      {list.map((l) => (
        <div key={l.id} className="bg-panel border border-line rounded-2xl px-4 py-3 text-sm">
          <div className="flex justify-between"><b>{l.action}</b><span className="text-xs text-muted">{l.createdAt ? new Date(l.createdAt.toMillis()).toLocaleString() : ""}</span></div>
          <p className="text-xs text-muted truncate">target: {l.target}{l.detail ? ` · ${l.detail}` : ""}</p>
        </div>
      ))}
    </div>
  );
}
