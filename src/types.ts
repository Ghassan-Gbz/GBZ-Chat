import type { Timestamp } from "firebase/firestore";

export type TS = Timestamp | null | undefined;

export interface Privacy {
  showOnline: boolean;
  showLastSeen: boolean;
  readReceipts: boolean;
  showBio: boolean;
  notifyPreview: boolean;
}

export interface UserProfile {
  id: string;
  username: string;
  usernameLower: string;
  displayName: string;
  bio: string;
  createdAt?: TS;
  usernameChangedAt?: TS;
  status: "active" | "suspended" | "banned";
  statusReason?: string;
  online?: boolean;
  onlineAt?: TS;
  lastSeen?: TS;
  privacy: Privacy;
}

export interface Conversation {
  id: string;
  type: "direct" | "group";
  members: string[];
  admins?: string[];
  name?: string;
  description?: string;
  announcement?: string;
  isPublic?: boolean;
  permissions?: { onlyAdminsSend: boolean };
  createdBy?: string;
  createdAt?: TS;
  lastMessage?: { text: string; senderId: string } | null;
  lastMessageAt?: TS;
  unread?: Record<string, number>;
  typing?: Record<string, number>;
  pinnedBy?: string[];
  mutedBy?: string[];
  archivedBy?: string[];
  deliveredAt?: Record<string, TS>;
  readAt?: Record<string, TS>;
}

export interface Message {
  id: string;
  senderId: string;
  text: string;
  createdAt?: TS;
  replyTo?: { id: string; text: string; senderId: string } | null;
  reactions?: Record<string, string>;
  editedAt?: TS;
  deletedFor?: string[];
  deletedForAll?: boolean;
  pending?: boolean;
}

export interface StatusDoc {
  id: string;
  authorId: string;
  text: string;
  color: string;
  createdAt?: TS;
  expiresAt: Timestamp;
  visibleTo: string[];
  viewedBy: string[];
}

export interface AppConfig {
  appName: string;
  features: { groups: boolean; statuses: boolean; registrations: boolean; pushRelay: boolean };
  announcement?: string;
}

export const DEFAULT_PRIVACY: Privacy = {
  showOnline: true,
  showLastSeen: true,
  readReceipts: true,
  showBio: true,
  notifyPreview: true,
};

export const DEFAULT_CONFIG: AppConfig = {
  appName: "GBZ Chat",
  features: { groups: true, statuses: true, registrations: true, pushRelay: false },
};
