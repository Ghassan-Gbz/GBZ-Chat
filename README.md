# GBZ Chat

Private real-time messaging on **Firebase Spark (free)** — project `ghassan-messenger`, Android package `com.gbz.messenger`.
**Developed by Ghassan Bin Zia.**

This repository contains two clients that share one backend (Firebase Auth + Cloud Firestore + the same security rules):

| Folder | What it is | Verified here? |
|---|---|---|
| `src/` (React + Vite + Tailwind) | **Web client** – reference implementation | ✅ Type-checked and built (`npm run build`). Not yet exercised against your live Firebase project. |
| `flutter_app/` | **Flutter Android client** – full feature parity with the web client | ✅ Compiles, passes unit tests and packages into a **signed release APK** in GitHub Actions (artifact `gbz-chat-apk`). The APK has not yet been exercised on a physical device against your live Firebase project. |
| `firestore.rules`, `firestore.indexes.json`, `firebase.json` | Security rules & indexes | ⚠️ Written carefully, **not run against the emulator**. Test before relying on them (see `docs/TESTING.md`). |

The workflow **Build GBZ Chat APK** produces `gbz-chat-<version>.apk` (version read from `flutter_app/pubspec.yaml`, currently `1.1.0`, build `2`) plus `SHA256SUMS.txt` as a downloadable artifact on every run. Nothing is committed to the repo, so the source stays free of binaries.

---

## 1. One-time Firebase setup (all free, no card)

1. **Authentication → Sign-in method →** enable **Email/Password**.
2. **Firestore → Rules:** *copy your current rules somewhere safe first.* I could not read your existing rules from here. The new `firestore.rules` **denies every collection it does not list**, so if you already have other collections, merge them in. Then publish `firestore.rules`.
   - CLI alternative: `npm i -g firebase-tools && firebase login && firebase deploy --only firestore --project ghassan-messenger`
3. **Firestore → Indexes:** deploy `firestore.indexes.json` (same CLI command). Required by the Flutter chat list and the admin report queue. The web client sorts the chat list on the client and needs only the *reports* index.
4. **Create the public config document** (optional – defaults are built in): collection `app_config`, document `public`:
   `{ appName: "GBZ Chat", features: { groups: true, statuses: true, registrations: true, pushRelay: false } }`
5. **Make yourself the owner/admin** (this can only be done in the console – it is what makes admin access un-forgeable):
   Register in the app → copy your **UID** from Authentication → Users → Firestore → create collection `admins`, document ID = your UID, any field (e.g. `name: "Ghassan Bin Zia"`).
6. *(Optional)* Firestore → **TTL policy** on `statuses.expiresAt` so expired statuses are deleted automatically (free).
7. *(Web only)* If sign-in fails with an API-key error, your key is restricted to Android. Add a **Web app** in Project settings and put its config in `.env` as `VITE_FIREBASE_API_KEY`, `VITE_FIREBASE_APP_ID`, … (see `src/firebase.ts`). Also add your hosting domain to Authentication → Settings → Authorized domains.

## 2. Run the web client

```bash
npm install
npm run dev        # development
npm run build      # produces dist/index.html (single file)
```
Host `dist/index.html` anywhere (Firebase Hosting is also free on Spark).

**Secret admin area:** Settings → tap the version line 7 times → Owner console. Non-admins see “Page not found”. Real authorisation is enforced by Firestore rules (`/admins/{uid}`), not by the hidden gesture.

### Becoming the owner (one-time bootstrap from the Firebase console)

Nobody is an administrator until a document exists at `admins/{your-uid}`. Clients can never create it — that is exactly what makes the console safe — so the first owner is created by hand:

1. Sign in to the app once, then Settings → tap the version line **7 times**.
2. You will see “Page not found” → tap **Owner setup**. It shows your user id with a copy button.
3. In the Firebase console → **Firestore Database → Start collection** `admins` → **Document ID** = the id you copied.
4. Give the document any field, e.g. `role` (string) = `owner`.
5. Back in the app tap **Re-check access** (or reopen the console) → all five tabs appear: Overview, Users, Reports, App settings, Audit log.

Publish `firestore.rules` first, otherwise the console stays locked even with the document in place. To revoke someone's access, delete their `admins/{uid}` document.

## 3. Build the Android APK

### Option A – GitHub Actions (no local setup, recommended)
1. Push this repository to GitHub.
2. **Actions → Build GBZ Chat APK → Run workflow** (optionally override the version name), or just push to `main` — the workflow runs on its own.
3. Wait ~5 minutes, open the run, and download the **`gbz-chat-apk`** artifact: `gbz-chat-1.1.0.apk` + `SHA256SUMS.txt`.
4. Sideload it: `adb install -r gbz-chat-1.1.0.apk`.

The run does more than package: `flutter analyze` must report no compile errors, the unit tests in `flutter_app/test/` must pass, and the APK is then version-stamped and checksummed.

**Release signing (optional).** Without secrets the APK is signed with Flutter's debug key — fine for sideloading, not for Play Store. Add these repository secrets and the workflow re-signs with your own keystore:

| Secret | Value |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | `base64 -w0 release.jks` |
| `ANDROID_KEYSTORE_PASSWORD` | store password |
| `ANDROID_KEY_ALIAS` | key alias |
| `ANDROID_KEY_PASSWORD` | key password |

Keep the keystore file itself out of the repository.

### Option B – locally
```bash
cd flutter_app
bash tools/prepare_android.sh     # runs `flutter create`, sets package com.gbz.messenger, adds Google Services plugin, installs manifest
flutter pub get
flutter build apk --release       # build/app/outputs/flutter-apk/app-release.apk
```
`prepare_android.sh` generates the Android project for **your** Flutter version in a temp directory and copies it in, so the repository never carries Gradle files that rot. It then rewrites the application id to `com.gbz.messenger`, raises `minSdk` to at least 23, applies the Google Services plugin and installs the manifest plus `MainActivity`. Nothing is patched blindly: every step prints what it changed and the script exits non-zero if a check fails.

## 4. Feature status — honest matrix

| Feature | Web | Flutter | Notes |
|---|:-:|:-:|---|
| E-mail register / login / verify / reset / logout / persistent session | ✅ | ✅ | Firebase Auth |
| Account deletion with re-authentication | ✅ | ✅ | Messages already sent remain for the other party |
| Unique case-insensitive usernames, 30-day cooldown | ✅ | ✅ | Enforced by rules via `usernames/{lower}`; the cooldown is enforced server-side |
| Profile, bio, initials avatar | ✅ | ✅ | Bio is kept in private storage when hidden |
| 1-to-1 realtime chat, timestamps | ✅ | ✅ | |
| Sent / delivered / read ticks | ✅ | ✅ | Receipt timestamps stored per conversation |
| Typing indicator, online / last seen | ✅ | ✅ | Hidden data is simply never written |
| Reply, reactions, edit ≤15 min, delete for me / everyone | ✅ | ✅ | |
| Unread counts, pin, mute, archive | ✅ | ✅ | Long-press the “⋮” menu in the chat list |
| Conversation search / message search | ✅ | ✅ | Message search covers loaded messages only |
| Groups (admins, join requests, announcements, permissions, ≤100) | ✅ | ✅ | Create, discover, request/approve, promote, remove, leave |
| Text statuses (24 h, audience, views, delete) | ✅ | ✅ | Composer with colour + audience, full-screen viewer, view counts |
| Block, report | ✅ | ✅ | Blocking is enforced by the message rules, not just hidden |
| Privacy toggles | ✅ | ✅ | Hidden presence/bio is never written |
| Owner/admin console, ban/suspend, reports, config, flags, audit log | ✅ | ✅ | Settings → tap the version line 7×; real gate is `/admins/{uid}` |
| Dark default / light / accent colours | ✅ | ✅ | |
| FCM token registration, refresh, permission, deep link | n/a | ✅ code | Deep link opens the conversation |
| Unit-tested pure helpers & model parsing | n/a | ✅ | `flutter test` runs in CI |
| **Background push delivery** | ❌ | ❌ | Needs an external relay — `docs/NOTIFICATIONS_AND_E2EE.md` |
| **End-to-end encryption** | ❌ | ❌ | **Not implemented.** `docs/NOTIFICATIONS_AND_E2EE.md` |
| Photos / video / voice / file messages & statuses | ❌ | ❌ | Need Firebase Storage (Blaze) |

The app never claims to be end-to-end encrypted. The About screen says so explicitly.

## 5. Documentation
- `docs/DATABASE.md` – schema, fields, indexes, pagination, quotas, account deletion, rules migration
- `docs/NOTIFICATIONS_AND_E2EE.md` – push architecture and E2EE plan
- `docs/KNOWN_LIMITATIONS.md` – everything that does not work or is weak
- `docs/TESTING.md` – manual test plan and rules testing

*Developed by Ghassan Bin Zia.*
