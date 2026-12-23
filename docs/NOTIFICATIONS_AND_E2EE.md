# Push notifications & end-to-end encryption

## Push notifications (FCM)

### What is implemented
- Flutter: Android 13+ `POST_NOTIFICATIONS` permission prompt, FCM token registration to `users/{uid}/private/fcm`, token-refresh handling, token removal on sign-out, tap → deep link to `ChatScreen` via `data.conversationId`, background handler registration.
- Web: browser notifications while the tab is open but hidden (honours the “message preview” privacy toggle and per-chat mute). This is **not** push.

### What is NOT possible on Spark without a server
Sending an FCM message requires an OAuth2 token minted from a **service-account private key**. That key must never be inside the APK or web bundle (anyone could extract it and impersonate your project). Firebase Spark cannot deploy Cloud Functions, so *no Firebase-hosted code can send pushes for free*. Nothing here fakes this.

### Recommended free architecture (not built, needs your decision)
```
client sends message ──► Firestore (conversations/…/messages)
client also writes ──► notifications/{id} {senderId, conversationId, toUids[], createdAt}   (flag app_config.features.pushRelay)
                         │ (relay reads with the Admin SDK; clients can't read this collection)
Relay (free tier: Cloudflare Workers cron/Queues, Oracle Cloud free VM, Fly.io, a home Raspberry Pi …)
   - holds the service-account JSON as a SECRET ENVIRONMENT VARIABLE (never in git / APK)
   - looks up users/{uid}/private/fcm.tokens
   - sends data+notification via FCM HTTP v1  { data: { conversationId }, notification: { title: "New message" } }
```
- **Privacy:** the relay should send a generic body (“New message”) unless the recipient enabled previews, and never needs message text if the sender's client sends only metadata.
- **Group messages:** `toUids` = group members minus the sender and muted members (≤99 tokens per call; use batch send).
- Alternative that needs no server: none. Polling/foreground service is possible but battery-hostile and not provided.

## End-to-end encryption — **NOT implemented**

The requirement is real E2EE using a recognised, maintained protocol (ideally MLS, RFC 9420). I did **not** implement it, because:
- there is no production-grade, maintained MLS (or Signal-protocol) library for Dart/Flutter that I could integrate **and test** in this environment;
- inventing or hand-assembling a protocol from primitives would be exactly the kind of “fake E2EE” the brief forbids.

Consequences, stated plainly:
- Messages are encrypted in transit (TLS) and at rest by Google, and protected from other users by security rules, but **the Firebase project owner (and Google) can read them**. Administrators of the *app* cannot read them through the app because the rules give them no access, but anyone with console/Admin-SDK access can.
- The UI shows “NOT end-to-end encrypted” in About, the login footer and Flutter Settings. Do not market the app as E2EE.

### Path to real E2EE (future work)
1. Choose a vetted library: `libsignal` (Signal protocol, Rust, via FFI/`flutter_rust_bridge`) or an MLS implementation (OpenMLS via FFI). Run its published test vectors in CI.
2. Key storage: private identity/pre-keys in Android Keystore-backed storage (`flutter_secure_storage` with `encryptedSharedPreferences`/StrongBox when available). Public pre-key bundles go to `users/{uid}/devices/{deviceId}` (readable by other users, writable by owner).
3. Message docs store `ciphertext`, `header`, `deviceId` instead of `text`; `lastMessage` preview becomes “New message”. Search, previews and edit/delete semantics must be redesigned around ciphertext.
4. Groups: MLS commits for add/remove; the rules must restrict who may write commits (admins) and the client must verify them.
5. Recovery & rotation: new device = new device keys, existing devices re-encrypt (or MLS Add); lost-all-devices means history is unrecoverable unless the user keeps an encrypted backup with a user-held recovery key (PBKDF2/Argon2-derived). Rotate signed pre-keys periodically; rotate MLS leaf keys on every epoch change.
6. Independent review before any E2EE claim.
