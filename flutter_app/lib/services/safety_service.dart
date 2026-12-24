import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/format.dart';
import '../models/models.dart';

/// Blocking and reporting. A block is a single document whose id is
/// `{blocker}_{blocked}`, which the message rules consult on every send - so a
/// blocked user genuinely cannot post into a direct chat with you.
class SafetyService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  static String pairId(String blocker, String blocked) => '${blocker}_$blocked';

  static Future<void> block(String me, String other) => _db.doc('blocked_users/${pairId(me, other)}').set(
        <String, dynamic>{
          'blocker': me,
          'blocked': other,
          'createdAt': FieldValue.serverTimestamp(),
        },
      );

  static Future<void> unblock(String me, String other) =>
      _db.doc('blocked_users/${pairId(me, other)}').delete();

  static Future<bool> isBlocked(String me, String other) async {
    try {
      final snap = await _db
          .collection('blocked_users')
          .where('blocker', isEqualTo: me)
          .where('blocked', isEqualTo: other)
          .limit(1)
          .get();
      return snap.docs.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Only the blocker can read their own block list, which is exactly the query
  /// below - the rules evaluate per document.
  static Stream<QuerySnapshot<Map<String, dynamic>>> blockedBy(String me) =>
      _db.collection('blocked_users').where('blocker', isEqualTo: me).snapshots();

  static Future<List<String>> blockedIds(String me) async {
    try {
      final snap = await _db.collection('blocked_users').where('blocker', isEqualTo: me).get();
      return snap.docs.map((d) => asStr(d.data()['blocked'])).where((s) => s.isNotEmpty).toList();
    } catch (_) {
      return <String>[];
    }
  }

  static Future<void> report({
    required String me,
    required String target,
    required String reason,
    String? conversationId,
  }) =>
      _db.collection('reports').add(<String, dynamic>{
        'reporterId': me,
        'targetId': target,
        'reason': shorten(reason.trim(), 500),
        'conversationId': conversationId,
        'status': 'open',
        'createdAt': FieldValue.serverTimestamp(),
      });
}
