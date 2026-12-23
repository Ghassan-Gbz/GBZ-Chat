import { useEffect, useState } from "react";
import { collection, onSnapshot } from "firebase/firestore";
import { ArrowLeft, Check, Crown, LogOut, Megaphone, Shield, UserMinus, UserPlus, X } from "lucide-react";
import { db } from "../firebase";
import { useApp } from "../context/AppContext";
import { useConvs } from "../context/ConvContext";
import { useUser } from "../lib/useUser";
import { addMembers, approveJoin, leaveGroup, rejectJoin, removeMember, setAdmin, updateGroup } from "../lib/api";
import { go } from "../lib/router";
import { Avatar, Btn, Input, Sheet, Toggle } from "../components/ui";
import { ContactPicker } from "../components/Pickers";
import { UserCard } from "../components/Sheets";
import { ms } from "../lib/util";

function Member({ uid, cid, isAdminViewer, isAdmin, isCreator, me }: { uid: string; cid: string; isAdminViewer: boolean; isAdmin: boolean; isCreator: boolean; me: string }) {
  const u = useUser(uid);
  const { fail } = useApp();
  const [card, setCard] = useState(false);
  return (
    <div className="flex items-center gap-3 px-4 py-2.5">
      <button onClick={() => setCard(true)} className="flex items-center gap-3 flex-1 min-w-0 text-left">
        <Avatar name={u?.displayName} seed={uid} size={38} />
        <span className="min-w-0">
          <span className="block text-sm font-medium truncate">{u?.displayName || "…"} {uid === me && <span className="text-muted">(you)</span>}</span>
          <span className="block text-xs text-muted truncate">@{u?.username}</span>
        </span>
      </button>
      {isCreator ? <Crown size={16} className="text-amber-400" /> : isAdmin && <Shield size={16} className="text-accent" />}
      {isAdminViewer && uid !== me && !isCreator && (
        <div className="flex gap-1">
          <button title={isAdmin ? "Remove admin" : "Make admin"} onClick={() => setAdmin(cid, uid, !isAdmin).catch(fail)} className="p-2 rounded-full hover:bg-panel2 text-muted"><Shield size={16} /></button>
          <button title="Remove from group" onClick={() => removeMember(cid, uid).catch(fail)} className="p-2 rounded-full hover:bg-panel2 text-red-400"><UserMinus size={16} /></button>
        </div>
      )}
      {card && <UserCard uid={uid} onClose={() => setCard(false)} />}
    </div>
  );
}

function Request({ cid, uid }: { cid: string; uid: string }) {
  const u = useUser(uid);
  const { fail, toast } = useApp();
  return (
    <div className="flex items-center gap-3 px-4 py-2.5">
      <Avatar name={u?.displayName} seed={uid} size={36} />
      <span className="flex-1 text-sm truncate">{u?.displayName || "…"} <span className="text-muted">@{u?.username}</span></span>
      <button onClick={() => approveJoin(cid, uid).then(() => toast("Member added")).catch(fail)} className="p-2 rounded-full bg-accent/15 text-accent" aria-label="Approve"><Check size={16} /></button>
      <button onClick={() => rejectJoin(cid, uid).catch(fail)} className="p-2 rounded-full bg-red-500/15 text-red-400" aria-label="Reject"><X size={16} /></button>
    </div>
  );
}

export function GroupInfo({ id }: { id: string }) {
  const { user, fail, toast } = useApp();
  const { byId } = useConvs();
  const c = byId(id);
  const me = user!.uid;
  const [reqs, setReqs] = useState<string[]>([]);
  const [add, setAdd] = useState(false);
  const [picked, setPicked] = useState<string[]>([]);
  const [name, setName] = useState("");
  const [desc, setDesc] = useState("");
  const [ann, setAnn] = useState("");
  const isAdmin = !!c?.admins?.includes(me);

  useEffect(() => { if (c) { setName(c.name || ""); setDesc(c.description || ""); setAnn(c.announcement || ""); } }, [c?.name, c?.description, c?.announcement]); // eslint-disable-line react-hooks/exhaustive-deps

  useEffect(() => {
    if (!isAdmin) return;
    return onSnapshot(collection(db, "conversations", id, "joinRequests"), (s) => setReqs(s.docs.map((d) => d.id)), () => {});
  }, [id, isAdmin]);

  if (!c || c.type !== "group") return null;
  const save = (data: Record<string, unknown>, msg = "Saved") => updateGroup(id, data).then(() => toast(msg)).catch(fail);

  return (
    <div className="flex-1 min-w-0 h-full overflow-y-auto bg-bg anim-fade-up">
      <header className="flex items-center gap-2 px-2 py-2.5 bg-panel border-b border-line sticky top-0 z-10">
        <button onClick={() => go(`groups/${id}`)} className="p-2 rounded-full hover:bg-panel2" aria-label="Back"><ArrowLeft size={20} /></button>
        <h2 className="font-semibold">Group info</h2>
      </header>
      <div className="max-w-xl mx-auto p-4 space-y-4 pb-24">
        <div className="flex flex-col items-center text-center gap-1 py-4">
          <Avatar name={c.name} seed={id} size={88} />
          <h1 className="text-xl font-bold mt-2">{c.name}</h1>
          <p className="text-sm text-muted">{c.members.length} members{c.isPublic ? " · discoverable" : " · private"}</p>
          {c.description && <p className="text-sm mt-1 max-w-sm">{c.description}</p>}
          {ms(c.createdAt) > 0 && <p className="text-xs text-muted">Created {new Date(ms(c.createdAt)).toLocaleDateString()}</p>}
        </div>

        {c.announcement && !isAdmin && (
          <div className="bg-accent/10 border border-accent/20 rounded-2xl p-4 text-sm flex gap-2"><Megaphone size={16} className="text-accent shrink-0 mt-0.5" />{c.announcement}</div>
        )}

        {isAdmin && (
          <section className="bg-panel border border-line rounded-3xl p-4 space-y-3">
            <h3 className="text-sm font-bold">Admin settings</h3>
            <Input label="Group name" value={name} onChange={(e) => setName(e.target.value)} maxLength={60} />
            <Input label="Description" value={desc} onChange={(e) => setDesc(e.target.value)} maxLength={300} />
            <Btn variant="soft" disabled={!name.trim() || (name === c.name && desc === (c.description || ""))} onClick={() => save({ name: name.trim(), description: desc.trim() })}>Save details</Btn>
            <div>
              <label className="block text-xs font-medium text-muted mb-1.5">Announcement (pinned at top of chat)</label>
              <textarea value={ann} onChange={(e) => setAnn(e.target.value)} maxLength={400} rows={2} className="w-full rounded-2xl bg-panel2 border border-line px-4 py-3 text-sm outline-none focus:border-accent resize-none" />
              <Btn variant="soft" className="mt-2" disabled={ann === (c.announcement || "")} onClick={() => save({ announcement: ann.trim() }, "Announcement updated")}>Post announcement</Btn>
            </div>
            <div className="flex items-center justify-between gap-3">
              <div><p className="text-sm font-medium">Only admins can send</p><p className="text-xs text-muted">Turn the group into an announcement channel.</p></div>
              <Toggle checked={!!c.permissions?.onlyAdminsSend} onChange={(v) => save({ permissions: { onlyAdminsSend: v } })} />
            </div>
            <div className="flex items-center justify-between gap-3">
              <div><p className="text-sm font-medium">Discoverable</p><p className="text-xs text-muted">Show in Discover; people request to join.</p></div>
              <Toggle checked={!!c.isPublic} onChange={(v) => save({ isPublic: v })} />
            </div>
          </section>
        )}

        {isAdmin && reqs.length > 0 && (
          <section className="bg-panel border border-line rounded-3xl py-2">
            <h3 className="text-sm font-bold px-4 py-2">Join requests ({reqs.length})</h3>
            {reqs.map((u) => <Request key={u} cid={id} uid={u} />)}
          </section>
        )}

        <section className="bg-panel border border-line rounded-3xl py-2">
          <div className="flex items-center justify-between px-4 py-2">
            <h3 className="text-sm font-bold">Members ({c.members.length}/100)</h3>
            {isAdmin && c.members.length < 100 && <Btn variant="soft" className="!py-1.5 !px-3 text-xs" onClick={() => setAdd(true)}><UserPlus size={14} /> Add</Btn>}
          </div>
          {c.members.map((u) => <Member key={u} uid={u} cid={id} me={me} isAdminViewer={isAdmin} isAdmin={!!c.admins?.includes(u)} isCreator={c.createdBy === u} />)}
        </section>

        <Btn variant="danger" className="w-full" onClick={async () => {
          if (c.admins?.length === 1 && isAdmin && c.members.length > 1) return toast("Promote another admin before leaving.", "err");
          try {
            if (isAdmin) await updateGroup(id, { members: c.members.filter((m) => m !== me), admins: (c.admins || []).filter((a) => a !== me) });
            else await leaveGroup(id, me);
            go("groups");
          } catch (e) { fail(e); }
        }}><LogOut size={16} /> Leave group</Btn>
      </div>

      {add && (
        <Sheet title="Add members" onClose={() => setAdd(false)}>
          <ContactPicker selected={picked} onChange={setPicked} exclude={c.members} />
          <Btn className="w-full mt-4" disabled={!picked.length} onClick={async () => { try { await addMembers(id, picked.slice(0, 100 - c.members.length)); setPicked([]); setAdd(false); toast("Members added"); } catch (e) { fail(e); } }}>Add {picked.length || ""} member{picked.length === 1 ? "" : "s"}</Btn>
        </Sheet>
      )}
    </div>
  );
}
