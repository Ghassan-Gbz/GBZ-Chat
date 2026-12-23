import { useEffect, useRef, type ReactNode } from "react";
import { CircleDashed, MessageCircle, Settings as SettingsIcon, Users } from "lucide-react";
import { useApp } from "../context/AppContext";
import { ConvProvider, useConvs } from "../context/ConvContext";
import { useRoute, go } from "../lib/router";
import { writePresence } from "../lib/api";
import { cn } from "../utils/cn";
import { ConversationList } from "./ConversationList";
import { ChatView } from "./ChatView";
import { GroupInfo } from "./GroupInfo";
import { Updates } from "./Updates";
import { SettingsScreen } from "./Settings";
import { Admin } from "./Admin";
import { Empty } from "../components/ui";

function NavBtn({ active, onClick, icon, label, badge }: { active: boolean; onClick: () => void; icon: ReactNode; label: string; badge?: number }) {
  return (
    <button onClick={onClick} aria-label={label} className={cn("relative flex flex-col items-center gap-0.5 px-3 py-2 rounded-2xl transition md:w-14", active ? "text-accent" : "text-muted hover:text-ink")}>
      <span className={cn("px-4 py-1 rounded-full transition", active && "bg-accent/15")}>{icon}</span>
      <span className="text-[10px] font-medium">{label}</span>
      {!!badge && <span className="absolute top-0.5 left-1/2 ml-2 min-w-4 h-4 px-1 rounded-full bg-accent text-accent-fg text-[10px] font-bold flex items-center justify-center">{badge > 99 ? "99+" : badge}</span>}
    </button>
  );
}

function usePresence() {
  const { profile } = useApp();
  const ref = useRef(profile);
  ref.current = profile;
  const key = profile ? `${profile.id}|${profile.privacy.showOnline}|${profile.privacy.showLastSeen}` : "";
  useEffect(() => {
    if (!key) return;
    const set = (on: boolean) => { if (ref.current) writePresence(ref.current, on).catch(() => {}); };
    set(!document.hidden);
    // 4-minute heartbeat keeps free-plan write usage low (see docs/KNOWN_LIMITATIONS.md)
    const iv = setInterval(() => { if (!document.hidden) set(true); }, 4 * 60 * 1000);
    const vis = () => set(!document.hidden);
    const off = () => set(false);
    document.addEventListener("visibilitychange", vis);
    window.addEventListener("pagehide", off);
    return () => { clearInterval(iv); document.removeEventListener("visibilitychange", vis); window.removeEventListener("pagehide", off); };
  }, [key]);
}

function Shell() {
  const { config, profile } = useApp();
  const { convs } = useConvs();
  const route = useRoute();
  usePresence();
  const [seg = "chats", id, sub] = route;
  const me = profile!.id;

  const unreadOf = (t: "direct" | "group") => convs.filter((c) => c.type === t && !c.mutedBy?.includes(me)).reduce((n, c) => n + (c.unread?.[me] || 0), 0);

  if (seg === "admin") return <Admin />;

  const inChat = (seg === "chats" || seg === "groups") && !!id;
  const tabs = [
    { k: "chats", label: "Chats", icon: <MessageCircle size={22} />, badge: unreadOf("direct"), on: true },
    { k: "updates", label: "Updates", icon: <CircleDashed size={22} />, on: config.features.statuses },
    { k: "groups", label: "Groups", icon: <Users size={22} />, badge: unreadOf("group"), on: config.features.groups },
    { k: "settings", label: "Settings", icon: <SettingsIcon size={22} />, on: true },
  ].filter((t) => t.on);

  const kind = seg === "groups" ? "group" : "direct";

  return (
    <div className="h-full flex flex-col md:flex-row bg-bg">
      <aside className="hidden md:flex w-20 flex-col items-center py-5 gap-2 bg-panel border-r border-line">
        <div className="w-11 h-11 rounded-2xl bg-accent text-accent-fg flex items-center justify-center mb-4 shadow-lg shadow-accent/30"><MessageCircle size={22} /></div>
        {tabs.map((t) => <NavBtn key={t.k} active={seg === t.k} onClick={() => go(t.k)} icon={t.icon} label={t.label} badge={t.badge} />)}
      </aside>

      <main className="flex-1 min-h-0 flex">
        {(seg === "chats" || seg === "groups") && (
          <>
            <div className={cn("w-full md:w-[360px] md:shrink-0 md:border-r border-line min-h-0", id && "hidden md:block")}>
              <ConversationList kind={kind} activeId={id} />
            </div>
            <div className={cn("flex-1 min-w-0 min-h-0", !id && "hidden md:flex")}>
              {id ? (
                sub === "info" ? <GroupInfo key={id} id={id} /> : <ChatView key={id} id={id} base={seg} />
              ) : (
                <div className="m-auto"><Empty icon={<MessageCircle size={28} />} title={seg === "groups" ? "Select a group" : "Select a conversation"} text="Your messages sync in real time across all your devices." /></div>
              )}
            </div>
          </>
        )}
        {seg === "updates" && <div className="flex-1 min-w-0 min-h-0"><Updates /></div>}
        {seg === "settings" && <div className="flex-1 min-w-0 min-h-0"><SettingsScreen /></div>}
        {!["chats", "groups", "updates", "settings"].includes(seg) && <div className="m-auto"><Empty icon={<MessageCircle size={28} />} title="Page not found" action={<button className="text-accent text-sm" onClick={() => go("chats")}>Go to chats</button>} /></div>}
      </main>

      {!inChat && (
        <nav className="md:hidden flex justify-around bg-panel/95 backdrop-blur border-t border-line pb-[env(safe-area-inset-bottom)]">
          {tabs.map((t) => <NavBtn key={t.k} active={seg === t.k} onClick={() => go(t.k)} icon={t.icon} label={t.label} badge={t.badge} />)}
        </nav>
      )}
    </div>
  );
}

export function Home() {
  return (
    <ConvProvider>
      <Shell />
    </ConvProvider>
  );
}
