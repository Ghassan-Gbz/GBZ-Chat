# Known limitations (read before launching)

## Not built / not working
1. **No end-to-end encryption.** See `NOTIFICATIONS_AND_E2EE.md`.
2. **No background push delivery** — token registration only; needs an external relay holding service-account credentials.
3. **No images, video, audio, files, voice notes, photo statuses** — Firebase Storage requires Blaze. Free alternatives (Cloudflare R2 free tier, Supabase Storage free tier, self-hosted) need an upload-authorisation backend; not included. Don't put media in Firestore (1 MiB doc limit, quota burn).
4. **Flutter is at parity with the web client but is tested by CI, not on a device.** `flutter analyze`, `flutter test` and `flutter build apk --release` run on every build and the APK is produced, but nobody has yet clicked through the app on a phone against the live Firebase project. Expect UI polish issues, not missing features.
5. **The Firestore rules have never been executed** against the emulator (`docs/TESTING.md` has the test plan). Every write the app performs was written against the rules by hand, so a mismatch would show up as "permission denied", not as silent corruption.
6. Communities (beyond groups) are not implemented; the “Groups” tab covers groups only.
7. No admin “change app name in the native launcher”: the app name is a remote config value shown in the UI/title, the Android label is compiled in.

## Weaknesses of the free/serverless design
- **Rules cannot validate everything.** A group member can tamper with `unread`/`lastMessage` counters of others; any member can overwrite another member's reaction key (rules check only the field, not the key). Cosmetic, not confidential.
- **Username search enumerates users** (prefix query on `users`). Any verified user can read public profiles. E-mail addresses are never stored there.
- **Block** prevents new messages in direct chats; it does not hide profiles or group messages.
- **Suspension/ban** blocks writes (rules read `users/{uid}.status`) but a banned user can still read what they already have access to; sign-in itself is not disabled (needs the Admin SDK). Disable the Auth account in the console for a hard ban.
- **“Registrations” flag is client-side.** The hard lock is disabling sign-up in Firebase Auth settings.
- **Delivered/read ticks in groups** show the state only when *all* other members have received/read.
- **Message search** is limited to loaded messages (Firestore has no full-text search).
- **Expired statuses** are hidden by clients immediately but only deleted if you enable the TTL policy.
- **Account deletion** leaves previously sent messages, report records and group member entries (see `DATABASE.md`).
- **Presence heartbeats** are quota-sensitive; very active communities will outgrow Spark quotas (20k writes/day).
- `email_verified` is checked from the ID token; after verifying, the token refreshes within seconds (the app forces a refresh).
- Web client uses the Android app id with the Web SDK; Auth/Firestore work, but register a Web app for analytics/messaging features.
- Release APK is debug-signed unless you add the four `ANDROID_KEYSTORE_*` repository secrets (see README).
- The Android launcher label is compiled in; the admin "app name" setting only changes in-app text.
