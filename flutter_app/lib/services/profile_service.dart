import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

final RegExp usernameRegExp = RegExp(r'^[A-Za-z][A-Za-z0-9_]{2,29}$');

String? usernameError(String u) {
  if (u.length < 3) return 'At least 3 characters';
  if (u.length > 30) return 'At most 30 characters';
  if (!RegExp(r'^[A-Za-z]').hasMatch(u)) return 'Must start with a letter';
  if (!usernameRegExp.hasMatch(u)) return 'Letters, numbers and underscores only';
  return null;
}

class ProfileService {
  static final _db = FirebaseFirestore.instance;

  static Future<bool> usernameFree(String username) async {
    final s = await _db.doc('usernames/${username.toLowerCase()}').get();
    return !s.exists;
  }

  /// Claims usernames/{lower} and creates users/{uid} in one atomic batch.
  /// Uniqueness is enforced by firestore.rules, not only by this client code.
  static Future<void> createProfile(String uid, String username, String displayName) async {
    final lower = username.toLowerCase();
    final batch = _db.batch();
    batch.set(_db.doc('usernames/$lower'), {'uid': uid, 'createdAt': FieldValue.serverTimestamp()});
    batch.set(_db.doc('users/$uid'), {
      'username': username,
      'usernameLower': lower,
      'displayName': displayName.trim().isEmpty ? username : displayName.trim(),
      'bio': '',
      'createdAt': FieldValue.serverTimestamp(),
      'usernameChangedAt': Timestamp.fromMillisecondsSinceEpoch(0),
      'status': 'active',
      'online': false,
      'privacy': defaultPrivacy,
    });
    await batch.commit();
  }

  static const Map<String, dynamic> defaultPrivacy = {
    'showOnline': true,
    'showLastSeen': true,
    'readReceipts': true,
    'showBio': true,
    'notifyPreview': true,
  };

  static Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>> search(String prefix) async {
    final q = prefix.replaceFirst('@', '').toLowerCase();
    if (q.length < 2) return [];
    final snap = await _db
        .collection('users')
        .where('usernameLower', isGreaterThanOrEqualTo: q)
        .where('usernameLower', isLessThan: '$q\uf8ff')
        .limit(10)
        .get();
    return snap.docs;
  }

  /// Privacy is enforced at the source: hidden presence data is never written.
  static Future<void> setPrivacy(String uid, Map<String, dynamic> privacy) async {
    final upd = <String, dynamic>{'privacy': privacy};
    if (privacy['showLastSeen'] == false) upd['lastSeen'] = null;
    if (privacy['showOnline'] == false) {
      upd['online'] = false;
      upd['onlineAt'] = null;
    }
    await _db.doc('users/$uid').update(upd);
  }

  static Future<void> writePresence(String uid, Map<String, dynamic> privacy, bool online) async {
    final upd = <String, dynamic>{};
    if (privacy['showOnline'] != false) {
      upd['online'] = online;
      upd['onlineAt'] = online ? FieldValue.serverTimestamp() : null;
    }
    if (privacy['showLastSeen'] != false) upd['lastSeen'] = FieldValue.serverTimestamp();
    if (upd.isNotEmpty) await _db.doc('users/$uid').update(upd);
  }

  /// Account deletion: re-authenticate, free the username, delete profile, then the auth user.
  static Future<void> deleteAccount(String password) async {
    final user = FirebaseAuth.instance.currentUser!;
    await user.reauthenticateWithCredential(EmailAuthProvider.credential(email: user.email!, password: password));
    final doc = await _db.doc('users/${user.uid}').get();
    final batch = _db.batch();
    final lower = doc.data()?['usernameLower'] as String?;
    if (lower != null) batch.delete(_db.doc('usernames/$lower'));
    batch.delete(_db.doc('users/${user.uid}'));
    await batch.commit();
    await user.delete();
  }
}
