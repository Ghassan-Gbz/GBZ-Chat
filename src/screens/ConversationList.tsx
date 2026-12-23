import { useMemo, useState } from "react";
import { Archive, BellOff, Check, CheckCheck, Compass, MessageCircle, MoreVertical, Pin, Plus, Search, Users } from "lucide-react";
import { useApp } from "../context/AppContext";
import { useConvs } from "../context/ConvContext";
import { useUser } from "../lib/useUser";
import { setFlag } from "../lib/api";
import { go } from "../lib/router";
import { convTitle, isOnline, ms, timeShort } from "../lib/util";
import { Avatar, Btn, Empty, ErrorBox, ListSkeleton } from "../components/ui";
import { DiscoverSheet, NewChatSheet, NewGroupSheet } from "../components/Sheets";
import type { Conversation } from "../types";
import { cn } from "../utils/cn";

function Item({ c, kind, active, q }: { c: Conversation; kind: "direct" | "group"; active: boolean; q: string }) {
  const { user, fail } = useApp();
  const me = user!.uid;
  const otherId = c.type === "direct" ? c.members.find((m) => m !== me) : undefined;
  const other = useUser(otherId);
  const [menu, setMenu] = useState(false);
  const title = convTitle(c, me, other);
  const unread = c.unread?.[me] || 0;
  const pinned = c.pinnedBy?.includes(me);
  const muted = c.mutedBy?.includes(me);
  const archived = c.archivedBy?.includes(me);
  const last = c.lastMessage;
  const needle = q.trim().toLowerCase();
  if (needle && !(title.toLowerCase().includes(needle) || (other?.username || "").includes(needle.replace("@", "")) || (last?.text || "").toLowerCase().includes(needle))) return null;

  const flag = async (f: "pinnedBy" | "mutedBy" | "archivedBy", on: boolean) => {
    setMenu(false);
    try { await setFlag(c.id, f, me, on); } catch (e) { fail(e); }
  };

  return (
    <div className="relative group anim-fade-up">
      <button onClick={() => go(`${kind === "group" ? "groups" : "chats"}/${c.id}`)} className={cn("w-full flex items-center gap-3 px-3 py-3 rounded-2xl text-left transition", active ? "bg-accent/15" : "hover:bg-panel2")}>
        <Avatar name={title} seed={otherId || c.id} online={isOnline(other)} />
        <div className="flex-1 min-w-0">
          <div className="flex items-center gap-1.5">
            <span className="font-semibold text-sm truncate">{title}</span>
            {pinned && <Pin size={12} className="text-muted shrink-0" />}
            {muted && <BellOff size={12} className="text-muted shrink-0" />}
            <span className={cn("ml-auto text-[11px] shrink-0", unread ? "text-accent font-semibold" : "text-muted")}>{timeShort(ms(c.lastMessageAt))}</span>
          </div>
          <div className="flex items-center gap-1 mt-0.5">
            {last?.senderId === me && <Check size={14} className="text-muted shrink-0" />}
            <span className="text-[13px] text-muted truncate">
              {last ? (c.type === "group" && last.senderId !== me ? "" : "") + (last.text || "Message deleted") : "No messages yet"}
            </span>
            {unread > 0 && <span className={cn("ml-auto min-w-5 h-5 px-1.5 rounded-full text-[11px] font-bold flex items-center justify-center", muted ? "bg-line text-ink" : "bg-accent text-accent-fg")}>{unread > 99 ? "99+" : unread}</span>}
          </div>
        </div>
      </button>
      <button onClick={() => setMenu((m) => !m)} aria-label="Conversation options" className="absolute right-1 top-1 p-1.5 rounded-full text-muted opacity-0 group-hover:opacity-100 focus:opacity-100 hover:bg-panel">
        <MoreVertical size={14} />
      </button>
      {menu && (
        <>
          <div className="fixed inset-0 z-20" onClick={() => setMenu(false)} />
          <div className="absolute right-2 top-8 z-30 w-44 bg-panel2 border border-line rounded-2xl shadow-2xl p-1 anim-pop text-sm">
            <button className="w-full flex gap-2 items-center px-3 py-2 rounded-xl hover:bg-panel" onClick={() => flag("pinnedBy", !pinned)}><Pin size={14} />{pinned ? "Unpin" : "Pin"}</button>
            <button className="w-full flex gap-2 items-center px-3 py-2 rounded-xl hover:bg-panel" onClick={() => flag("mutedBy", !muted)}><BellOff size={14} />{muted ? "Unmute" : "Mute"}</button>
            <button className="w-full flex gap-2 items-center px-3 py-2 rounded-xl hover:bg-panel" onClick={() => flag("archivedBy", !archived)}><Archive size={14} />{archived ? "Unarchive" : "Archive"}</button>
          </div>
        </>
      )}
    </div>
  );
}

export function ConversationList({ kind, activeId }: { kind: "direct" | "group"; activeId?: string }) {
  const { user, config } = useApp();
  const { convs, loading, error, retry } = useConvs();
  const [q, setQ] = useState("");
  const [archived, setArchived] = useState(false);
  const [sheet, setSheet] = useState<null | "new" | "group" | "discover">(null);
  const me = user!.uid;

  const list = useMemo(() => {
    return convs
      .filter((c) => c.type === kind && (kind === "group" || c.lastMessage || c.id === activeId))
      .filter((c) => !!c.archivedBy?.includes(me) === archived)
      .sort((a, b) => Number(!!b.pinnedBy?.includes(me)) - Number(!!a.pinnedBy?.includes(me)) || ms(b.lastMessageAt) - ms(a.lastMessageAt));
  }, [convs, kind, archived, me, activeId]);
  const archivedCount = convs.filter((c) => c.type === kind && c.archivedBy?.includes(me)).length;

  return (
    <div className="h-full flex flex-col bg-panel">
      <div className="px-4 pt-5 pb-3 flex items-center gap-2">
        <h1 className="text-2xl font-extrabold tracking-tight flex-1">{kind === "group" ? "Groups" : "Chats"}</h1>
        {kind === "group" && <Btn variant="soft" className="!px-3" onClick={() => setSheet("discover")} aria-label="Discover groups"><Compass size={16} /></Btn>}
        <Btn className="!px-3" onClick={() => setSheet(kind === "group" ? "group" : "new")} aria-label={kind === "group" ? "New group" : "New chat"}><Plus size={18} /></Btn>
      </div>
      <div className="px-4 pb-2">
        <div className="relative">
          <Search size={16} className="absolute left-3.5 top-1/2 -translate-y-1/2 text-muted" />
          <input value={q} onChange={(e) => setQ(e.target.value)} placeholder="Search conversations" className="w-full rounded-2xl bg-panel2 border border-transparent focus:border-accent pl-10 pr-3 py-2.5 text-sm outline-none transition" />
        </div>
      </div>
      <div className="px-4 pb-2 flex gap-2 text-xs">
        <button onClick={() => setArchived(false)} className={cn("px-3 py-1.5 rounded-full font-medium", !archived ? "bg-accent text-accent-fg" : "bg-panel2 text-muted")}>Active</button>
        <button onClick={() => setArchived(true)} className={cn("px-3 py-1.5 rounded-full font-medium", archived ? "bg-accent text-accent-fg" : "bg-panel2 text-muted")}>Archived{archivedCount ? ` (${archivedCount})` : ""}</button>
      </div>
      <div className="flex-1 overflow-y-auto px-2 pb-24 md:pb-4">
        {error && <ErrorBox msg={error} onRetry={retry} />}
        {loading && !error && convs.length === 0 && <ListSkeleton />}
        {!loading && !error && list.length === 0 && (
          kind === "group" && config.features.groups === false ? <Empty icon={<Users size={28} />} title="Groups are disabled" text="An administrator has turned groups off." /> :
          archived ? <Empty icon={<Archive size={28} />} title="Nothing archived" /> :
          kind === "group" ? (
            <Empty icon={<Users size={28} />} title="No groups yet" text="Create a group or discover public ones." action={<div className="flex gap-2"><Btn onClick={() => setSheet("group")}>Create group</Btn><Btn variant="soft" onClick={() => setSheet("discover")}>Discover</Btn></div>} />
          ) : (
            <Empty icon={<MessageCircle size={28} />} title="No conversations yet" text="Find a friend by their @username to start a real, private chat." action={<Btn onClick={() => setSheet("new")}>Start a chat</Btn>} />
          )
        )}
        {list.map((c) => <Item key={c.id} c={c} kind={kind} q={q} active={c.id === activeId} />)}
        {list.length > 0 && <p className="text-center text-[11px] text-muted py-4 flex items-center justify-center gap-1"><CheckCheck size={12} /> {list.length} conversation{list.length > 1 ? "s" : ""}</p>}
      </div>
      {sheet === "new" && <NewChatSheet onClose={() => setSheet(null)} />}
      {sheet === "group" && <NewGroupSheet onClose={() => setSheet(null)} />}
      {sheet === "discover" && <DiscoverSheet onClose={() => setSheet(null)} />}
    </div>
  );
}
