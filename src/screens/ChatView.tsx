import { useEffect, useMemo, useRef, useState } from "react";
import { collection, limit, onSnapshot, orderBy, query } from "firebase/firestore";
import { ArrowLeft, Check, CheckCheck, Clock, Copy, CornerUpLeft, Info, Lock, Megaphone, Pencil, Search, Send, Trash2, X } from "lucide-react";
import { db } from "../firebase";
import { useApp } from "../context/AppContext";
import { useConvs } from "../context/ConvContext";
import { useUser } from "../lib/useUser";
import { deleteForEveryone, deleteForMe, editMessage, markRead, react, sendMessage, setTyping } from "../lib/api";
import { back, go } from "../lib/router";
import { clock, convTitle, dayLabel, isOnline, lastSeenText, ms } from "../lib/util";
import { Avatar, Btn, Empty, ErrorBox, Spinner } from "../components/ui";
import { UserCard } from "../components/Sheets";
import type { Conversation, Message } from "../types";
import { cn } from "../utils/cn";

const EMOJIS = ["👍", "❤️", "😂", "😮", "😢", "🙏"];
const PAGE = 40;

function SenderName({ uid }: { uid: string }) {
  const u = useUser(uid);
  return <span className="text-[11px] font-semibold text-accent mb-0.5 block">{u?.displayName || "…"}</span>;
}

function Highlight({ text, q }: { text: string; q: string }) {
  if (!q) return <>{text}</>;
  const i = text.toLowerCase().indexOf(q.toLowerCase());
  if (i < 0) return <>{text}</>;
  return <>{text.slice(0, i)}<mark className="bg-yellow-300/80 text-black rounded px-0.5">{text.slice(i, i + q.length)}</mark>{text.slice(i + q.length)}</>;
}

function Ticks({ m, conv, me }: { m: Message; conv: Conversation; me: string }) {
  const t = ms(m.createdAt);
  if (m.pending || !t) return <Clock size={12} className="opacity-70" />;
  const others = conv.members.filter((x) => x !== me);
  const read = others.length > 0 && others.every((o) => ms(conv.readAt?.[o]) >= t);
  const delivered = read || (others.length > 0 && others.every((o) => ms(conv.deliveredAt?.[o]) >= t));
  if (read) return <CheckCheck size={14} className="text-sky-300" />;
  if (delivered) return <CheckCheck size={14} className="opacity-80" />;
  return <Check size={14} className="opacity-80" />;
}

export function ChatView({ id, base }: { id: string; base: string }) {
  const { user, profile, fail, toast } = useApp();
  const { byId, loading: convLoading } = useConvs();
  const me = user!.uid;
  const conv = byId(id);
  const otherId = conv?.type === "direct" ? conv.members.find((m) => m !== me) : undefined;
  const other = useUser(otherId);

  const [msgs, setMsgs] = useState<Message[]>([]);
  const [count, setCount] = useState(PAGE);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [nonce, setNonce] = useState(0);
  const [text, setText] = useState("");
  const [replyTo, setReplyTo] = useState<Message | null>(null);
  const [editing, setEditing] = useState<Message | null>(null);
  const [selected, setSelected] = useState<string | null>(null);
  const [searching, setSearching] = useState(false);
  const [q, setQ] = useState("");
  const [card, setCard] = useState(false);
  const [, tick] = useState(0);
  const bottom = useRef<HTMLDivElement>(null);
  const scroller = useRef<HTMLDivElement>(null);
  const near = useRef(true);
  const lastTyping = useRef(0);

  // live messages (newest N, paginated by raising N)
  useEffect(() => {
    setLoading(true);
    setError(null);
    const timer = setTimeout(() => setLoading(false), 10000);
    const unsub = onSnapshot(
      query(collection(db, "conversations", id, "messages"), orderBy("createdAt", "desc"), limit(count)),
      { includeMetadataChanges: true },
      (snap) => {
        clearTimeout(timer);
        const list = snap.docs.map((d) => ({ id: d.id, ...d.data({ serverTimestamps: "estimate" }), pending: d.metadata.hasPendingWrites }) as Message);
        setMsgs(list.reverse());
        setLoading(false);
      },
      (e) => { clearTimeout(timer); setLoading(false); setError((e as { code?: string }).code === "permission-denied" ? "You don't have access to this conversation." : (e as Error).message); }
    );
    return () => { clearTimeout(timer); unsub(); };
  }, [id, count, nonce]);

  // mark as read while the chat is open and visible
  const unread = conv?.unread?.[me] || 0;
  useEffect(() => {
    if (unread > 0 && !document.hidden) markRead(id, me, profile?.privacy.readReceipts !== false);
  }, [unread, id, me, profile?.privacy.readReceipts, msgs.length]);
  useEffect(() => {
    const f = () => { if (!document.hidden && (conv?.unread?.[me] || 0) > 0) markRead(id, me, profile?.privacy.readReceipts !== false); };
    document.addEventListener("visibilitychange", f);
    return () => document.removeEventListener("visibilitychange", f);
  }, [conv?.unread, id, me, profile?.privacy.readReceipts]);

  // typing ticker
  useEffect(() => { const t = setInterval(() => tick((x) => x + 1), 2500); return () => clearInterval(t); }, []);

  const visible = useMemo(() => msgs.filter((m) => !m.deletedFor?.includes(me)), [msgs, me]);
  const shown = useMemo(() => (q.trim() ? visible.filter((m) => !m.deletedForAll && m.text.toLowerCase().includes(q.trim().toLowerCase())) : visible), [visible, q]);

  useEffect(() => {
    const last = visible[visible.length - 1];
    if (near.current || last?.senderId === me) bottom.current?.scrollIntoView({ behavior: "smooth", block: "end" });
  }, [visible.length, me, visible]);

  if (!conv) {
    return convLoading ? (
      <div className="flex-1 flex items-center justify-center"><Spinner /></div>
    ) : (
      <div className="flex-1 flex items-center justify-center"><Empty icon={<Lock size={28} />} title="Conversation unavailable" text="It doesn't exist or you're no longer a member." action={<Btn onClick={() => go(base)}>Back</Btn>} /></div>
    );
  }

  const isGroup = conv.type === "group";
  const title = convTitle(conv, me, other);
  const isAdmin = !!conv.admins?.includes(me);
  const canPost = !isGroup || !conv.permissions?.onlyAdminsSend || isAdmin;
  const typingNames = Object.entries(conv.typing || {}).filter(([u, t]) => u !== me && Date.now() - (t || 0) < 6000);
  const sub = typingNames.length
    ? isGroup ? "someone is typing…" : "typing…"
    : isGroup ? `${conv.members.length} members` : lastSeenText(other);

  async function send() {
    const t = text.trim();
    if (!t || !conv) return;
    if (editing) {
      const m = editing;
      setEditing(null); setText("");
      try { await editMessage(id, m.id, t); } catch (e) { fail(e); }
      return;
    }
    const rt = replyTo;
    setText(""); setReplyTo(null);
    near.current = true;
    const mid = (crypto.randomUUID?.() || String(Date.now()) + Math.random()).replace(/-/g, ""); // stable id => retries can never duplicate
    sendMessage(conv, me, t, rt, mid).catch((e) => {
      if ((e as { code?: string }).code === "permission-denied") toast("Message not delivered. You may be blocked, suspended, or not allowed to post here.", "err");
      else fail(e);
      setText((cur) => cur || t);
    });
  }

  function onType(v: string) {
    setText(v);
    if (Date.now() - lastTyping.current > 3000 && v) { lastTyping.current = Date.now(); setTyping(id, me); }
  }

  const canEdit = (m: Message) => m.senderId === me && !m.deletedForAll && Date.now() - ms(m.createdAt) < 15 * 60 * 1000;
  const sel = selected ? visible.find((m) => m.id === selected) : null;

  let lastDay = "";
  return (
    <div className="flex-1 min-w-0 flex flex-col h-full bg-bg relative">
      {/* header */}
      <header className="flex items-center gap-2 px-2 md:px-4 py-2.5 bg-panel border-b border-line">
        <button onClick={() => back(base)} className="md:hidden p-2 rounded-full hover:bg-panel2" aria-label="Back"><ArrowLeft size={20} /></button>
        <button onClick={() => (isGroup ? go(`groups/${id}/info`) : setCard(true))} className="flex items-center gap-3 flex-1 min-w-0 text-left">
          <Avatar name={title} seed={otherId || id} size={40} online={isOnline(other)} />
          <div className="min-w-0">
            <p className="font-semibold text-sm truncate">{title}</p>
            <p className={cn("text-xs truncate", typingNames.length ? "text-accent" : "text-muted")}>{sub || (other ? `@${other.username}` : "")}</p>
          </div>
        </button>
        <button onClick={() => { setSearching((s) => !s); setQ(""); }} className="p-2 rounded-full hover:bg-panel2 text-muted" aria-label="Search in chat"><Search size={18} /></button>
        {isGroup && <button onClick={() => go(`groups/${id}/info`)} className="p-2 rounded-full hover:bg-panel2 text-muted" aria-label="Group info"><Info size={18} /></button>}
      </header>
      {searching && (
        <div className="px-3 py-2 bg-panel border-b border-line anim-fade-up">
          <input autoFocus value={q} onChange={(e) => setQ(e.target.value)} placeholder="Search messages in this chat" className="w-full rounded-xl bg-panel2 px-3 py-2 text-sm outline-none border border-transparent focus:border-accent" />
          <p className="text-[11px] text-muted mt-1">{q ? `${shown.length} match${shown.length === 1 ? "" : "es"} in loaded messages` : "Searches the messages currently loaded — load older to search further back."}</p>
        </div>
      )}
      {isGroup && conv.announcement && (
        <div className="flex gap-2 items-start px-4 py-2 bg-accent/10 border-b border-accent/20 text-xs"><Megaphone size={14} className="text-accent mt-0.5 shrink-0" /><span className="line-clamp-2">{conv.announcement}</span></div>
      )}

      {/* messages */}
      <div ref={scroller} onScroll={(e) => { const el = e.currentTarget; near.current = el.scrollHeight - el.scrollTop - el.clientHeight < 140; }} className="flex-1 overflow-y-auto px-3 md:px-6 py-4 space-y-1" onClick={() => setSelected(null)}>
        {error && <ErrorBox msg={error} onRetry={() => setNonce((n) => n + 1)} />}
        {loading && msgs.length === 0 && (
          <div className="space-y-3">{[60, 40, 70, 35].map((w, i) => <div key={i} className={cn("skeleton h-10 rounded-2xl", i % 2 ? "ml-auto" : "")} style={{ width: `${w}%` }} />)}</div>
        )}
        {!loading && !error && msgs.length >= count && (
          <div className="flex justify-center pb-2"><Btn variant="soft" className="!py-1.5 text-xs" onClick={() => setCount((c) => c + PAGE)}>Load older messages</Btn></div>
        )}
        {!loading && !error && visible.length === 0 && (
          <Empty icon={<Send size={26} />} title="Say hello 👋" text={isGroup ? "This group has no messages yet." : `This is the start of your conversation with ${title}.`} />
        )}
        {shown.map((m, i) => {
          const mine = m.senderId === me;
          const t = ms(m.createdAt);
          const day = t ? dayLabel(t) : "";
          const sep = day && day !== lastDay;
          if (day) lastDay = day;
          const prev = shown[i - 1];
          const grouped = prev && prev.senderId === m.senderId && !sep;
          const reactions = Object.entries(m.reactions || {});
          const counts = reactions.reduce<Record<string, number>>((a, [, e]) => ({ ...a, [e]: (a[e] || 0) + 1 }), {});
          const myReact = m.reactions?.[me];
          return (
            <div key={m.id}>
              {sep && <div className="flex justify-center my-3"><span className="text-[11px] text-muted bg-panel2 px-3 py-1 rounded-full">{day}</span></div>}
              <div className={cn("flex flex-col", mine ? "items-end" : "items-start", grouped ? "mt-0.5" : "mt-2")}>
                <div
                  onClick={(e) => { e.stopPropagation(); if (!m.deletedForAll) setSelected(selected === m.id ? null : m.id); }}
                  className={cn("max-w-[82%] md:max-w-[65%] px-3 py-2 text-[15px] leading-snug cursor-pointer break-words transition anim-pop", mine ? "bg-accent text-accent-fg rounded-2xl rounded-br-md" : "bg-bubble-in text-ink border border-line rounded-2xl rounded-bl-md", selected === m.id && "ring-2 ring-accent/60", m.deletedForAll && "opacity-70 italic")}
                >
                  {isGroup && !mine && !grouped && <SenderName uid={m.senderId} />}
                  {m.replyTo && !m.deletedForAll && (
                    <div className={cn("text-xs rounded-lg px-2 py-1 mb-1 border-l-2", mine ? "bg-black/15 border-white/60" : "bg-panel2 border-accent")}>
                      <p className="font-semibold opacity-90">{m.replyTo.senderId === me ? "You" : "Reply"}</p>
                      <p className="line-clamp-2 opacity-80">{m.replyTo.text || "Deleted message"}</p>
                    </div>
                  )}
                  {m.deletedForAll ? <span className="flex items-center gap-1.5 text-sm"><Trash2 size={13} /> This message was deleted</span> : <span className="whitespace-pre-wrap"><Highlight text={m.text} q={q.trim()} /></span>}
                  <span className={cn("float-right ml-3 mt-1.5 flex items-center gap-1 text-[10px] leading-none", mine ? "text-accent-fg/75" : "text-muted")}>
                    {m.editedAt && !m.deletedForAll && <span>edited</span>}
                    {clock(t)}
                    {mine && !m.deletedForAll && <Ticks m={m} conv={conv} me={me} />}
                  </span>
                  <span className="clear-both block" />
                </div>
                {reactions.length > 0 && (
                  <div className="flex gap-1 -mt-1.5 mx-2 z-10">
                    {Object.entries(counts).map(([e, n]) => (
                      <button key={e} onClick={(ev) => { ev.stopPropagation(); react(id, m.id, me, myReact === e ? null : e).catch(fail); }} className={cn("text-xs px-1.5 py-0.5 rounded-full border bg-panel", myReact === e ? "border-accent" : "border-line")}>{e}{n > 1 ? ` ${n}` : ""}</button>
                    ))}
                  </div>
                )}
                {sel?.id === m.id && (
                  <div onClick={(e) => e.stopPropagation()} className="anim-pop mt-1 bg-panel2 border border-line rounded-2xl p-1.5 shadow-2xl flex flex-col gap-1 z-20">
                    <div className="flex gap-0.5">
                      {EMOJIS.map((e) => (
                        <button key={e} onClick={() => { react(id, m.id, me, myReact === e ? null : e).catch(fail); setSelected(null); }} className={cn("w-9 h-9 rounded-xl text-lg hover:bg-panel", myReact === e && "bg-accent/20")}>{e}</button>
                      ))}
                    </div>
                    <div className="flex flex-wrap gap-1 text-xs">
                      <Btn variant="ghost" className="!py-1.5 !px-2.5" onClick={() => { setReplyTo(m); setEditing(null); setSelected(null); }}><CornerUpLeft size={14} />Reply</Btn>
                      <Btn variant="ghost" className="!py-1.5 !px-2.5" onClick={() => { navigator.clipboard?.writeText(m.text); toast("Copied"); setSelected(null); }}><Copy size={14} />Copy</Btn>
                      {canEdit(m) && <Btn variant="ghost" className="!py-1.5 !px-2.5" onClick={() => { setEditing(m); setReplyTo(null); setText(m.text); setSelected(null); }}><Pencil size={14} />Edit</Btn>}
                      <Btn variant="ghost" className="!py-1.5 !px-2.5" onClick={() => { deleteForMe(id, m.id, me).catch(fail); setSelected(null); }}><Trash2 size={14} />For me</Btn>
                      {mine && <Btn variant="ghost" className="!py-1.5 !px-2.5 !text-red-400" onClick={() => { deleteForEveryone(id, m.id).catch(fail); setSelected(null); }}><Trash2 size={14} />For everyone</Btn>}
                    </div>
                  </div>
                )}
              </div>
            </div>
          );
        })}
        {typingNames.length > 0 && (
          <div className="flex items-center gap-1 bg-bubble-in border border-line w-fit rounded-2xl rounded-bl-md px-3 py-3 mt-2">
            {[0, 1, 2].map((i) => <span key={i} className="typing-dot w-1.5 h-1.5 rounded-full bg-muted" />)}
          </div>
        )}
        <div ref={bottom} />
      </div>

      {/* composer */}
      <div className="bg-panel border-t border-line px-3 py-2.5 pb-[calc(0.625rem+env(safe-area-inset-bottom))]">
        {(replyTo || editing) && (
          <div className="flex items-center gap-2 mb-2 px-3 py-2 bg-panel2 rounded-xl border-l-2 border-accent anim-fade-up">
            <div className="flex-1 min-w-0 text-xs">
              <p className="font-semibold text-accent">{editing ? "Editing message" : `Replying to ${replyTo!.senderId === me ? "yourself" : "message"}`}</p>
              <p className="truncate text-muted">{(editing || replyTo)!.text}</p>
            </div>
            <button onClick={() => { setReplyTo(null); setEditing(null); setText(""); }} aria-label="Cancel"><X size={16} /></button>
          </div>
        )}
        {canPost ? (
          <div className="flex items-end gap-2">
            <textarea
              value={text}
              onChange={(e) => onType(e.target.value)}
              onKeyDown={(e) => { if (e.key === "Enter" && !e.shiftKey && window.matchMedia("(hover: hover)").matches) { e.preventDefault(); send(); } }}
              rows={1}
              maxLength={4000}
              placeholder="Message"
              className="flex-1 resize-none max-h-32 rounded-3xl bg-panel2 border border-transparent focus:border-accent px-4 py-3 text-[15px] outline-none transition"
              style={{ height: Math.min(128, 24 + Math.max(0, text.split("\n").length - 1) * 22) + 24 }}
            />
            <button onClick={send} disabled={!text.trim()} aria-label="Send" className="w-12 h-12 rounded-full bg-accent text-accent-fg flex items-center justify-center shrink-0 disabled:opacity-40 active:scale-90 transition shadow-lg shadow-accent/30">
              {editing ? <Check size={20} /> : <Send size={19} />}
            </button>
          </div>
        ) : (
          <p className="text-center text-sm text-muted py-2.5 flex items-center justify-center gap-2"><Megaphone size={14} /> Only admins can send messages in this group.</p>
        )}
      </div>
      {card && otherId && <UserCard uid={otherId} conversationId={id} onClose={() => setCard(false)} />}
    </div>
  );
}
