import { useEffect, useReducer } from "react";
import { doc, onSnapshot } from "firebase/firestore";
import { db } from "../firebase";
import { DEFAULT_PRIVACY, type UserProfile } from "../types";

interface Entry { data: UserProfile | null | undefined; subs: Set<() => void>; unsub?: () => void }
const store = new Map<string, Entry>();

/** Shared, ref-counted live subscription to users/{uid}. undefined = loading, null = missing/denied. */
export function useUser(uid?: string | null): UserProfile | null | undefined {
  const [, force] = useReducer((x: number) => x + 1, 0);
  useEffect(() => {
    if (!uid) return;
    let e = store.get(uid);
    if (!e) {
      const entry: Entry = { data: undefined, subs: new Set() };
      e = entry;
      store.set(uid, entry);
      entry.unsub = onSnapshot(
        doc(db, "users", uid),
        (s) => {
          entry.data = s.exists() ? ({ id: s.id, ...s.data(), privacy: { ...DEFAULT_PRIVACY, ...(s.data().privacy || {}) } } as UserProfile) : null;
          entry.subs.forEach((f) => f());
        },
        () => { entry.data = null; entry.subs.forEach((f) => f()); }
      );
    }
    e.subs.add(force);
    force();
    const entry = e;
    return () => {
      entry.subs.delete(force);
      if (entry.subs.size === 0) {
        entry.unsub?.();
        if (store.get(uid) === entry) store.delete(uid);
      }
    };
  }, [uid]);
  return uid ? store.get(uid)?.data : null;
}
