import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/chat_service.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.cid});
  final String cid;
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _ctrl = TextEditingController();
  final String me = FirebaseAuth.instance.currentUser!.uid;
  int limit = 40;
  int _lastTyping = 0;
  Map<String, dynamic>? replyTo;
  String? editingId;

  static const emojis = ['👍', '❤️', '😂', '😮', '😢', '🙏'];

  Future<void> _send(Map<String, dynamic> conv) async {
    final t = _ctrl.text.trim();
    if (t.isEmpty) return;
    _ctrl.clear();
    final rt = replyTo;
    final eid = editingId;
    setState(() {
      replyTo = null;
      editingId = null;
    });
    try {
      if (eid != null) {
        await ChatService.edit(widget.cid, eid, t);
      } else {
        await ChatService.send(widget.cid, conv['members'] as List, me, t, replyTo: rt);
      }
    } on FirebaseException catch (e) {
      if (!mounted) return;
      _ctrl.text = t;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(e.code == 'permission-denied' ? 'Not delivered: you may be blocked, suspended or the edit window (15 min) has passed.' : (e.message ?? e.code)),
      ));
    }
  }

  void _actions(QueryDocumentSnapshot<Map<String, dynamic>> m) {
    final d = m.data();
    final mine = d['senderId'] == me;
    final age = DateTime.now().millisecondsSinceEpoch - millis(d['createdAt']);
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Wrap(spacing: 4, children: emojis.map((e) => InkWell(
                  onTap: () {
                    Navigator.pop(ctx);
                    ChatService.react(widget.cid, m.id, me, (d['reactions'] as Map?)?[me] == e ? null : e);
                  },
                  child: Padding(padding: const EdgeInsets.all(8), child: Text(e, style: const TextStyle(fontSize: 26))),
                )).toList()),
          ),
          ListTile(
            leading: const Icon(Icons.reply),
            title: const Text('Reply'),
            onTap: () {
              Navigator.pop(ctx);
              setState(() => replyTo = {'id': m.id, 'text': d['text'], 'senderId': d['senderId']});
            },
          ),
          if (mine && age < 15 * 60 * 1000 && d['deletedForAll'] != true)
            ListTile(
              leading: const Icon(Icons.edit),
              title: const Text('Edit (15 min)'),
              onTap: () {
                Navigator.pop(ctx);
                setState(() => editingId = m.id);
                _ctrl.text = d['text'] as String;
              },
            ),
          ListTile(leading: const Icon(Icons.delete_outline), title: const Text('Delete for me'), onTap: () {
            Navigator.pop(ctx);
            ChatService.deleteForMe(widget.cid, m.id, me);
          }),
          if (mine)
            ListTile(leading: const Icon(Icons.delete_forever, color: Colors.redAccent), title: const Text('Delete for everyone'), onTap: () {
              Navigator.pop(ctx);
              ChatService.deleteForEveryone(widget.cid, m.id);
            }),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: ChatService.conversation(widget.cid),
      builder: (context, cs) {
        if (cs.hasError) return Scaffold(appBar: AppBar(), body: Center(child: Text('No access to this conversation.\n${cs.error}')));
        final conv = cs.data?.data();
        if (conv == null) return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
        final other = (conv['members'] as List).firstWhere((m) => m != me, orElse: () => me) as String;
        final unread = ((conv['unread'] as Map?)?[me] ?? 0) as int;
        if (unread > 0) {
          WidgetsBinding.instance.addPostFrameCallback((_) => ChatService.markRead(widget.cid, me, true).catchError((_) {}));
        }
        final typing = ((conv['typing'] as Map?) ?? {}).entries.any((e) => e.key != other ? false : DateTime.now().millisecondsSinceEpoch - ((e.value ?? 0) as int) < 6000);
        return Scaffold(
          appBar: AppBar(
            title: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance.doc('users/$other').snapshots(),
              builder: (context, us) {
                final u = us.data?.data();
                final online = u?['online'] == true && DateTime.now().millisecondsSinceEpoch - millis(u?['onlineAt']) < 5 * 60 * 1000;
                return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(u?['displayName'] ?? '…', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  Text(typing ? 'typing…' : (online ? 'online' : (u?['privacy']?['showLastSeen'] == false || u?['lastSeen'] == null ? '' : 'last seen recently')), style: const TextStyle(fontSize: 12)),
                ]);
              },
            ),
          ),
          body: Column(children: [
            Expanded(
              child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: ChatService.messages(widget.cid, limit),
                builder: (context, ms) {
                  if (ms.hasError) return Center(child: Text('${ms.error}'));
                  if (!ms.hasData) return const Center(child: CircularProgressIndicator());
                  final docs = ms.data!.docs.where((d) => !((d.data()['deletedFor'] as List?) ?? []).contains(me)).toList();
                  if (docs.isEmpty) return const Center(child: Text('Say hello 👋'));
                  return ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.all(12),
                    itemCount: docs.length + (ms.data!.docs.length >= limit ? 1 : 0),
                    itemBuilder: (context, i) {
                      if (i == docs.length) {
                        return TextButton(onPressed: () => setState(() => limit += 40), child: const Text('Load older messages'));
                      }
                      return _Bubble(doc: docs[i], conv: conv, me: me, onLongPress: () => _actions(docs[i]));
                    },
                  );
                },
              ),
            ),
            if (replyTo != null || editingId != null)
              ListTile(
                dense: true,
                tileColor: Theme.of(context).colorScheme.surface,
                title: Text(editingId != null ? 'Editing message' : 'Replying', style: TextStyle(color: Theme.of(context).colorScheme.primary)),
                subtitle: Text('${replyTo?['text'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() {
                      replyTo = null;
                      editingId = null;
                      _ctrl.clear();
                    })),
              ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                child: Row(children: [
                  Expanded(
                    child: TextField(
                      controller: _ctrl,
                      minLines: 1,
                      maxLines: 5,
                      maxLength: 4000,
                      buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(hintText: 'Message'),
                      onChanged: (v) {
                        final now = DateTime.now().millisecondsSinceEpoch;
                        if (v.isNotEmpty && now - _lastTyping > 3000) {
                          _lastTyping = now;
                          ChatService.setTyping(widget.cid, me).catchError((_) {});
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(onPressed: () => _send(conv), icon: Icon(editingId != null ? Icons.check : Icons.send_rounded)),
                ]),
              ),
            ),
          ]),
        );
      },
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.doc, required this.conv, required this.me, required this.onLongPress});
  final QueryDocumentSnapshot<Map<String, dynamic>> doc;
  final Map<String, dynamic> conv;
  final String me;
  final VoidCallback onLongPress;

  IconData _tick(Map<String, dynamic> d) {
    final t = millis(d['createdAt']);
    if (doc.metadata.hasPendingWrites || t == 0) return Icons.schedule;
    final others = (conv['members'] as List).where((m) => m != me);
    bool all(String field) => others.isNotEmpty && others.every((o) => millis((conv[field] as Map?)?[o]) >= t);
    if (all('readAt') || all('deliveredAt')) return Icons.done_all;
    return Icons.done;
  }

  @override
  Widget build(BuildContext context) {
    final d = doc.data();
    final mine = d['senderId'] == me;
    final cs = Theme.of(context).colorScheme;
    final deleted = d['deletedForAll'] == true;
    final t = DateTime.fromMillisecondsSinceEpoch(millis(d['createdAt']));
    final reactions = ((d['reactions'] as Map?) ?? {}).values.toList();
    final read = (conv['members'] as List).where((m) => m != me).every((o) => millis((conv['readAt'] as Map?)?[o]) >= millis(d['createdAt']) && millis(d['createdAt']) > 0);
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: deleted ? null : onLongPress,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 2),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .78),
          decoration: BoxDecoration(
            color: mine ? cs.primary : cs.surfaceContainerHighest,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(18),
              topRight: const Radius.circular(18),
              bottomLeft: Radius.circular(mine ? 18 : 4),
              bottomRight: Radius.circular(mine ? 4 : 18),
            ),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            if (d['replyTo'] != null && !deleted)
              Container(
                margin: const EdgeInsets.only(bottom: 4),
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(color: Colors.black.withValues(alpha: .15), borderRadius: BorderRadius.circular(8)),
                child: Text('${d['replyTo']['text']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
              ),
            Text(deleted ? '🚫 This message was deleted' : (d['text'] as String? ?? ''),
                style: TextStyle(color: mine ? cs.onPrimary : cs.onSurface, fontStyle: deleted ? FontStyle.italic : FontStyle.normal)),
            const SizedBox(height: 2),
            Row(mainAxisSize: MainAxisSize.min, children: [
              if (d['editedAt'] != null && !deleted) Text('edited ', style: TextStyle(fontSize: 10, color: (mine ? cs.onPrimary : cs.onSurface).withValues(alpha: .7))),
              Text('${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}', style: TextStyle(fontSize: 10, color: (mine ? cs.onPrimary : cs.onSurface).withValues(alpha: .7))),
              if (mine && !deleted) ...[const SizedBox(width: 4), Icon(_tick(d), size: 14, color: read ? Colors.lightBlueAccent : cs.onPrimary.withValues(alpha: .8))],
              if (reactions.isNotEmpty) ...[const SizedBox(width: 6), Text(reactions.join(' '), style: const TextStyle(fontSize: 12))],
            ]),
          ]),
        ),
      ),
    );
  }
}
