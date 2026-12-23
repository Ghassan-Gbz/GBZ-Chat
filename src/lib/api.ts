import {
  EmailAuthProvider,
  deleteUser,
  reauthenticateWithCredential,
  type User,
} from "firebase/auth";
import {
  Timestamp,
  addDoc,
  arrayRemove,
  arrayUnion,
  collection,
  deleteDoc,
  deleteField,
  doc,
  getDoc,
  getDocs,
  increment,
  limit,
  orderBy,
  query,
  serverTimestamp,
  setDoc,
  updateDoc,
  where,
  writeBatch,
} from "firebase/firestore";
import { db } from "../firebase";
import { DEFAULT_PRIVACY, type AppConfig, type Conversation, type Message, type Privacy, type UserProfile } from "../types";
import { directId, usernameError } from "./util";

/* ───────────── usernames & profile ───────────── */

export async function isUsernameFree(name: string): Promise<boolean> {
  const err = usernameError(name);
  if (err) throw new Error(err);
  const snap = await getDoc(doc(db, "usernames", name.toLowerCase()));
  return !snap.exists();
}

/** Atomically claims the username (usernames/{lower}) and creates users/{uid}. Uniqueness is enforced by the security rules. */
export async function createProfile(uid: string, username: string, displayName: string) {
  const lower = username.toLowerCase();
  const batch = writeBatch(db);
  batch.set(doc(db, "usernames", lower), { uid, createdAt: serverTimestamp() });
  batch.set(doc(db, "users", uid), {
    username,
    usernameLower: lower,
    displayName: displayName.trim().slice(0, 50) || username,
    bio: "",
    createdAt: serverTimestamp(),
    usernameChangedAt: Timestamp.fromMillis(0),
    status: "active",
    online: false,
    privacy: DEFAULT_PRIVACY,
  });
  await batch.commit();
}

export async function changeUsername(p: UserProfile, newName: string) {
  const lower = newName.toLowerCase();
  const batch = writeBatch(db);
  batch.delete(doc(db, "usernames", p.usernameLower));
  batch.set(doc(db, "usernames", lower), { uid: p.id, createdAt: serverTimestamp() });
  batch.update(doc(db, "users", p.id), { username: newName, usernameLower: lower, usernameChangedAt: serverTimestamp() });
  await batch.commit();
}

export async function saveProfile(p: UserProfile, displayName: string, bio: string) {
  const publicBio = p.privacy.showBio ? bio.slice(0, 200) : "";
  await setDoc(doc(db, "users", p.id, "private", "profile"), { bio: bio.slice(0, 200) }, { merge: true });
  await updateDoc(doc(db, "users", p.id), { displayName: displayName.trim().slice(0, 50) || p.username, bio: publicBio });
}

export async function getPrivateBio(uid: string): Promise<string> {
  const s = await getDoc(doc(db, "users", uid, "private", "profile"));
  return (s.data()?.bio as string) || "";
}

/** Privacy is enforced at the source: hidden data is simply never written. */
export async function savePrivacy(p: UserProfile, next: Privacy) {
  const upd: Record<string, unknown> = { privacy: next };
  if (!next.showLastSeen) upd.lastSeen = null;
  if (!next.showOnline) {
    upd.online = false;
    upd.onlineAt = null;
  }
  if (next.showBio !== p.privacy.showBio) {
    if (next.showBio) {
      upd.bio = (await getPrivateBio(p.id)) || p.bio;
    } else {
      if (p.bio) await setDoc(doc(db, "users", p.id, "private", "profile"), { bio: p.bio }, { merge: true });
      upd.bio = "";
    }
  }
  await updateDoc(doc(db, "users", p.id), upd);
}

export async function writePresence(p: UserProfile, online: boolean) {
  const upd: Record<string, unknown> = {};
  if (p.privacy.showOnline) {
    upd.online = online;
    upd.onlineAt = online ? serverTimestamp() : null;
  }
  if (p.privacy.showLastSeen) upd.lastSeen = serverTimestamp();
  if (Object.keys(upd).length) await updateDoc(doc(db, "users", p.id), upd);
}

export async function searchUsers(prefix: string, max = 8): Promise<UserProfile[]> {
  const q = prefix.replace(/^@/, "").toLowerCase();
  if (!q) return [];
  const snap = await getDocs(
    query(collection(db, "users"), where("usernameLower", ">=", q), where("usernameLower", "<", q + "\uf8ff"), limit(max))
  );
  return snap.docs.map((d) => ({ id: d.id, ...d.data() }) as UserProfile).filter((u) => u.status === "active");
}

export async function deleteAccount(user: User, password: string, p: UserProfile | null) {
  if (!user.email) throw new Error("No e-mail on this account");
  await reauthenticateWithCredential(user, EmailAuthProvider.credential(user.email, password));
  const batch = writeBatch(db);
  if (p) {
    batch.delete(doc(db, "usernames", p.usernameLower));
    batch.delete(doc(db, "users", user.uid));
  }
  batch.delete(doc(db, "users", user.uid, "private", "profile"));
  await batch.commit();
  await deleteUser(user);
}

/* ───────────── conversations ───────────── */

const baseConv = () => ({
  unread: {},
  typing: {},
  pinnedBy: [],
  mutedBy: [],
  archivedBy: [],
  deliveredAt: {},
  readAt: {},
  lastMessage: null,
  lastMessageAt: serverTimestamp(),
  createdAt: serverTimestamp(),
});

export async function openDirect(me: string, other: string): Promise<string> {
  const id = directId(me, other);
  const ref = doc(db, "conversations", id);
  const snap = await getDoc(ref);
  if (!snap.exists()) {
    await setDoc(ref, { type: "direct", members: [me, other].sort(), ...baseConv() });
  }
  return id;
}

export async function createGroup(me: string, name: string, description: string, members: string[], isPublic: boolean) {
  const ref = doc(collection(db, "conversations"));
  const all = Array.from(new Set([me, ...members])).slice(0, 100);
  await setDoc(ref, {
    type: "group",
    name: name.trim().slice(0, 60),
    description: description.trim().slice(0, 300),
    announcement: "",
    isPublic,
    permissions: { onlyAdminsSend: false },
    createdBy: me,
    admins: [me],
    members: all,
    ...baseConv(),
  });
  return ref.id;
}

export async function setFlag(cid: string, field: "pinnedBy" | "mutedBy" | "archivedBy", me: string, on: boolean) {
  await updateDoc(doc(db, "conversations", cid), { [field]: on ? arrayUnion(me) : arrayRemove(me) });
}

export async function sendMessage(
  conv: Conversation,
  me: string,
  text: string,
  replyTo: Message | null,
  msgId?: string
): Promise<string> {
  const msgRef = msgId ? doc(db, "conversations", conv.id, "messages", msgId) : doc(collection(db, "conversations", conv.id, "messages"));
  const batch = writeBatch(db);
  batch.set(msgRef, {
    senderId: me,
    text,
    createdAt: serverTimestamp(),
    replyTo: replyTo ? { id: replyTo.id, text: replyTo.text.slice(0, 120), senderId: replyTo.senderId } : null,
    reactions: {},
    deletedFor: [],
    deletedForAll: false,
  });
  const upd: Record<string, unknown> = {
    lastMessage: { text: text.slice(0, 140), senderId: me },
    lastMessageAt: serverTimestamp(),
    [`typing.${me}`]: 0,
  };
  conv.members.filter((m) => m !== me).forEach((m) => (upd[`unread.${m}`] = increment(1)));
  batch.update(doc(db, "conversations", conv.id), upd);
  await batch.commit();
  return msgRef.id;
}

export const setTyping = (cid: string, me: string) =>
  updateDoc(doc(db, "conversations", cid), { [`typing.${me}`]: Date.now() }).catch(() => {});

export const markRead = (cid: string, me: string, receipts: boolean) =>
  updateDoc(doc(db, "conversations", cid), {
    [`unread.${me}`]: 0,
    ...(receipts ? { [`readAt.${me}`]: serverTimestamp() } : {}),
  }).catch(() => {});

export const markDelivered = (cid: string, me: string) =>
  updateDoc(doc(db, "conversations", cid), { [`deliveredAt.${me}`]: serverTimestamp() }).catch(() => {});

export const editMessage = (cid: string, mid: string, text: string) =>
  updateDoc(doc(db, "conversations", cid, "messages", mid), { text, editedAt: serverTimestamp() });

export const deleteForMe = (cid: string, mid: string, me: string) =>
  updateDoc(doc(db, "conversations", cid, "messages", mid), { deletedFor: arrayUnion(me) });

export const deleteForEveryone = (cid: string, mid: string) =>
  updateDoc(doc(db, "conversations", cid, "messages", mid), { deletedForAll: true, text: "" });

export const react = (cid: string, mid: string, me: string, emoji: string | null) =>
  updateDoc(doc(db, "conversations", cid, "messages", mid), { [`reactions.${me}`]: emoji ?? deleteField() });

/* ───────────── groups ───────────── */

export const updateGroup = (cid: string, data: Record<string, unknown>) => updateDoc(doc(db, "conversations", cid), data);

export const addMembers = (cid: string, uids: string[]) => updateDoc(doc(db, "conversations", cid), { members: arrayUnion(...uids) });

export const removeMember = (cid: string, uid: string) =>
  updateDoc(doc(db, "conversations", cid), { members: arrayRemove(uid), admins: arrayRemove(uid) });

export const leaveGroup = (cid: string, me: string) => updateDoc(doc(db, "conversations", cid), { members: arrayRemove(me) });

export const setAdmin = (cid: string, uid: string, on: boolean) =>
  updateDoc(doc(db, "conversations", cid), { admins: on ? arrayUnion(uid) : arrayRemove(uid) });

export const requestJoin = (cid: string, me: string) =>
  setDoc(doc(db, "conversations", cid, "joinRequests", me), { userId: me, createdAt: serverTimestamp() });

export async function approveJoin(cid: string, uid: string) {
  await updateDoc(doc(db, "conversations", cid), { members: arrayUnion(uid) });
  await deleteDoc(doc(db, "conversations", cid, "joinRequests", uid));
}
export const rejectJoin = (cid: string, uid: string) => deleteDoc(doc(db, "conversations", cid, "joinRequests", uid));

/* ───────────── statuses ───────────── */

export async function postStatus(me: string, text: string, color: string, visibleTo: string[]) {
  await addDoc(collection(db, "statuses"), {
    authorId: me,
    text: text.slice(0, 700),
    color,
    createdAt: serverTimestamp(),
    expiresAt: Timestamp.fromMillis(Date.now() + 24 * 3600 * 1000),
    visibleTo: Array.from(new Set([me, ...visibleTo])).slice(0, 500),
    viewedBy: [],
  });
}
export const viewStatus = (id: string, me: string) => updateDoc(doc(db, "statuses", id), { viewedBy: arrayUnion(me) });
export const deleteStatus = (id: string) => deleteDoc(doc(db, "statuses", id));

/* ───────────── safety ───────────── */

export const blockUser = (me: string, other: string) =>
  setDoc(doc(db, "blocked_users", `${me}_${other}`), { blocker: me, blocked: other, createdAt: serverTimestamp() });
export const unblockUser = (me: string, other: string) => deleteDoc(doc(db, "blocked_users", `${me}_${other}`));

export const reportUser = (me: string, target: string, reason: string, conversationId?: string) =>
  addDoc(collection(db, "reports"), {
    reporterId: me,
    targetId: target,
    reason: reason.slice(0, 500),
    conversationId: conversationId || null,
    status: "open",
    createdAt: serverTimestamp(),
  });

/* ───────────── admin (every action is authorised server-side by the rules) ───────────── */

export async function audit(adminId: string, action: string, target: string, detail = "") {
  await addDoc(collection(db, "admin_audit_logs"), { adminId, action, target, detail, createdAt: serverTimestamp() });
}

export async function setUserStatus(adminId: string, uid: string, status: UserProfile["status"], reason: string) {
  await updateDoc(doc(db, "users", uid), { status, statusReason: reason });
  await audit(adminId, `user.${status}`, uid, reason);
}

export async function reviewReport(adminId: string, rid: string, status: "reviewed" | "dismissed" | "actioned", resolution: string) {
  await updateDoc(doc(db, "reports", rid), { status, resolution, reviewedBy: adminId });
  await audit(adminId, `report.${status}`, rid, resolution);
}

export async function saveConfig(adminId: string, cfg: AppConfig) {
  await setDoc(doc(db, "app_config", "public"), cfg);
  await audit(adminId, "config.update", "app_config/public", JSON.stringify(cfg.features));
}

export const latestUsers = async (n = 50) => {
  const s = await getDocs(query(collection(db, "users"), orderBy("createdAt", "desc"), limit(n)));
  return s.docs.map((d) => ({ id: d.id, ...d.data() }) as UserProfile);
};
