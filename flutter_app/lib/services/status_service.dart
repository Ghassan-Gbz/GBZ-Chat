import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/format.dart';
import '../models/models.dart';

/// 24-hour text statuses. `visibleTo` is computed when the status is posted, so
/// the security rules can decide read access without a server.
class StatusService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  static Stream<QuerySnapshot<Map<String, dynamic>>> feed(String me) => _db
      .collection('statuses')
      .where('visibleTo', arrayContains: me)
      .limit(100)
      .snapshots();

  static Future<void> post({
    required String me,
    required String text,
    required String color,
    required List<String> visibleTo,
  }) async {
    final body = shorten(text.trim(), 700);
    if (body.isEmpty) throw StateError('Status text is required');
    final audience = <String>{me, ...visibleTo}.take(500).toList(growable: false);
    final now = DateTime.now().millisecondsSinceEpoch;
    await _db.collection('statuses').add(<String, dynamic>{
      'authorId': me,
      'text': body,
      'color': color,
      'createdAt': FieldValue.serverTimestamp(),
      // Client-side expiry must land in the rules' 23h-25h window.
      'expiresAt': Timestamp.fromMillisecondsSinceEpoch(now + 24 * 3600 * 1000),
      'visibleTo': audience,
      'viewedBy': <String>[],
    });
  }

  /// Readers may only append themselves to `viewedBy` - the rules reject any
  /// other edit, so view counts cannot be forged beyond one per account.
  static Future<void> markViewed(String sid, String me) =>
      _db.doc('statuses/$sid').update(<String, dynamic>{
        'viewedBy': FieldValue.arrayUnion(<String>[me]),
      });

  static Future<void> delete(String sid) => _db.doc('statuses/$sid').delete();

  /// Groups the live statuses by author, newest author activity last.
  static Map<String, List<StatusPost>> groupByAuthor(List<StatusPost> all) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final live = all.where((StatusPost s) => s.expiresAt > now).toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final grouped = <String, List<StatusPost>>{};
    for (final s in live) {
      grouped.putIfAbsent(s.authorId, () => <StatusPost>[]).add(s);
    }
    return grouped;
  }
}
