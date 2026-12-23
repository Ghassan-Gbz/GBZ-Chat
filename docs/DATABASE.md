# Database design (Cloud Firestore)

Project `ghassan-messenger`. Rules: `/firestore.rules`. Indexes: `/firestore.indexes.json`.

## Migrating from your existing rules
I cannot read your project's current rules from this environment. Before publishing:
1. Firebase console → Firestore → Rules → copy the current text into a safe place.
2. The new rules end with `match /{document=**} { allow read, write: if false; }`. Any collection **not** listed here becomes inaccessible to clients. If you have existing collections you still need, add `match` blocks for them.
3. No existing documents are modified or deleted by deploying rules. The app only creates new documents.

## Collections

### `users/{uid}` — public profile (readable by verified users; **no e-mail is ever stored**)
| Field | Type | Notes |
|---|---|---|
| username / usernameLower | string | 3–30, `^[A-Za-z][A-Za-z0-9_]*$` |
| displayName, bio | string | ≤50 / ≤200 (bio is `""` when “show bio” is off) |
| createdAt | timestamp | = server time on create |
| usernameChangedAt | timestamp | epoch 0 initially; rule requires > 30 days since last change |
| status, statusReason | string | `active|suspended|banned`; only admins can change |
| online, onlineAt, lastSeen | bool / timestamp | written only if the privacy flag allows |
| privacy | map | showOnline, showLastSeen, readReceipts, showBio, notifyPreview |

`users/{uid}/private/{doc}` — owner only: `profile` (private bio), `fcm` (`tokens[]`).

### `usernames/{lowercaseName}` — uniqueness index
`{uid, createdAt}`. Create is allowed only if the doc does not exist **and** the same batch sets `users/{uid}.usernameLower` to that name (`getAfter`). Existing docs can never be overwritten, so two users can never hold the same name — enforced server-side. Not listable.

### `conversations/{id}` — direct **and** group chats
Direct id = `smallerUid_largerUid`. Group id = auto id.
| Field | Notes |
|---|---|
| type | `direct|group` |
| members[] | ≤100; only members can read messages |
| admins[], createdBy, name, description, announcement, isPublic, permissions.onlyAdminsSend | groups only |
| lastMessage {text, senderId}, lastMessageAt | preview for the chat list |
| unread{uid:n}, typing{uid:ms}, deliveredAt{uid:ts}, readAt{uid:ts} | receipts without per-message writes |
| pinnedBy[], mutedBy[], archivedBy[] | per-user flags |

Rules: members may only touch preview/flags/counters; group admins may edit group fields; a member may remove only themselves.
`conversations/{id}/messages/{mid}`: `senderId, text(≤4000), createdAt, replyTo, reactions{uid:emoji}, editedAt, deletedFor[], deletedForAll`. Messages are never hard-deleted; edit window (15 min) and sender checks are in the rules. Blocked senders and non-admins in announcement-only groups are rejected by the rules.
`conversations/{id}/joinRequests/{uid}` — public-group join requests (self-create; admins approve/reject).

> *Why groups live in `conversations` instead of a separate `groups` collection:* one query, one rule set and one message path for both chat types. (A deliberate improvement over the suggested layout.)

### `statuses/{id}` — 24 h text statuses
`authorId, text, color, createdAt, expiresAt (≈+24 h, rule-checked), visibleTo[] (≤500, computed at post time from the chosen audience), viewedBy[]`. Readers can only append themselves to `viewedBy`. Use a TTL policy on `expiresAt` for automatic cleanup.

### `blocked_users/{blocker_blocked}` — `{blocker, blocked, createdAt}`; readable only by the blocker; used by message rules.
### `reports/{id}` — `{reporterId, targetId, reason≤500, conversationId?, status, createdAt, resolution?, reviewedBy?}`; create by users, read/update by admins.
### `notifications/{id}` — optional push-relay queue (create only by clients; never readable by clients).
### `admins/{uid}` — written only from the console/Admin SDK. A user can only `get` their own doc. **This is the single source of admin authority.**
### `app_config/public` — `{appName, features{groups,statuses,registrations,pushRelay}, announcement}`; public read, admin write.
### `admin_audit_logs/{id}` — `{adminId, action, target, detail, createdAt}`; admin read, append-only.

Admins have **no** read rule on `conversations` or `messages`.

## Indexes
See `firestore.indexes.json`: `conversations(members ARRAY, lastMessageAt DESC)` (Flutter chat list), `conversations(isPublic, lastMessageAt)`, `reports(status, createdAt DESC)`. Single-field indexes are automatic.

## Pagination & quota protection (Spark: 50k reads / 20k writes / 20k deletes per day)
- Messages: newest 40, “Load older” raises the limit by 40.
- Chat list: ≤300 (web) / 50 (Flutter) conversations; admin lists ≤50.
- Presence: heartbeat every **4 min only while the tab is visible**; hidden fields are never written. Each active user costs ≈360 writes/day if they keep the app open all day → ~50 always-open users would exhaust the write quota.
- Sending a message = 2 writes (message + conversation); receipts add ≈1 write per delivery/read event.
- Offline persistence (IndexedDB on web, default on Android) reduces repeat reads.
- Aggregates (admin stats) use `count()` queries (1 read per 1,000 docs).
- If a quota is exhausted the app shows “Firebase free-plan quota reached”.

## Account deletion
Deletes `users/{uid}`, `users/{uid}/private/*` (profile doc), `usernames/{name}` and the Auth user (after password re-authentication). **Not** deleted: messages already sent (they belong to the other participants' conversation), statuses (expire/TTL), reports, memberships in group member arrays. A server-side cleanup job needs Cloud Functions (paid) or an external worker.
