import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/models.dart';

/// Owner console data. Admins can moderate and read reports, but the rules give
/// them **no** read access to `conversations` or `messages` - so nothing here
/// can be used to read private chats.
class AdminService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// The single source of admin authority: the existence of /admins/{uid}.
  /// A client can only `get` its own document, and nobody can write it.
  static Future<bool> isAdmin(String uid) async {
    try {
      final snap = await _db.doc('admins/$uid').get();
      return snap.exists;
    } catch (_) {
      return false;
    }
  }

  static Future<int> _count(Query<Map<String, dynamic>> q) async {
    try {
      final agg = await q.count().get();
      return agg.count ?? 0;
    } catch (_) {
      return -1;
    }
  }

  /// Aggregate queries cost about one read per 1,000 documents, so the overview
  /// stays almost free on the Spark plan.
  static Future<Map<String, int>> stats() async {
    final users = _db.collection('users');
    final results = await Future.wait(<Future<int>>[
      _count(users),
      _count(users.where('status', isEqualTo: 'suspended')),
      _count(users.where('status', isEqualTo: 'banned')),
      _count(_db.collection('reports').where('status', isEqualTo: 'open')),
      _count(_db.collection('statuses')),
    ]);
    return <String, int>{
      'users': results[0],
      'suspended': results[1],
      'banned': results[2],
      'openReports': results[3],
      'statuses': results[4],
    };
  }

  static Future<List<Profile>> latestUsers({int max = 50}) async {
    final snap = await _db
        .collection('users')
        .orderBy('createdAt', descending: true)
        .limit(max)
        .get();
    return snap.docs.map((d) => Profile.fromMap(d.id, d.data())).toList();
  }

  static Future<void> audit(String adminId, String action, String target, [String detail = '']) =>
      _db.collection('admin_audit_logs').add(<String, dynamic>{
        'adminId': adminId,
        'action': action,
        'target': target,
        'detail': detail,
        'createdAt': FieldValue.serverTimestamp(),
      });

  /// Only the moderation fields are writable by an admin, and the rules restrict
  /// them to exactly that, so an admin cannot edit profiles or read e-mails.
  static Future<void> setUserStatus(
    String adminId,
    String uid,
    String status,
    String reason,
  ) async {
    await _db.doc('users/$uid').update(<String, dynamic>{
      'status': status,
      'statusReason': status == 'active' ? '' : reason,
    });
    await audit(adminId, 'user.$status', uid, reason);
  }

  /// Ordered client-side so the query never needs the composite index.
  static Future<List<ReportDoc>> reports({bool all = false}) async {
    final base = _db.collection('reports');
    final query = all ? base.limit(50) : base.where('status', isEqualTo: 'open').limit(50);
    final snap = await query.get();
    final list = snap.docs.map((d) => ReportDoc.fromMap(d.id, d.data())).toList();
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  static Future<void> reviewReport(
    String adminId,
    String reportId,
    String status,
    String resolution,
  ) async {
    await _db.doc('reports/$reportId').update(<String, dynamic>{
      'status': status,
      'resolution': resolution,
      'reviewedBy': adminId,
    });
    await audit(adminId, 'report.$status', reportId, resolution);
  }

  static Future<void> saveConfig(String adminId, AppConfig cfg) async {
    await _db.doc('app_config/public').set(cfg.toMap());
    await audit(adminId, 'config.update', 'app_config/public', cfg.featuresLine());
  }

  static Future<List<AuditEntry>> auditLogs({int max = 60}) async {
    try {
      final snap = await _db
          .collection('admin_audit_logs')
          .orderBy('createdAt', descending: true)
          .limit(max)
          .get();
      return snap.docs.map((d) => AuditEntry.fromMap(d.id, d.data())).toList();
    } catch (_) {
      return <AuditEntry>[];
    }
  }
}
