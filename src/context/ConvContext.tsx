import { createContext, useContext, useEffect, useMemo, useRef, useState, type ReactNode } from "react";
import { collection, limit, onSnapshot, query, where } from "firebase/firestore";
import { db } from "../firebase";
import { useApp } from "./AppContext";
import type { Conversation } from "../types";
import { markDelivered } from "../lib/api";
import { ms } from "../lib/util";

interface Ctx {
  convs: Conversation[];
  loading: boolean;
  error: string | null;
  retry: () => void;
  byId: (id?: string) => Conversation | undefined;
}
const C = createContext<Ctx>({ convs: [], loading: true, error: null, retry: () => {}, byId: () => undefined });
export const useConvs = () => useContext(C);

export function ConvProvider({ children }: { children: ReactNode }) {
  const { user, profile } = useApp();
  const [convs, setConvs] = useState<Conversation[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [nonce, setNonce] = useState(0);
  const delivered = useRef<Record<string, number>>({});
  const seen = useRef<Record<string, number>>({});
  const first = useRef(true);
  const uid = user?.uid;

  useEffect(() => {
    if (!uid) return;
    setLoading(true);
    setError(null);
    first.current = true;
    const timer = setTimeout(() => setLoading(false), 10000); // never spin forever
    const unsub = onSnapshot(
      query(collection(db, "conversations"), where("members", "array-contains", uid), limit(300)),
      (snap) => {
        clearTimeout(timer);
        const list = snap.docs.map((d) => ({ id: d.id, ...d.data({ serverTimestamps: "estimate" }) }) as Conversation);
        setConvs(list);
        setLoading(false);
        setError(null);
        for (const c of list) {
          const last = ms(c.lastMessageAt);
          // delivery receipt: this device has now received the latest message from someone else
          if (!snap.metadata.hasPendingWrites && c.lastMessage && c.lastMessage.senderId !== uid && last > (delivered.current[c.id] || 0) && last > ms(c.deliveredAt?.[uid])) {
            delivered.current[c.id] = last;
            markDelivered(c.id, uid);
          }
        }
        // in-app/browser notifications for new messages (never for the initial load)
        if (!first.current && "Notification" in window && Notification.permission === "granted" && document.hidden) {
          for (const c of list) {
            const last = ms(c.lastMessageAt);
            if (c.lastMessage && c.lastMessage.senderId !== uid && last > (seen.current[c.id] ?? 0) && !c.mutedBy?.includes(uid)) {
              const preview = profile?.privacy.notifyPreview !== false;
              new Notification(c.type === "group" ? c.name || "Group" : "New message", {
                body: preview ? c.lastMessage.text : "You have a new message",
                tag: c.id,
              });
            }
          }
        }
        first.current = false;
        for (const c of list) seen.current[c.id] = ms(c.lastMessageAt);
      },
      (e) => {
        clearTimeout(timer);
        setLoading(false);
        setError((e as { code?: string }).code === "permission-denied" ? "Permission denied. Publish firestore.rules and verify your e-mail." : (e as Error).message);
      }
    );
    return () => { clearTimeout(timer); unsub(); };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [uid, nonce]);

  const value = useMemo<Ctx>(
    () => ({ convs, loading, error, retry: () => setNonce((n) => n + 1), byId: (id) => convs.find((c) => c.id === id) }),
    [convs, loading, error]
  );
  return <C.Provider value={value}>{children}</C.Provider>;
}
