import { useEffect, useRef, useState, type ReactNode } from "react";
import { signOut } from "firebase/auth";
import { collection, onSnapshot, query, where } from "firebase/firestore";
import { AtSign, Bell, BellRing, Eye, Info, LogOut, Moon, Palette, ShieldCheck, Sun, Trash2, UserRound, UserX } from "lucide-react";
import { auth, db } from "../firebase";
import { useApp } from "../context/AppContext";
import { Avatar, Btn, Input, Row, Sheet, Toggle } from "../components/ui";
import { changeUsername, deleteAccount, getPrivateBio, isUsernameFree, saveProfile, savePrivacy, unblockUser } from "../lib/api";
import { go } from "../lib/router";
import { useUser } from "../lib/useUser";
import { ACCENTS, formatDuration, remainingCooldown, usernameError } from "../lib/util";
import type { Privacy } from "../types";
import { cn } from "../utils/cn";

type SheetKey = null | "profile" | "username" | "appearance" | "privacy" | "notifications" | "account" | "about";

function Section({ title, children }: { title: string; children: ReactNode }) {
  return (
    <div className="mb-5">
      <p className="text-xs font-semibold text-muted uppercase tracking-wider px-2 pb-2">{title}</p>
      <div className="bg-panel border border-line rounded-3xl overflow-hidden divide-y divide-line">{children}</div>
    </div>
  );
}

function Blocked({ uid }: { uid: string }) {
  const { user, fail } = useApp();
  const u = useUser(uid);
  return (
    <div className="flex items-center gap-3 py-2">
      <Avatar name={u?.displayName} seed={uid} size={34} />
      <span className="flex-1 text-sm truncate">{u?.displayName || "…"} <span className="text-muted">@{u?.username}</span></span>
      <Btn variant="soft" className="!py-1.5 !px-3 text-xs" onClick={() => unblockUser(user!.uid, uid).catch(fail)}>Unblock</Btn>
    </div>
  );
}

export function SettingsScreen() {
  const { user, profile, theme, setTheme, accent, setAccent, config } = useApp();
  const [sheet, setSheet] = useState<SheetKey>(null);
  const taps = useRef(0);
  const tapTimer = useRef<number | undefined>(undefined);
  if (!profile || !user) return null;
  const cool = remainingCooldown(profile.usernameChangedAt);

  return (
    <div className="h-full overflow-y-auto bg-panel md:bg-bg">
      <div className="max-w-xl mx-auto p-4 pb-28">
        <h1 className="text-2xl font-extrabold tracking-tight mb-4">Settings</h1>
        <button onClick={() => setSheet("profile")} className="w-full flex items-center gap-4 p-4 mb-5 bg-panel border border-line rounded-3xl text-left hover:border-accent/50 transition">
          <Avatar name={profile.displayName} seed={profile.id} size={64} />
          <div className="min-w-0">
            <p className="font-bold text-lg truncate">{profile.displayName}</p>
            <p className="text-sm text-accent">@{profile.username}</p>
            <p className="text-xs text-muted truncate">{profile.bio || "Add a bio"}</p>
          </div>
        </button>

        <Section title="Account">
          <Row icon={<UserRound size={18} />} title="Edit profile" sub="Display name and bio" onClick={() => setSheet("profile")} />
          <Row icon={<AtSign size={18} />} title="Username" sub={cool > 0 ? `Can be changed again in ${formatDuration(cool)}` : "You can change it now (30-day cooldown after)"} onClick={() => setSheet("username")} />
          <Row icon={<ShieldCheck size={18} />} title="Account & security" sub={user.emailVerified ? "E-mail verified" : "E-mail not verified"} onClick={() => setSheet("account")} />
        </Section>
        <Section title="Preferences">
          <Row icon={<Palette size={18} />} title="Appearance" sub={`${theme === "dark" ? "Dark" : "Light"} · ${accent}`} onClick={() => setSheet("appearance")} />
          <Row icon={<Eye size={18} />} title="Privacy" sub="Last seen, online, read receipts, blocked users" onClick={() => setSheet("privacy")} />
          <Row icon={<Bell size={18} />} title="Notifications" onClick={() => setSheet("notifications")} />
        </Section>
        <Section title="About">
          <Row icon={<Info size={18} />} title={`About ${config.appName}`} sub="Security status & limitations" onClick={() => setSheet("about")} />
          <Row
            title="Version 1.0.0 · Developed by Ghassan Bin Zia"
            onClick={() => {
              taps.current++;
              window.clearTimeout(tapTimer.current);
              tapTimer.current = window.setTimeout(() => (taps.current = 0), 2000);
              if (taps.current >= 7) { taps.current = 0; go("admin"); }
            }}
          />
        </Section>
        <Btn variant="soft" className="w-full" onClick={() => signOut(auth)}><LogOut size={16} /> Sign out</Btn>
      </div>

      {sheet === "profile" && <ProfileSheet onClose={() => setSheet(null)} />}
      {sheet === "username" && <UsernameSheet onClose={() => setSheet(null)} />}
      {sheet === "appearance" && (
        <Sheet title="Appearance" onClose={() => setSheet(null)}>
          <p className="text-xs text-muted mb-2">Theme</p>
          <div className="grid grid-cols-2 gap-2 mb-5">
            {(["dark", "light"] as const).map((t) => (
              <button key={t} onClick={() => setTheme(t)} className={cn("flex items-center justify-center gap-2 py-3 rounded-2xl border text-sm font-medium transition", theme === t ? "border-accent bg-accent/10" : "border-line")}>
                {t === "dark" ? <Moon size={16} /> : <Sun size={16} />} {t === "dark" ? "Dark" : "Light"}
              </button>
            ))}
          </div>
          <p className="text-xs text-muted mb-2">Accent colour</p>
          <div className="flex gap-3 flex-wrap">
            {Object.entries(ACCENTS).map(([n, c]) => (
              <button key={n} onClick={() => setAccent(n)} className={cn("flex flex-col items-center gap-1 text-[11px]", accent === n ? "text-ink" : "text-muted")}>
                <span className={cn("w-11 h-11 rounded-full transition", accent === n && "ring-2 ring-offset-2 ring-offset-panel ring-ink")} style={{ background: c }} />{n}
              </button>
            ))}
          </div>
        </Sheet>
      )}
      {sheet === "privacy" && <PrivacySheet onClose={() => setSheet(null)} />}
      {sheet === "notifications" && <NotificationSheet onClose={() => setSheet(null)} />}
      {sheet === "account" && <AccountSheet onClose={() => setSheet(null)} />}
      {sheet === "about" && (
        <Sheet title={`About ${config.appName}`} onClose={() => setSheet(null)} wide>
          <p className="text-sm mb-2">Developed by <b>Ghassan Bin Zia</b>. Real-time messaging on Firebase (Spark plan).</p>
          <a href="./gbz-chat-source.zip" download className="inline-block text-xs text-accent underline mb-4">Download complete source project (.zip)</a>
          <ul className="text-sm space-y-2.5">
            {[
              [true, "Real accounts (Firebase Authentication) with verified e-mail"],
              [true, "Messages stored in Firestore, protected by security rules and TLS in transit"],
              [false, "End-to-end encryption — NOT implemented yet. The Firebase project owner can technically read stored messages."],
              [false, "Background push notifications — need a free external relay (see docs). Notifications work only while the app is open."],
              [false, "Photo / video / voice messages and statuses — need Firebase Storage (paid Blaze plan)."],
            ].map(([ok, t], i) => (
              <li key={i} className="flex gap-2"><span className={ok ? "text-emerald-400" : "text-amber-400"}>{ok ? "✓" : "✕"}</span><span className={ok ? "" : "text-muted"}>{t as string}</span></li>
            ))}
          </ul>
        </Sheet>
      )}
    </div>
  );
}

function ProfileSheet({ onClose }: { onClose: () => void }) {
  const { profile, fail, toast } = useApp();
  const [name, setName] = useState(profile!.displayName);
  const [bio, setBio] = useState(profile!.bio);
  const [busy, setBusy] = useState(false);
  useEffect(() => { if (!profile!.privacy.showBio) getPrivateBio(profile!.id).then(setBio).catch(() => {}); }, [profile]);
  return (
    <Sheet title="Edit profile" onClose={onClose}>
      <div className="flex justify-center mb-4"><Avatar name={name} seed={profile!.id} size={80} /></div>
      <div className="space-y-4">
        <Input label="Display name" value={name} onChange={(e) => setName(e.target.value)} maxLength={50} />
        <label className="block">
          <span className="block text-xs font-medium text-muted mb-1.5">Bio</span>
          <textarea value={bio} onChange={(e) => setBio(e.target.value)} maxLength={200} rows={3} className="w-full rounded-2xl bg-panel2 border border-line px-4 py-3 text-sm outline-none focus:border-accent resize-none" />
          <span className="text-xs text-muted">{profile!.privacy.showBio ? "Visible to other users." : "Hidden from others (see Privacy)."} {bio.length}/200</span>
        </label>
        <Btn className="w-full" loading={busy} disabled={!name.trim()} onClick={async () => { setBusy(true); try { await saveProfile(profile!, name, bio); toast("Profile saved"); onClose(); } catch (e) { fail(e); } finally { setBusy(false); } }}>Save</Btn>
      </div>
    </Sheet>
  );
}

function UsernameSheet({ onClose }: { onClose: () => void }) {
  const { profile, fail, toast } = useApp();
  const [u, setU] = useState(profile!.username);
  const [free, setFree] = useState<boolean | null>(null);
  const [busy, setBusy] = useState(false);
  const cool = remainingCooldown(profile!.usernameChangedAt);
  const err = u !== profile!.username ? usernameError(u) : null;
  const same = u.toLowerCase() === profile!.usernameLower;
  useEffect(() => {
    setFree(null);
    if (same || usernameError(u)) return;
    const t = setTimeout(() => isUsernameFree(u).then(setFree).catch(() => setFree(null)), 400);
    return () => clearTimeout(t);
  }, [u, same]);
  return (
    <Sheet title="Change username" onClose={onClose}>
      {cool > 0 ? (
        <div className="bg-amber-500/10 border border-amber-500/30 text-amber-300 rounded-2xl p-4 text-sm">
          Usernames can be changed once every 30 days. You can change yours again in <b>{formatDuration(cool)}</b>.
        </div>
      ) : (
        <div className="space-y-4">
          <Input label="New username" value={u} onChange={(e) => setU(e.target.value.trim())} maxLength={30} error={err || (free === false ? "That username is taken" : null)} hint={free === true ? "✓ Available" : "After changing, you must wait 30 days to change it again."} />
          <Btn className="w-full" loading={busy} disabled={same ? u === profile!.username : !!err || free !== true} onClick={async () => {
            setBusy(true);
            try { await changeUsername(profile!, u); toast("Username updated"); onClose(); } catch (e) { fail(e); } finally { setBusy(false); }
          }}>Change username</Btn>
        </div>
      )}
    </Sheet>
  );
}

function PrivacySheet({ onClose }: { onClose: () => void }) {
  const { profile, user, fail } = useApp();
  const [blocked, setBlocked] = useState<string[]>([]);
  useEffect(() => onSnapshot(query(collection(db, "blocked_users"), where("blocker", "==", user!.uid)), (s) => setBlocked(s.docs.map((d) => d.data().blocked as string)), () => {}), [user]);
  const p = profile!.privacy;
  const set = (k: keyof Privacy) => (v: boolean) => savePrivacy(profile!, { ...p, [k]: v }).catch(fail);
  const rows: [keyof Privacy, string, string][] = [
    ["showOnline", "Show when I'm online", "If off, nobody can see your online status."],
    ["showLastSeen", "Show my last seen", "If off, your last-seen time is not stored at all."],
    ["readReceipts", "Read receipts", "If off, senders won't see blue ticks for your reads."],
    ["showBio", "Show my bio to others", "If off, your bio is kept in private storage."],
  ];
  return (
    <Sheet title="Privacy" onClose={onClose}>
      <div className="space-y-4">
        {rows.map(([k, t, s]) => (
          <div key={k} className="flex items-center justify-between gap-4">
            <div><p className="text-sm font-medium">{t}</p><p className="text-xs text-muted">{s}</p></div>
            <Toggle checked={p[k]} onChange={set(k)} />
          </div>
        ))}
        <div className="pt-3 border-t border-line">
          <p className="text-sm font-medium flex items-center gap-2 mb-1"><UserX size={15} /> Blocked users ({blocked.length})</p>
          {blocked.length === 0 && <p className="text-xs text-muted">You haven't blocked anyone.</p>}
          {blocked.map((b) => <Blocked key={b} uid={b} />)}
        </div>
      </div>
    </Sheet>
  );
}

function NotificationSheet({ onClose }: { onClose: () => void }) {
  const { profile, fail, toast } = useApp();
  const [perm, setPerm] = useState<NotificationPermission | "unsupported">("Notification" in window ? Notification.permission : "unsupported");
  return (
    <Sheet title="Notifications" onClose={onClose}>
      <div className="space-y-4">
        <div className="flex items-start gap-3 bg-panel2 rounded-2xl p-4">
          <BellRing size={20} className="text-accent shrink-0 mt-0.5" />
          <div className="text-sm">
            <p className="font-medium mb-1">Browser notifications: {perm}</p>
            <p className="text-xs text-muted mb-3">Shown when a new message arrives while this tab is open but in the background. True background push (app closed) needs an external relay — see docs/NOTIFICATIONS_AND_E2EE.md.</p>
            {perm === "default" && <Btn onClick={async () => setPerm(await Notification.requestPermission())}>Enable notifications</Btn>}
            {perm === "denied" && <p className="text-xs text-amber-300">Blocked in your browser settings.</p>}
            {perm === "granted" && <p className="text-xs text-emerald-400">Enabled ✓</p>}
          </div>
        </div>
        <div className="flex items-center justify-between gap-4">
          <div><p className="text-sm font-medium">Show message preview</p><p className="text-xs text-muted">If off, notifications only say “New message”.</p></div>
          <Toggle checked={profile!.privacy.notifyPreview} onChange={(v) => savePrivacy(profile!, { ...profile!.privacy, notifyPreview: v }).then(() => toast("Saved")).catch(fail)} />
        </div>
        <p className="text-xs text-muted">Mute individual chats from the “⋯” menu in the chat list.</p>
      </div>
    </Sheet>
  );
}

function AccountSheet({ onClose }: { onClose: () => void }) {
  const { user, profile, fail } = useApp();
  const [del, setDel] = useState(false);
  const [pw, setPw] = useState("");
  const [busy, setBusy] = useState(false);
  return (
    <Sheet title="Account & security" onClose={onClose}>
      <div className="space-y-3 text-sm">
        <div className="bg-panel2 rounded-2xl p-4">
          <p className="text-xs text-muted">Sign-in e-mail (private — never shown to others)</p>
          <p className="font-medium">{user!.email}</p>
          <p className={cn("text-xs mt-1", user!.emailVerified ? "text-emerald-400" : "text-amber-300")}>{user!.emailVerified ? "✓ Verified" : "Not verified"}</p>
        </div>
        {!del ? (
          <Btn variant="danger" className="w-full" onClick={() => setDel(true)}><Trash2 size={16} /> Delete my account</Btn>
        ) : (
          <div className="space-y-3 anim-fade-up border border-red-500/30 bg-red-500/5 rounded-2xl p-4">
            <p className="text-red-300 text-xs">This permanently deletes your profile and frees your username. Messages you already sent remain visible to other participants. Re-enter your password to confirm.</p>
            <Input type="password" placeholder="Password" value={pw} onChange={(e) => setPw(e.target.value)} autoComplete="current-password" />
            <div className="flex gap-2">
              <Btn variant="ghost" onClick={() => setDel(false)}>Cancel</Btn>
              <Btn variant="danger" className="flex-1" loading={busy} disabled={!pw} onClick={async () => { setBusy(true); try { await deleteAccount(user!, pw, profile); } catch (e) { fail(e); setBusy(false); } }}>Delete forever</Btn>
            </div>
          </div>
        )}
      </div>
    </Sheet>
  );
}
