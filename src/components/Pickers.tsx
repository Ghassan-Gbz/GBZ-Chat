import { useEffect, useState } from "react";
import { Check, Search } from "lucide-react";
import { useConvs } from "../context/ConvContext";
import { useApp } from "../context/AppContext";
import { useUser } from "../lib/useUser";
import { searchUsers } from "../lib/api";
import type { UserProfile } from "../types";
import { Avatar, Spinner } from "./ui";
import { cn } from "../utils/cn";

function PickRow({ uid, selected, onToggle }: { uid: string; selected: boolean; onToggle: () => void }) {
  const u = useUser(uid);
  if (!u) return null;
  return (
    <button type="button" onClick={onToggle} className="w-full flex items-center gap-3 px-2 py-2 rounded-xl hover:bg-panel2 text-left">
      <Avatar name={u.displayName} seed={u.id} size={36} />
      <span className="flex-1 min-w-0">
        <span className="block text-sm font-medium truncate">{u.displayName}</span>
        <span className="block text-xs text-muted">@{u.username}</span>
      </span>
      <span className={cn("w-5 h-5 rounded-md border flex items-center justify-center", selected ? "bg-accent border-accent text-accent-fg" : "border-line")}>
        {selected && <Check size={14} />}
      </span>
    </button>
  );
}

/** Pick people from your existing direct chats, or find anyone by username. */
export function ContactPicker({ selected, onChange, exclude = [] }: { selected: string[]; onChange: (s: string[]) => void; exclude?: string[] }) {
  const { user } = useApp();
  const { convs } = useConvs();
  const [q, setQ] = useState("");
  const [res, setRes] = useState<UserProfile[]>([]);
  const [busy, setBusy] = useState(false);
  const [extra, setExtra] = useState<string[]>([]);
  const contacts = convs.filter((c) => c.type === "direct").map((c) => c.members.find((m) => m !== user?.uid)!).filter(Boolean);
  const all = Array.from(new Set([...contacts, ...extra])).filter((x) => !exclude.includes(x));

  useEffect(() => {
    if (q.replace("@", "").length < 2) return setRes([]);
    setBusy(true);
    const t = setTimeout(() => searchUsers(q).then(setRes).catch(() => setRes([])).finally(() => setBusy(false)), 350);
    return () => clearTimeout(t);
  }, [q]);

  const toggle = (id: string) => onChange(selected.includes(id) ? selected.filter((x) => x !== id) : [...selected, id]);

  return (
    <div>
      <div className="relative mb-2">
        <Search size={16} className="absolute left-3 top-1/2 -translate-y-1/2 text-muted" />
        <input value={q} onChange={(e) => setQ(e.target.value)} placeholder="Find by @username" className="w-full rounded-xl bg-panel2 border border-line pl-9 pr-3 py-2.5 text-sm outline-none focus:border-accent" />
        {busy && <Spinner className="absolute right-3 top-1/2 -translate-y-1/2 text-muted" />}
      </div>
      {res.filter((r) => r.id !== user?.uid && !exclude.includes(r.id)).map((r) => (
        <button key={r.id} type="button" onClick={() => { setExtra((e) => [...new Set([...e, r.id])]); if (!selected.includes(r.id)) toggle(r.id); setQ(""); }} className="w-full flex items-center gap-3 px-2 py-2 rounded-xl hover:bg-panel2 text-left">
          <Avatar name={r.displayName} seed={r.id} size={32} />
          <span className="text-sm">{r.displayName} <span className="text-muted">@{r.username}</span></span>
        </button>
      ))}
      <div className="max-h-56 overflow-y-auto">
        {all.length === 0 && <p className="text-xs text-muted px-2 py-3">No contacts yet — search a username above.</p>}
        {all.map((id) => <PickRow key={id} uid={id} selected={selected.includes(id)} onToggle={() => toggle(id)} />)}
      </div>
    </div>
  );
}
