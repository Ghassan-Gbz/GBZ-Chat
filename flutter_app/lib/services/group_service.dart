import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/format.dart';
import '../models/models.dart';

/// Groups live in the same `conversations` collection as direct chats - one
/// query, one rule set and one message path for both kinds of chat.
class GroupService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  static Future<String> create({
    required String me,
    required String name,
    required String description,
    required List<String> members,
    required bool isPublic,
  }) async {
    final cleanName = shorten(name.trim(), 60);
    if (cleanName.isEmpty) throw StateError('Group name is required');
    final ref = _db.collection('conversations').doc();
    final all = <String>{me, ...members}.toList(growable: false);
    final capped = all.length > 100 ? all.sublist(0, 100) : all;
    await ref.set(<String, dynamic>{
      'type': 'group',
      'name': cleanName,
      'description': shorten(description.trim(), 300),
      'announcement': '',
      'isPublic': isPublic,
      'permissions': <String, dynamic>{'onlyAdminsSend': false},
      'createdBy': me,
      'admins': <String>[me], // the rules require exactly [creator]
      'members': capped,
      'unread': <String, dynamic>{},
      'typing': <String, dynamic>{},
      'pinnedBy': <String>[],
      'mutedBy': <String>[],
      'archivedBy': <String>[],
      'deliveredAt': <String, dynamic>{},
      'readAt': <String, dynamic>{},
      'lastMessage': null,
      'lastMessageAt': FieldValue.serverTimestamp(),
      'createdAt': FieldValue.serverTimestamp(),
    });
    return ref.id;
  }

  static Future<void> update(String cid, Map<String, dynamic> data) =>
      _db.doc('conversations/$cid').update(data);

  static Future<void> addMembers(String cid, List<String> uids) => _db
      .doc('conversations/$cid')
      .update(<String, dynamic>{'members': FieldValue.arrayUnion(uids)});

  static Future<void> removeMember(String cid, String uid) => _db.doc('conversations/$cid').update(
        <String, dynamic>{
          'members': FieldValue.arrayRemove(<String>[uid]),
          'admins': FieldValue.arrayRemove(<String>[uid]),
        },
      );

  /// A normal member may only remove themselves; the rules check the size drop.
  static Future<void> leave(String cid, String me) => _db.doc('conversations/$cid').update(
        <String, dynamic>{'members': FieldValue.arrayRemove(<String>[me])},
      );

  static Future<void> setAdmin(String cid, String uid, bool on) => _db
      .doc('conversations/$cid')
      .update(<String, dynamic>{
        'admins': on ? FieldValue.arrayUnion(<String>[uid]) : FieldValue.arrayRemove(<String>[uid]),
      });

  static Future<void> requestJoin(String cid, String me) =>
      _db.doc('conversations/$cid/joinRequests/$me').set(<String, dynamic>{
        'userId': me,
        'createdAt': FieldValue.serverTimestamp(),
      });

  static Stream<QuerySnapshot<Map<String, dynamic>>> joinRequests(String cid) =>
      _db.collection('conversations/$cid/joinRequests').snapshots();

  static Future<void> approveJoin(String cid, String uid) async {
    await _db.doc('conversations/$cid').update(<String, dynamic>{
      'members': FieldValue.arrayUnion(<String>[uid]),
    });
    await _db.doc('conversations/$cid/joinRequests/$uid').delete();
  }

  static Future<void> rejectJoin(String cid, String uid) =>
      _db.doc('conversations/$cid/joinRequests/$uid').delete();

  /// Public groups anyone can find. Equality-only filters need no composite
  /// index; sorting happens here.
  static Future<List<Conv>> discover({int max = 30}) async {
    final snap = await _db
        .collection('conversations')
        .where('type', isEqualTo: 'group')
        .where('isPublic', isEqualTo: true)
        .limit(max)
        .get();
    final list = snap.docs.map((d) => Conv.fromMap(d.id, d.data())).toList();
    list.sort((a, b) => b.lastMessageAt.compareTo(a.lastMessageAt));
    return list;
  }
}
