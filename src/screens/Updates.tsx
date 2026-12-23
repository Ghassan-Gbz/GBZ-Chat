import { useEffect, useMemo, useState } from "react";
import { collection, limit, onSnapshot, query, where } from "firebase/firestore";
import { CircleDashed, Eye, ImageOff, Pencil, Trash2, X } from "lucide-react";
import { db } from "../firebase";
import { useApp } from "../context/AppContext";
import { useConvs } from "../context/ConvContext";
import { useUser } from "../lib/useUser";
import { deleteStatus, postStatus, viewStatus } from "../lib/api";
import { ms, STATUS_COLORS, timeShort } from "../lib/util";
import { Avatar, Btn, Empty, ErrorBox, ListSkeleton, Sheet } from "../components/ui";
import { ContactPicker } from "../components/Pickers";
import type { StatusDoc } from "../types";
import { cn } from "../utils/cn";

function Viewer({ uid, items, onClose }: { uid: string; items: StatusDoc[]; onClose: () => void }) {
  const { user, fail } = useApp();
  const me = user!.uid;
  const [i, setI] = useState(0);
  const s = items[Math.min(i, items.length - 1)];
  const author = useUser(s?.authorId);
  const mine = s?.authorId === me;

  useEffect(() => {
    if (!s) return onClose();
    if (!mine && !s.viewedBy.includes(me)) viewStatus(s.id, me).catch(() => {});
    const t = setTimeout(() => (i < items.length - 1 ? setI(i + 1) : onClose()), 6000);
    return () => clearTimeout(t);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [i, s?.id]);
  if (!s) return null;

  return (
    <div className="fixed inset-0 z-[60] flex items-center justify-center" style={{ background: s.color }}>
      <div className="absolute top-0 inset-x-0 p-3 pt-[calc(0.75rem+env(safe-area-inset-top))] bg-gradient-to-b from-black/40 to-transparent">
        <div className="flex gap-1 mb-3">
          {items.map((it, k) => (
            <div key={it.id} className="h-1 flex-1 rounded-full bg-white/30 overflow-hidden">
              <div key={`${i}-${k}`} className="h-full bg-white" style={{ width: k < i ? "100%" : k === i ? undefined : "0", animation: k === i ? "progress 6s linear forwards" : undefined }} />
            </div>
          ))}
        </div>
        <div className="flex items-center gap-3 text-white">
          <Avatar name={author?.displayName} seed={uid} size={36} />
          <div className="flex-1"><p className="text-sm font-semibold">{mine ? "My status" : author?.displayName}</p><p className="text-xs opacity-80">{timeShort(ms(s.createdAt))}</p></div>
          <button onClick={onClose} aria-label="Close" className="p-2"><X size={22} /></button>
        </div>
      </div>
      <button className="absolute left-0 top-20 bottom-24 w-1/3" aria-label="Previous" onClick={() => setI(Math.max(0, i - 1))} />
      <button className="absolute right-0 top-20 bottom-24 w-1/3" aria-label="Next" onClick={() => (i < items.length - 1 ? setI(i + 1) : onClose())} />
      <p className="text-white text-2xl md:text-3xl font-bold text-center px-8 max-w-2xl whitespace-pre-wrap break-words pointer-events-none anim-pop" key={s.id}>{s.text}</p>
      {mine && (
        <div className="absolute bottom-0 inset-x-0 p-4 pb-[calc(1rem+env(safe-area-inset-bottom))] flex items-center justify-between text-white bg-gradient-to-t from-black/50 to-transparent">
          <span className="flex items-center gap-2 text-sm"><Eye size={18} /> {s.viewedBy.length} view{s.viewedBy.length === 1 ? "" : "s"}</span>
          <button onClick={async () => { try { await deleteStatus(s.id); onClose(); } catch (e) { fail(e); } }} className="p-2 rounded-full bg-black/30" aria-label="Delete status"><Trash2 size={18} /></button>
        </div>
      )}
    </div>
  );
}

function Viewers({ ids }: { ids: string[] }) {
  return <>{ids.map((v) => <ViewerName key={v} uid={v} />)}</>;
}
function ViewerName({ uid }: { uid: string }) {
  const u = useUser(uid);
  return <span className="text-xs bg-panel2 rounded-full px-2.5 py-1">{u?.displayName || "…"}</span>;
}

function AuthorRow({ uid, items, onOpen }: { uid: string; items: StatusDoc[]; onOpen: () => void }) {
  const { user } = useApp();
  const u = useUser(uid);
  const unseen = items.some((s) => !s.viewedBy.includes(user!.uid));
  const last = items[items.length - 1];
  return (
    <button onClick={onOpen} className="w-full flex items-center gap-3 px-3 py-3 rounded-2xl hover:bg-panel2 text-left anim-fade-up">
      <Avatar name={u?.displayName} seed={uid} ring={unseen ? "new" : "seen"} />
      <div className="flex-1 min-w-0">
        <p className="text-sm font-semibold truncate">{u?.displayName || "…"}</p>
        <p className="text-xs text-muted truncate">{items.length} update{items.length > 1 ? "s" : ""} · {timeShort(ms(last.createdAt))}</p>
      </div>
    </button>
  );
}

export function Updates() {
  const { user, profile, fail, toast } = useApp();
  const { convs } = useConvs();
  const me = user!.uid;
  const [all, setAll] = useState<StatusDoc[] | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [compose, setCompose] = useState(false);
  const [view, setView] = useState<string | null>(null);
  const [now, setNow] = useState(Date.now());

  useEffect(() => {
    const t = setInterval(() => setNow(Date.now()), 60000);
    return () => clearInterval(t);
  }, []);
  useEffect(() => {
    return onSnapshot(
      query(collection(db, "statuses"), where("visibleTo", "array-contains", me), limit(100)),
      (s) => { setAll(s.docs.map((d) => ({ id: d.id, ...d.data({ serverTimestamps: "estimate" }) }) as StatusDoc)); setError(null); },
      (e) => { setError((e as Error).message); setAll([]); }
    );
  }, [me]);

  const live = useMemo(() => (all || []).filter((s) => ms(s.expiresAt) > now).sort((a, b) => ms(a.createdAt) - ms(b.createdAt)), [all, now]);
  const groups = useMemo(() => {
    const m = new Map<string, StatusDoc[]>();
    live.forEach((s) => m.set(s.authorId, [...(m.get(s.authorId) || []), s]));
    return m;
  }, [live]);
  const mine = groups.get(me) || [];
  const others = [...groups.entries()].filter(([u]) => u !== me).sort((a, b) => Number(a[1].every((s) => s.viewedBy.includes(me))) - Number(b[1].every((s) => s.viewedBy.includes(me))));

  return (
    <div className="h-full overflow-y-auto bg-panel md:bg-bg">
      <div className="max-w-xl mx-auto p-4 pb-28">
        <div className="flex items-center mb-4">
          <h1 className="text-2xl font-extrabold tracking-tight flex-1">Updates</h1>
          <Btn onClick={() => setCompose(true)}><Pencil size={16} /> New status</Btn>
        </div>
        {error && <ErrorBox msg={error} />}
        {all === null && <ListSkeleton rows={4} />}
        {all !== null && (
          <>
            <button onClick={() => (mine.length ? setView(me) : setCompose(true))} className="w-full flex items-center gap-3 px-3 py-3 rounded-2xl hover:bg-panel2 text-left">
              <Avatar name={profile?.displayName} seed={me} ring={mine.length ? "seen" : false} />
              <div className="flex-1">
                <p className="text-sm font-semibold">My status</p>
                <p className="text-xs text-muted">{mine.length ? `${mine.length} active · tap to view` : "Share a text update that disappears in 24 hours"}</p>
              </div>
            </button>
            {mine.length > 0 && (
              <div className="px-3 pb-2 flex flex-wrap gap-1.5 items-center text-muted text-xs"><Eye size={13} /> Seen by: {mine.flatMap((s) => s.viewedBy).length ? <Viewers ids={[...new Set(mine.flatMap((s) => s.viewedBy))]} /> : "nobody yet"}</div>
            )}
            <p className="text-xs font-semibold text-muted uppercase tracking-wider px-3 pt-4 pb-2">Recent updates</p>
            {others.length === 0 ? (
              <Empty icon={<CircleDashed size={28} />} title="No updates yet" text="Statuses from people you chat with appear here for 24 hours." />
            ) : others.map(([u, items]) => <AuthorRow key={u} uid={u} items={items} onOpen={() => setView(u)} />)}
            <div className="mt-6 flex items-start gap-3 p-4 rounded-2xl bg-panel2 text-xs text-muted">
              <ImageOff size={16} className="shrink-0 mt-0.5" />
              <p>Photo, video and voice statuses are <b>not available</b>: they need Firebase Storage, which requires the paid Blaze plan. Text statuses are fully functional.</p>
            </div>
          </>
        )}
      </div>
      {view && groups.get(view) && <Viewer uid={view} items={groups.get(view)!} onClose={() => setView(null)} />}
      {compose && <Composer onClose={() => setCompose(false)} onDone={() => { setCompose(false); toast("Status posted for 24 hours"); }} fail={fail} contacts={convs.filter((c) => c.type === "direct").map((c) => c.members.find((m) => m !== me)!)} me={me} />}
    </div>
  );
}

function Composer({ onClose, onDone, fail, contacts, me }: { onClose: () => void; onDone: () => void; fail: (e: unknown) => void; contacts: string[]; me: string }) {
  const [text, setText] = useState("");
  const [color, setColor] = useState(STATUS_COLORS[0]);
  const [aud, setAud] = useState<"all" | "some">("all");
  const [sel, setSel] = useState<string[]>([]);
  const [busy, setBusy] = useState(false);
  return (
    <Sheet title="New text status" onClose={onClose}>
      <div className="rounded-3xl p-6 min-h-40 flex items-center justify-center mb-3 transition-colors" style={{ background: color }}>
        <textarea value={text} onChange={(e) => setText(e.target.value)} maxLength={700} rows={4} placeholder="What's on your mind?" autoFocus className="w-full bg-transparent text-white text-xl font-bold text-center placeholder:text-white/60 outline-none resize-none" />
      </div>
      <div className="flex gap-2 mb-4 justify-center">
        {STATUS_COLORS.map((c) => <button key={c} onClick={() => setColor(c)} aria-label="Colour" className={cn("w-8 h-8 rounded-full transition", color === c && "ring-2 ring-offset-2 ring-offset-panel ring-ink")} style={{ background: c }} />)}
      </div>
      <div className="flex bg-panel2 rounded-2xl p-1 mb-3 text-sm">
        <button onClick={() => setAud("all")} className={cn("flex-1 py-2 rounded-xl font-medium", aud === "all" ? "bg-panel shadow" : "text-muted")}>All my contacts ({contacts.length})</button>
        <button onClick={() => setAud("some")} className={cn("flex-1 py-2 rounded-xl font-medium", aud === "some" ? "bg-panel shadow" : "text-muted")}>Only selected</button>
      </div>
      {aud === "some" && <div className="mb-3"><ContactPicker selected={sel} onChange={setSel} /></div>}
      <Btn className="w-full" loading={busy} disabled={!text.trim() || (aud === "some" && !sel.length)} onClick={async () => {
        setBusy(true);
        try { await postStatus(me, text.trim(), color, aud === "all" ? contacts : sel); onDone(); } catch (e) { fail(e); } finally { setBusy(false); }
      }}>Post status</Btn>
    </Sheet>
  );
}
