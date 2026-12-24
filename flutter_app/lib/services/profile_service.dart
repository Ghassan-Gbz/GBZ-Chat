import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../core/format.dart';
import '../models/models.dart';

/// Profile, username and privacy writes. Uniqueness of usernames and the 30-day
/// cooldown are enforced by /firestore.rules - this client only prepares writes
/// the rules can verify.
class ProfileService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  static const Map<String, dynamic> defaultPrivacy = <String, dynamic>{
    'showOnline': true,
    'showLastSeen': true,
    'readReceipts': true,
    'showBio': true,
    'notifyPreview': true,
  };

  static Future<bool> usernameFree(String username) async {
    final err = usernameError(username);
    if (err != null) throw StateError(err);
    final snap = await _db.doc('usernames/${username.toLowerCase()}').get();
    return !snap.exists;
  }

  /// Atomically claims `usernames/{lower}` and creates `users/{uid}`.
  /// The rules require the same batch to set users/{uid}.usernameLower, which is
  /// what makes usernames genuinely unique rather than merely checked.
  static Future<void> createProfile(String uid, String username, String displayName) async {
    final lower = username.toLowerCase();
    final name = displayName.trim();
    final batch = _db.batch();
    batch.set(_db.doc('usernames/$lower'), <String, dynamic>{
      'uid': uid,
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.set(_db.doc('users/$uid'), <String, dynamic>{
      'username': username,
      'usernameLower': lower,
      'displayName': name.isEmpty ? username : shorten(name, 50),
      'bio': '',
      'createdAt': FieldValue.serverTimestamp(),
      'usernameChangedAt': Timestamp.fromMillisecondsSinceEpoch(0),
      'status': 'active',
      'online': false,
      'privacy': defaultPrivacy,
    });
    await batch.commit();
  }

  static final Map<String, Stream<DocumentSnapshot<Map<String, dynamic>>>> _watchCache =
      <String, Stream<DocumentSnapshot<Map<String, dynamic>>>>{};

  static Stream<DocumentSnapshot<Map<String, dynamic>>> watch(String uid) =>
      _db.doc('users/$uid').snapshots();

  /// Same listener reused across rebuilds - a stream that is re-created on every
  /// build would resubscribe (and flicker) constantly.
  static Stream<DocumentSnapshot<Map<String, dynamic>>> watchCached(String uid) =>
      _watchCache.putIfAbsent(uid, () => watch(uid));

  static Future<Profile?> fetch(String uid) async {
    try {
      final snap = await _db.doc('users/$uid').get();
      if (!snap.exists) return null;
      return Profile.fromMap(snap.id, snap.data() ?? <String, dynamic>{});
    } catch (_) {
      return null;
    }
  }

  static Future<List<Profile>> fetchAll(List<String> uids) async {
    if (uids.isEmpty) return <Profile>[];
    final results = await Future.wait(uids.map(fetch));
    return results.whereType<Profile>().toList(growable: false);
  }

  /// Prefix search on the lowercase username index. Needs a verified e-mail
  /// because `users` is only listable by verified accounts (see rules).
  static Future<List<Profile>> search(String prefix, {int max = 10}) async {
    final q = prefix.replaceFirst('@', '').trim().toLowerCase();
    if (q.isEmpty) return <Profile>[];
    final snap = await _db
        .collection('users')
        .where('usernameLower', isGreaterThanOrEqualTo: q)
        .where('usernameLower', isLessThan: '$q\uf8ff')
        .limit(max)
        .get();
    final out = <Profile>[];
    for (final d in snap.docs) {
      final p = Profile.fromMap(d.id, d.data());
      if (p.isActive) out.add(p);
    }
    return out;
  }

  static Future<String> privateBio(String uid) async {
    try {
      final s = await _db.doc('users/$uid/private/profile').get();
      return asStr(s.data()?['bio']);
    } catch (_) {
      return '';
    }
  }

  /// The public bio is what everyone can read; the real bio is mirrored into
  /// `users/{uid}/private/profile` first so hiding it later loses nothing.
  static Future<void> saveProfile(Profile p, String displayName, String bio) async {
    final name = displayName.trim();
    final cleanBio = shorten(bio.trim(), 200);
    await _db.doc('users/${p.id}/private/profile').set(
          <String, dynamic>{'bio': cleanBio},
          SetOptions(merge: true),
        );
    await _db.doc('users/${p.id}').update(<String, dynamic>{
      'displayName': name.isEmpty ? p.username : shorten(name, 50),
      'bio': p.privacy.showBio ? cleanBio : '',
    });
  }

  /// Privacy is enforced at the source: hidden presence data is simply never
  /// written, so nobody can read what was never stored.
  static Future<void> savePrivacy(Profile p, Privacy next) async {
    final upd = <String, dynamic>{'privacy': next.toMap()};
    if (!next.showLastSeen) upd['lastSeen'] = null;
    if (!next.showOnline) {
      upd['online'] = false;
      upd['onlineAt'] = null;
    }
    if (next.showBio != p.privacy.showBio) {
      if (next.showBio) {
        final priv = await privateBio(p.id);
        upd['bio'] = priv.isNotEmpty ? priv : p.bio;
      } else {
        if (p.bio.isNotEmpty) {
          await _db.doc('users/${p.id}/private/profile').set(
                <String, dynamic>{'bio': p.bio},
                SetOptions(merge: true),
              );
        }
        upd['bio'] = '';
      }
    }
    await _db.doc('users/${p.id}').update(upd);
  }

  static Future<void> writePresence(Profile p, bool online) async {
    final upd = <String, dynamic>{};
    if (p.privacy.showOnline) {
      upd['online'] = online;
      upd['onlineAt'] = online ? FieldValue.serverTimestamp() : null;
    }
    if (p.privacy.showLastSeen) upd['lastSeen'] = FieldValue.serverTimestamp();
    if (upd.isNotEmpty) await _db.doc('users/${p.id}').update(upd);
  }

  /// Frees the old username document and claims the new one in one batch. The
  /// rules reject this unless 30 days have passed and usernameChangedAt is the
  /// server timestamp, so the cooldown cannot be bypassed by a modified client.
  static Future<void> changeUsername(Profile p, String newName) async {
    final lower = newName.toLowerCase();
    final batch = _db.batch();
    batch.delete(_db.doc('usernames/${p.usernameLower}'));
    batch.set(_db.doc('usernames/$lower'), <String, dynamic>{
      'uid': p.id,
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.update(_db.doc('users/${p.id}'), <String, dynamic>{
      'username': newName,
      'usernameLower': lower,
      'usernameChangedAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();
  }

  /// Re-authenticate, free the username, delete the profile, then the auth user.
  /// Messages already sent stay for the other participants (nothing cascades).
  static Future<void> deleteAccount(String password, Profile? p) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw StateError('Not signed in');
    final email = user.email;
    if (email == null || email.isEmpty) throw StateError('No e-mail on this account');
    await user.reauthenticateWithCredential(
      EmailAuthProvider.credential(email: email, password: password),
    );
    final batch = _db.batch();
    batch.delete(_db.doc('users/${user.uid}/private/profile'));
    batch.delete(_db.doc('users/${user.uid}/private/fcm'));
    batch.delete(_db.doc('users/${user.uid}'));
    if (p != null && p.usernameLower.isNotEmpty) {
      batch.delete(_db.doc('usernames/${p.usernameLower}'));
    }
    await batch.commit();
    await user.delete();
  }

  static Future<void> refreshAuthUser() async {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null) return;
    await u.reload();
    await u.getIdToken(true); // refresh the email_verified claim the rules read
  }

  static Future<void> signOut() => FirebaseAuth.instance.signOut();
}
