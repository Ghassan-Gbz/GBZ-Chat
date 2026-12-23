# Testing instructions

Nothing in this repo has been tested against live Firebase by the author of this code generation run. Work through this checklist and tick it off yourself.

## 0. Rules (do this first)
```bash
npm i -g firebase-tools
firebase emulators:start --only firestore,auth      # needs Java 11+
```
Write a few `@firebase/rules-unit-testing` cases (or use the emulator UI Rules Playground) for the critical paths:
- [ ] user A cannot create `usernames/bob` if `users/A.usernameLower != "bob"`
- [ ] second user cannot create an already-existing `usernames/x`
- [ ] user cannot change username within 30 days (set `usernameChangedAt` to now−10 d)
- [ ] non-member cannot read `conversations/{id}/messages`
- [ ] member cannot set `senderId` to someone else
- [ ] non-sender cannot edit; sender cannot edit after 15 min
- [ ] blocked user cannot create a message in a direct chat
- [ ] non-admin cannot write `users/{other}.status`, `app_config`, `admin_audit_logs`; cannot read `admins/{other}`
- [ ] admin cannot read any `conversations/*/messages`
- [ ] user with `status: "banned"` cannot create messages
- [ ] unverified e-mail cannot create messages / statuses

## 1. Web client
```bash
npm install && npm run dev
```
- [ ] Register → verification mail arrives → verify → app unlocks automatically
- [ ] Username taken message shows for a duplicate (also via two browsers racing)
- [ ] Two accounts (two browsers): start chat by @username; messages appear live; ticks go ✓ → ✓✓ → blue
- [ ] Typing indicator, online/last-seen; switch them off in Privacy and check the other side shows nothing
- [ ] Reply, reaction, edit (and edit button vanishes after 15 min), delete for me, delete for everyone
- [ ] Disconnect network (DevTools → Offline): banner appears, message queues, sends on reconnect, **no duplicate**
- [ ] Mute / pin / archive; unread badges clear on open
- [ ] Group: create, add member, promote admin, remove member, announcement-only mode, public discover + join request → approve
- [ ] Status: post, appears for contact, view count increments, delete
- [ ] Block (messages rejected), report (appears in admin Reports)
- [ ] Admin: create `admins/{uid}`, tap version 7×, suspend a user → that user sees “Account suspended”; audit log entry exists
- [ ] Account deletion with wrong then right password; username becomes available again

## 2. Flutter / Android
- [ ] GitHub Actions build is green; install the APK on a **real device**
- [ ] Android 13+: notification permission prompt appears; token document appears at `users/{uid}/private/fcm`
- [ ] Sign-in persists after killing the app; back button navigates correctly
- [ ] Repeat the chat checks above between the APK and the web client (cross-client interoperability)
- [ ] Send a test push from the Firebase console (Messaging → “Send test message” with the token) and tap it: the conversation opens if `conversationId` data is set

## 3. Performance sanity
- [ ] Open a conversation with 500+ messages: only 40 load initially; “Load older” works
- [ ] Watch the Firebase console → Usage for reads/writes while two users chat for 5 minutes
