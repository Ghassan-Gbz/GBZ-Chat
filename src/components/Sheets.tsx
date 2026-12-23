import { useEffect, useState } from "react";
import { collection, getDocs, limit, query, where } from "firebase/firestore";
import { Ban, Flag, Search, UserPlus, Users } from "lucide-react";
import { db } from "../firebase";
import { useApp } from "../context/AppContext";
import { useConvs } from "../context/ConvContext";
import { Avatar, Btn, Input, Sheet, Spinner, Toggle } from "./ui";
import { ContactPicker } from "./Pickers";
import { blockUser, createGroup, openDirect, reportUser, requestJoin, searchUsers, unblockUser } from "../lib/api";
import { go } from "../lib/router";
import { lastSeenText, ms } from "../lib/util";
import { useUser } from "../lib/useUser";
import type { Conversation, UserProfile } from "../types";

export function NewChatSheet({ onClose }: { onClose: () => void }) {
  const { user, fail } = useApp();
  const [q, setQ] = useState("");
  const [res, setRes] = useState<UserProfile[]>([]);
  const [busy, setBusy] = useState(false);
  const [opening, setOpening] = useState<string | null>(null);

  useEffect(() => {
    if (q.replace("@", "").length < 2) return setRes([]);
    setBusy(true);
    const t = setTimeout(() => searchUsers(q, 10).then(setRes).catch(fail).finally(() => setBusy(false)), 350);
    return () => clearTimeout(t);
  }, [q, fail]);

  async function open(u: UserProfile) {
    if (!user) return;
    setOpening(u.id);
    try {
      const id = await openDirect(user.uid, u.id);
      onClose();
      go(`chats/${id}`);
    } catch (e) { fail(e); } finally { setOpening(null); }
  }

  return (
    <Sheet title="New chat" onClose={onClose}>
      <div className="relative mb-3">
        <Search size={16} className="absolute left-3 top-1/2 -translate-y-1/2 text-muted" />
        <input autoFocus value={q} onChange={(e) => setQ(e.target.value)} placeholder="Search by @username" className="w-full rounded-2xl bg-panel2 border border-line pl-9 pr-3 py-3 text-sm outline-none focus:border-accent" />
        {busy && <Spinner className="absolute right-3 top-1/2 -translate-y-1/2 text-muted" />}
      </div>
      {res.filter((r) => r.id !== user?.uid).map((r) => (
        <button key={r.id} onClick={() => open(r)} disabled={!!opening} className="w-full flex items-center gap-3 p-2.5 rounded-2xl hover:bg-panel2 text-left transition">
          <Avatar name={r.displayName} seed={r.id} />
          <span className="flex-1 min-w-0">
            <span className="block font-medium text-sm truncate">{r.displayName}</span>
            <span className="block text-xs text-muted">@{r.username}</span>
          </span>
          {opening === r.id ? <Spinner /> : <UserPlus size={18} className="text-accent" />}
        </button>
      ))}
      {q.replace("@", "").length >= 2 && !busy && res.filter((r) => r.id !== user?.uid).length === 0 && <p className="text-sm text-muted text-center py-6">No user found with that username.</p>}
      {q.length < 2 && <p className="text-sm text-muted text-center py-6">Type at least 2 characters of a username to find someone.</p>}
    </Sheet>
  );
}

export function NewGroupSheet({ onClose }: { onClose: () => void }) {
  const { user, fail, toast } = useApp();
  const [name, setName] = useState("");
  const [desc, setDesc] = useState("");
  const [isPublic, setPublic] = useState(false);
  const [members, setMembers] = useState<string[]>([]);
  const [busy, setBusy] = useState(false);

  async function create() {
    if (!user || !name.trim()) return;
    setBusy(true);
    try {
      const id = await createGroup(user.uid, name, desc, members, isPublic);
      toast("Group created");
      onClose();
      go(`groups/${id}`);
    } catch (e) { fail(e); } finally { setBusy(false); }
  }

  return (
    <Sheet title="New group" onClose={onClose}>
      <div className="space-y-4">
        <Input label="Group name" value={name} onChange={(e) => setName(e.target.value)} maxLength={60} placeholder="Weekend plans" autoFocus />
        <Input label="Description (optional)" value={desc} onChange={(e) => setDesc(e.target.value)} maxLength={300} />
        <div className="flex items-center justify-between gap-3 bg-panel2 rounded-2xl px-4 py-3">
          <div>
            <p className="text-sm font-medium">Discoverable group</p>
            <p className="text-xs text-muted">Anyone can find it and request to join. Admins approve requests.</p>
          </div>
          <Toggle checked={isPublic} onChange={setPublic} />
        </div>
        <div>
          <p className="text-xs font-medium text-muted mb-2">Add members ({members.length}) — up to 99</p>
          <ContactPicker selected={members} onChange={(m) => setMembers(m.slice(0, 99))} />
        </div>
        <Btn className="w-full" loading={busy} disabled={!name.trim()} onClick={create}><Users size={16} /> Create group</Btn>
      </div>
    </Sheet>
  );
}

export function DiscoverSheet({ onClose }: { onClose: () => void }) {
  const { user, fail, toast } = useApp();
  const { convs } = useConvs();
  const [groups, setGroups] = useState<Conversation[] | null>(null);
  const [asked, setAsked] = useState<string[]>([]);
  const [q, setQ] = useState("");

  useEffect(() => {
    getDocs(query(collection(db, "conversations"), where("type", "==", "group"), where("isPublic", "==", true), limit(30)))
      .then((s) => setGroups(s.docs.map((d) => ({ id: d.id, ...d.data() }) as Conversation).sort((a, b) => ms(b.lastMessageAt) - ms(a.lastMessageAt))))
      .catch((e) => { fail(e); setGroups([]); });
  }, [fail]);

  const list = (groups || []).filter((g) => !convs.some((c) => c.id === g.id) && (g.name || "").toLowerCase().includes(q.toLowerCase()));

  return (
    <Sheet title="Discover groups" onClose={onClose}>
      <input value={q} onChange={(e) => setQ(e.target.value)} placeholder="Filter by name" className="w-full rounded-2xl bg-panel2 border border-line px-4 py-3 text-sm outline-none focus:border-accent mb-3" />
      {!groups && <div className="flex justify-center py-8"><Spinner /></div>}
      {groups && list.length === 0 && <p className="text-sm text-muted text-center py-6">No discoverable groups right now.</p>}
      {list.map((g) => (
        <div key={g.id} className="flex items-center gap-3 p-2.5 rounded-2xl hover:bg-panel2">
          <Avatar name={g.name} seed={g.id} />
          <div className="flex-1 min-w-0">
            <p className="text-sm font-medium truncate">{g.name}</p>
            <p className="text-xs text-muted truncate">{g.members.length} members{g.description ? ` · ${g.description}` : ""}</p>
          </div>
          <Btn variant="soft" disabled={asked.includes(g.id)} onClick={async () => { try { await requestJoin(g.id, user!.uid); setAsked((a) => [...a, g.id]); toast("Join request sent"); } catch (e) { fail(e); } }}>
            {asked.includes(g.id) ? "Requested" : "Request"}
          </Btn>
        </div>
      ))}
    </Sheet>
  );
}

export function UserCard({ uid, conversationId, onClose }: { uid: string; conversationId?: string; onClose: () => void }) {
  const { user, fail, toast } = useApp();
  const u = useUser(uid);
  const [blocked, setBlocked] = useState<boolean | null>(null);
  const [reporting, setReporting] = useState(false);
  const [reason, setReason] = useState("");
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    if (!user) return;
    getDocs(query(collection(db, "blocked_users"), where("blocker", "==", user.uid), where("blocked", "==", uid), limit(1)))
      .then((s) => setBlocked(!s.empty)).catch(() => setBlocked(false));
  }, [user, uid]);

  if (!u) return <Sheet title="Profile" onClose={onClose}><div className="flex justify-center py-8"><Spinner /></div></Sheet>;
  const seen = lastSeenText(u);

  return (
    <Sheet title="Profile" onClose={onClose}>
      <div className="flex flex-col items-center text-center gap-1 mb-4">
        <Avatar name={u.displayName} seed={u.id} size={84} />
        <h3 className="text-lg font-bold mt-2">{u.displayName}</h3>
        <p className="text-sm text-accent">@{u.username}</p>
        {seen && <p className="text-xs text-muted">{seen}</p>}
        {u.bio && <p className="text-sm mt-2 text-ink/90">{u.bio}</p>}
        {ms(u.createdAt) > 0 && <p className="text-xs text-muted mt-1">Joined {new Date(ms(u.createdAt)).toLocaleDateString([], { month: "long", year: "numeric" })}</p>}
      </div>
      {uid !== user?.uid && !reporting && (
        <div className="grid grid-cols-2 gap-2">
          <Btn variant="soft" loading={busy} onClick={async () => {
            setBusy(true);
            try {
              if (blocked) { await unblockUser(user!.uid, uid); setBlocked(false); toast("Unblocked"); }
              else { await blockUser(user!.uid, uid); setBlocked(true); toast("Blocked — they can no longer message you"); }
            } catch (e) { fail(e); } finally { setBusy(false); }
          }}><Ban size={16} /> {blocked ? "Unblock" : "Block"}</Btn>
          <Btn variant="soft" onClick={() => setReporting(true)}><Flag size={16} /> Report</Btn>
        </div>
      )}
      {reporting && (
        <div className="space-y-3 anim-fade-up">
          <textarea value={reason} onChange={(e) => setReason(e.target.value)} maxLength={500} rows={3} placeholder="What happened? (spam, harassment, impersonation …)" className="w-full rounded-2xl bg-panel2 border border-line px-4 py-3 text-sm outline-none focus:border-accent resize-none" />
          <div className="flex gap-2">
            <Btn variant="ghost" onClick={() => setReporting(false)}>Cancel</Btn>
            <Btn className="flex-1" disabled={reason.trim().length < 3} onClick={async () => { try { await reportUser(user!.uid, uid, reason, conversationId); toast("Report sent to the administrators"); onClose(); } catch (e) { fail(e); } }}>Send report</Btn>
          </div>
        </div>
      )}
    </Sheet>
  );
}
