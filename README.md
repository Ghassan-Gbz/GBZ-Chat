# GBZ Chat

Private real-time messaging on **Firebase Spark (free)** — project `ghassan-messenger`, Android package `com.gbz.messenger`.
**Developed by Ghassan Bin Zia.**

This repository contains two clients that share one backend (Firebase Auth + Cloud Firestore + the same security rules):

| Folder | What it is | Verified here? |
|---|---|---|
| `src/` (React + Vite + Tailwind) | **Web client** – the most complete implementation | ✅ Type-checked and built (`npm run build`). Not yet exercised against your live Firebase project. |
| `flutter_app/` | **Flutter Android client** (Dart) | ⚠️ **Written but NOT compiled or run.** Flutter is not installed in the environment this was produced in. Build it with GitHub Actions (below) and expect to fix small compile errors. |
| `firestore.rules`, `firestore.indexes.json`, `firebase.json` | Security rules & indexes | ⚠️ Written carefully, **not run against the emulator**. Test before relying on them (see `docs/TESTING.md`). |

> No APK is included. None has been built or tested. The GitHub Actions workflow builds one for you.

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

## 3. Build the Android APK

### Option A – GitHub Actions (no local setup)
1. Push this repository to GitHub.
2. Actions → **Build GBZ Chat APK** → *Run workflow*.
3. Download the `gbz-chat-apk` artifact. (It is signed with the debug key — fine for sideloading; create a release keystore before publishing anywhere.)

### Option B – locally
```bash
cd flutter_app
bash tools/prepare_android.sh     # runs `flutter create`, sets package com.gbz.messenger, adds Google Services plugin, installs manifest
flutter pub get
flutter build apk --release       # build/app/outputs/flutter-apk/app-release.apk
```
`prepare_android.sh` patches Gradle with `sed`. If your Flutter version uses a different template it will tell you; add the two lines by hand:
`id("com.google.gms.google-services") version "4.4.2" apply false` in `android/settings.gradle(.kts)` and `id("com.google.gms.google-services")` in `android/app/build.gradle(.kts)`.

## 4. Feature status — honest matrix

| Feature | Web | Flutter | Notes |
|---|:-:|:-:|---|
| E-mail register / login / verify / reset / logout / persistent session | ✅ | ✅ | Firebase Auth |
| Account deletion with re-authentication | ✅ | ✅ | Messages already sent remain for the other party |
| Unique case-insensitive usernames, 30-day cooldown | ✅ | create only | Enforced by rules via `usernames/{lower}` |
| Profile, bio, initials avatar | ✅ | partial | |
| 1-to-1 realtime chat, timestamps | ✅ | ✅ | |
| Sent / delivered / read ticks | ✅ | ✅ | Receipt timestamps stored per conversation |
| Typing indicator, online / last seen | ✅ | ✅ | Hidden data is simply never written |
| Reply, reactions, edit ≤15 min, delete for me / everyone | ✅ | ✅ | |
| Unread counts, pin, mute, archive | ✅ | counts only | |
| Conversation search / message search | ✅ | conversations | Message search covers loaded messages only |
| Groups (admins, join requests, announcements, permissions, ≤100) | ✅ | ❌ not ported | Rules support groups for any client |
| Text statuses (24 h, audience, views, delete) | ✅ | ❌ not ported | |
| Block, report | ✅ | ❌ not ported | |
| Privacy toggles | ✅ | ✅ | |
| Owner/admin console, ban/suspend, reports, config, flags, audit log | ✅ | ❌ web only | |
| Dark default / light / accent colours | ✅ | ✅ | |
| FCM token registration, refresh, permission, deep link | n/a | ✅ code | |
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
