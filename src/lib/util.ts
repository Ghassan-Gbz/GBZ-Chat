import type { Conversation, TS, UserProfile } from "../types";

export const ACCENTS: Record<string, string> = {
  Violet: "#7c5cff",
  Emerald: "#10b981",
  Sky: "#0ea5e9",
  Rose: "#f43f5e",
  Amber: "#d97706",
};

export const STATUS_COLORS = ["#7c5cff", "#0ea5e9", "#10b981", "#f43f5e", "#d97706", "#334155"];

export const ms = (t: TS | { toMillis: () => number } | undefined): number =>
  t && typeof (t as { toMillis?: unknown }).toMillis === "function" ? (t as { toMillis: () => number }).toMillis() : 0;

export const USERNAME_RE = /^[A-Za-z][A-Za-z0-9_]{2,29}$/;
export function usernameError(u: string): string | null {
  if (u.length < 3) return "At least 3 characters";
  if (u.length > 30) return "At most 30 characters";
  if (!/^[A-Za-z]/.test(u)) return "Must start with a letter";
  if (!/^[A-Za-z0-9_]+$/.test(u)) return "Letters, numbers and underscores only";
  return null;
}

export const directId = (a: string, b: string) => [a, b].sort().join("_");

export function initials(name?: string) {
  const parts = (name || "?").trim().split(/\s+/).slice(0, 2);
  return parts.map((p) => p[0]?.toUpperCase() ?? "").join("") || "?";
}

export function hue(seed: string) {
  let h = 0;
  for (let i = 0; i < seed.length; i++) h = (h * 31 + seed.charCodeAt(i)) % 360;
  return h;
}

export function timeShort(t: number) {
  if (!t) return "";
  const d = new Date(t);
  const now = new Date();
  const sameDay = d.toDateString() === now.toDateString();
  if (sameDay) return d.toLocaleTimeString([], { hour: "2-digit", minute: "2-digit" });
  const diff = (now.getTime() - t) / 86400000;
  if (diff < 7) return d.toLocaleDateString([], { weekday: "short" });
  return d.toLocaleDateString([], { day: "2-digit", month: "short" });
}

export function dayLabel(t: number) {
  const d = new Date(t);
  const now = new Date();
  if (d.toDateString() === now.toDateString()) return "Today";
  const y = new Date(now.getTime() - 86400000);
  if (d.toDateString() === y.toDateString()) return "Yesterday";
  return d.toLocaleDateString([], { weekday: "long", day: "numeric", month: "long" });
}

export function clock(t: number) {
  return t ? new Date(t).toLocaleTimeString([], { hour: "2-digit", minute: "2-digit" }) : "";
}

export function lastSeenText(u: UserProfile | null | undefined): string {
  if (!u) return "";
  const online = isOnline(u);
  if (online) return "online";
  const ls = ms(u.lastSeen);
  if (u.privacy?.showLastSeen === false || !ls) return "";
  return "last seen " + timeShort(ls).toLowerCase();
}

export function isOnline(u: UserProfile | null | undefined): boolean {
  if (!u || !u.online) return false;
  return Date.now() - ms(u.onlineAt) < 5 * 60 * 1000;
}

export function remainingCooldown(changedAt: TS): number {
  const end = ms(changedAt) + 30 * 86400000;
  return Math.max(0, end - Date.now());
}

export function formatDuration(msLeft: number) {
  const d = Math.floor(msLeft / 86400000);
  const h = Math.floor((msLeft % 86400000) / 3600000);
  const m = Math.floor((msLeft % 3600000) / 60000);
  if (d > 0) return `${d}d ${h}h`;
  if (h > 0) return `${h}h ${m}m`;
  return `${m}m`;
}

export function convTitle(c: Conversation, me: string, other?: UserProfile | null) {
  if (c.type === "group") return c.name || "Group";
  return other?.displayName || (other ? "@" + other.username : c.members.find((m) => m !== me) ? "…" : "Chat");
}

export function friendlyError(e: unknown): string {
  const code = (e as { code?: string })?.code || "";
  const map: Record<string, string> = {
    "auth/invalid-credential": "Wrong e-mail or password.",
    "auth/wrong-password": "Wrong password.",
    "auth/user-not-found": "No account with that e-mail.",
    "auth/email-already-in-use": "That e-mail is already registered.",
    "auth/weak-password": "Password must be at least 6 characters.",
    "auth/invalid-email": "That e-mail address looks invalid.",
    "auth/too-many-requests": "Too many attempts. Please wait a moment and retry.",
    "auth/network-request-failed": "Network error. Check your connection.",
    "auth/requires-recent-login": "Please re-enter your password to continue.",
    "auth/operation-not-allowed": "E-mail/password sign-in is not enabled in the Firebase console.",
    "auth/api-key-not-valid.-please-pass-a-valid-api-key.": "API key rejected. Register a web app in Firebase and set VITE_FIREBASE_* values.",
    "permission-denied": "Not allowed by security rules. (Have the rules from firestore.rules been published? Is your e-mail verified?)",
    unavailable: "You appear to be offline. Changes will sync when you reconnect.",
    "failed-precondition": "This query needs a Firestore index or a different setup.",
    "resource-exhausted": "Firebase free-plan quota reached for today. Try again later.",
  };
  return map[code] || (e as Error)?.message || "Something went wrong.";
}
