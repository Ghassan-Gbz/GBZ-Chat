import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/format.dart';
import '../models/models.dart';

/// The extension of ChatService that the web client has but the old Flutter port
/// did not: client-generated message ids (retry-safe), attachments of every flag,
/// and per-conversation receipts.
///
/// Every write here was checked against /firestore.rules. If a rule changes, the
/// matching call must change too - the rules are the real API contract.
class ChatService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;
  static final Random _random = Random.secure();

  /// Local send times for messages whose server timestamp has not landed yet.
  static final Map<String, int> localTimes = <String, int>{};

  static String newMessageId() {
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final salt = _random.nextInt(0x7fffffff).toRadixString(36);
    return 'm$stamp$salt';
  }

  /// All conversations I belong to. Deliberately unordered: sorting client-side
  /// means the app works even before firestore.indexes.json is deployed.
  static Stream<QuerySnapshot<Map<String, dynamic>>> conversations(String uid) => _db
      .collection('conversations')
      .where('members', arrayContains: uid)
      .limit(300)
      .snapshots();

  static Stream<DocumentSnapshot<Map<String, dynamic>>> conversation(String cid) =>
      _db.doc('conversations/$cid').snapshots();

  /// Newest [take] messages; raise [take] to page further back.
  static Stream<QuerySnapshot<Map<String, dynamic>>> messages(String cid, int take) => _db
      .collection('conversations/$cid/messages')
      .orderBy('createdAt', descending: true)
      .limit(take)
      .snapshots(includeMetadataChanges: true);

  static Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>> loadMessages(
    String cid,
    int take,
  ) async {
    final snap = await _db
        .collection('conversations/$cid/messages')
        .orderBy('createdAt', descending: true)
        .limit(take)
        .get();
    return snap.docs;
  }

  /* ───────────── conversations ───────────── */

  static Map<String, dynamic> _baseConv() => <String, dynamic>{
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
      };

  /// Direct chats use the deterministic id `smallerUid_largerUid`, which the
  /// rules verify - so two devices can never create two conversations for the
  /// same pair.
  static Future<String> openDirect(String me, String other) async {
    final id = directId(me, other);
    final ref = _db.doc('conversations/$id');
    final snap = await ref.get();
    if (!snap.exists) {
      final members = <String>[me, other]..sort();
      await ref.set(<String, dynamic>{
        'type': 'direct',
        'members': members,
        ..._baseConv(),
      });
    }
    return id;
  }

  static Future<String?> findDirect(String me, String other) async {
    final id = directId(me, other);
    final snap = await _db.doc('conversations/$id').get();
    return snap.exists ? id : null;
  }

  static Future<void> setFlag(
    String cid,
    String field, // pinnedBy | mutedBy | archivedBy
    String me,
    bool on,
  ) =>
      _db.doc('conversations/$cid').update(<String, dynamic>{
        field: on ? FieldValue.arrayUnion(<String>[me]) : FieldValue.arrayRemove(<String>[me]),
      });

  /* ───────────── messages ───────────── */

  /// Writes the message and the conversation preview/counters in one batch, so a
  /// chat list can never show a preview without its message.
  ///
  /// Passing [mid] makes the write idempotent: a retry after a network error
  /// overwrites the same document instead of sending the message twice.
  static Future<String> send({
    required Conv conv,
    required String me,
    required String text,
    Msg? replyTo,
    String? mid,
  }) async {
    final body = shorten(text.trim(), 4000);
    if (body.isEmpty) throw StateError('Message is empty');
    final convRef = _db.doc('conversations/${conv.id}');
    final collection = convRef.collection('messages');
    final msgRef = mid == null ? collection.doc() : collection.doc(mid);

    final batch = _db.batch();
    batch.set(msgRef, <String, dynamic>{
      'senderId': me,
      'text': body,
      'createdAt': FieldValue.serverTimestamp(),
      'replyTo': replyTo == null
          ? null
          : <String, dynamic>{
              'id': replyTo.id,
              'text': shorten(replyTo.text, 120),
              'senderId': replyTo.senderId,
            },
      'reactions': <String, dynamic>{},
      'deletedFor': <String>[],
      'deletedForAll': false,
    });

    final upd = <String, dynamic>{
      'lastMessage': <String, dynamic>{'text': shorten(body, 140), 'senderId': me},
      'lastMessageAt': FieldValue.serverTimestamp(),
      'typing.$me': 0,
    };
    for (final m in conv.members) {
      if (m != me) upd['unread.$m'] = FieldValue.increment(1);
    }
    batch.update(convRef, upd);
    await batch.commit();
    localTimes[msgRef.id] = DateTime.now().millisecondsSinceEpoch;
    return msgRef.id;
  }

  static Future<void> setTyping(String cid, String me) => _db.doc('conversations/$cid').update(
        <String, dynamic>{'typing.$me': DateTime.now().millisecondsSinceEpoch},
      );

  /// Clearing the unread counter is always allowed; the read timestamp is only
  /// written when the user allows read receipts - hidden data is never stored.
  static Future<void> markRead(String cid, String me, bool receipts) =>
      _db.doc('conversations/$cid').update(<String, dynamic>{
        'unread.$me': 0,
        if (receipts) 'readAt.$me': FieldValue.serverTimestamp(),
      });

  static Future<void> markDelivered(String cid, String me) => _db
      .doc('conversations/$cid')
      .update(<String, dynamic>{'deliveredAt.$me': FieldValue.serverTimestamp()});

  static Future<void> edit(String cid, String mid, String text) =>
      _db.doc('conversations/$cid/messages/$mid').update(<String, dynamic>{
        'text': shorten(text.trim(), 4000),
        'editedAt': FieldValue.serverTimestamp(),
      });

  static Future<void> deleteForMe(String cid, String mid, String me) =>
      _db.doc('conversations/$cid/messages/$mid').update(<String, dynamic>{
        'deletedFor': FieldValue.arrayUnion(<String>[me]),
      });

  static Future<void> deleteForEveryone(String cid, String mid) =>
      _db.doc('conversations/$cid/messages/$mid').update(<String, dynamic>{
        'deletedForAll': true,
        'text': '',
      });

  static Future<void> react(String cid, String mid, String me, String? emoji) =>
      _db.doc('conversations/$cid/messages/$mid').update(<String, dynamic>{
        'reactions.$me': emoji == null ? FieldValue.delete() : emoji,
      });
}
