import 'package:cloud_firestore/cloud_firestore.dart';

int millis(dynamic t) => t is Timestamp ? t.millisecondsSinceEpoch : 0;

class ChatService {
  static final _db = FirebaseFirestore.instance;

  static String directId(String a, String b) {
    final l = [a, b]..sort();
    return l.join('_');
  }

  /// Needs the composite index (members ARRAY, lastMessageAt DESC) from firestore.indexes.json.
  static Stream<QuerySnapshot<Map<String, dynamic>>> conversations(String uid) => _db
      .collection('conversations')
      .where('members', arrayContains: uid)
      .orderBy('lastMessageAt', descending: true)
      .limit(50)
      .snapshots();

  static Stream<DocumentSnapshot<Map<String, dynamic>>> conversation(String cid) => _db.doc('conversations/$cid').snapshots();

  /// Newest [limit] messages; raise [limit] to paginate older history.
  static Stream<QuerySnapshot<Map<String, dynamic>>> messages(String cid, int limit) => _db
      .collection('conversations/$cid/messages')
      .orderBy('createdAt', descending: true)
      .limit(limit)
      .snapshots(includeMetadataChanges: true);

  static Future<String> openDirect(String me, String other) async {
    final id = directId(me, other);
    final ref = _db.doc('conversations/$id');
    final snap = await ref.get();
    if (!snap.exists) {
      await ref.set({
        'type': 'direct',
        'members': ([me, other]..sort()),
        'unread': {},
        'typing': {},
        'pinnedBy': [],
        'mutedBy': [],
        'archivedBy': [],
        'deliveredAt': {},
        'readAt': {},
        'lastMessage': null,
        'lastMessageAt': FieldValue.serverTimestamp(),
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
    return id;
  }

  static Future<void> send(String cid, List<dynamic> members, String me, String text, {Map<String, dynamic>? replyTo}) {
    final convRef = _db.doc('conversations/$cid');
    final msgRef = convRef.collection('messages').doc(); // id generated client-side => retries never duplicate
    final batch = _db.batch();
    batch.set(msgRef, {
      'senderId': me,
      'text': text,
      'createdAt': FieldValue.serverTimestamp(),
      'replyTo': replyTo,
      'reactions': {},
      'deletedFor': [],
      'deletedForAll': false,
    });
    final upd = <String, dynamic>{
      'lastMessage': {'text': text.length > 140 ? text.substring(0, 140) : text, 'senderId': me},
      'lastMessageAt': FieldValue.serverTimestamp(),
      'typing.$me': 0,
    };
    for (final m in members) {
      if (m != me) upd['unread.$m'] = FieldValue.increment(1);
    }
    batch.update(convRef, upd);
    return batch.commit();
  }

  static Future<void> markRead(String cid, String me, bool receipts) => _db.doc('conversations/$cid').update({
        'unread.$me': 0,
        if (receipts) 'readAt.$me': FieldValue.serverTimestamp(),
      });

  static Future<void> markDelivered(String cid, String me) =>
      _db.doc('conversations/$cid').update({'deliveredAt.$me': FieldValue.serverTimestamp()});

  static Future<void> setTyping(String cid, String me) =>
      _db.doc('conversations/$cid').update({'typing.$me': DateTime.now().millisecondsSinceEpoch});

  static Future<void> edit(String cid, String mid, String text) =>
      _db.doc('conversations/$cid/messages/$mid').update({'text': text, 'editedAt': FieldValue.serverTimestamp()});

  static Future<void> deleteForMe(String cid, String mid, String me) =>
      _db.doc('conversations/$cid/messages/$mid').update({'deletedFor': FieldValue.arrayUnion([me])});

  static Future<void> deleteForEveryone(String cid, String mid) =>
      _db.doc('conversations/$cid/messages/$mid').update({'deletedForAll': true, 'text': ''});

  static Future<void> react(String cid, String mid, String me, String? emoji) =>
      _db.doc('conversations/$cid/messages/$mid').update({'reactions.$me': emoji ?? FieldValue.delete()});
}
