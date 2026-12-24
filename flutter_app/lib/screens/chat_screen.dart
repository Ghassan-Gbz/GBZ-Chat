import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/format.dart';
import '../core/toast.dart';
import '../models/models.dart';
import '../services/chat_service.dart';
import '../services/profile_service.dart';
import '../state/app_scope.dart';
import '../widgets/ui.dart';
import 'group_info_screen.dart';
import 'user_card_screen.dart';

const List<String> kEmojis = <String>['👍', '❤️', '😂', '😮', '😢', '🙏'];

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.cid});

  final String cid;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _input = TextEditingController();
  final TextEditingController _search = TextEditingController();
  final Map<String, Profile> _people = <String, Profile>{};
  final Set<String> _loadingPeople = <String>{};

  int _take = 40;
  Msg? _replyTo;
  Msg? _editing;
  bool _searching = false;
  String _q = '';
  int _lastTyping = 0;
  bool _sending = false;
  String? _sendError;
  Timer? _ticker;
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _conversationStream =
      ChatService.conversation(widget.cid);
  Stream<QuerySnapshot<Map<String, dynamic>>>? _messageStream;
  int _streamTake = 0;

  @override
  void initState() {
    super.initState();
    // Keeps "typing…" and online state honest without a rebuild storm.
    _ticker = Timer.periodic(const Duration(milliseconds: 2500), (Timer _) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _input.dispose();
    _search.dispose();
    super.dispose();
  }

  String get _me => AppScope.maybeOf(context)?.uid ?? '';

  Stream<QuerySnapshot<Map<String, dynamic>>> _messages(String cid) {
    if (_messageStream == null || _streamTake != _take) {
      _streamTake = _take;
      _messageStream = ChatService.messages(cid, _take);
    }
    return _messageStream!;
  }

  void _ensurePerson(String uid) {
    if (uid.isEmpty || uid == _me) return;
    if (_people.containsKey(uid) || _loadingPeople.contains(uid)) return;
    _loadingPeople.add(uid);
    ProfileService.fetch(uid).then((Profile? p) {
      _loadingPeople.remove(uid);
      if (!mounted || p == null) return;
      setState(() => _people[uid] = p);
    });
  }

  List<String> _typingIds(Conv conv, String me) {
    final now = DateTime.now().millisecondsSinceEpoch;
    return conv.typing.entries
        .where((MapEntry<String, int> e) => e.key != me && now - e.value < 6000)
        .map((MapEntry<String, int> e) => e.key)
        .toList(growable: false);
  }

  Future<void> _send(Conv conv, String me) async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;

    if (_editing != null) {
      final target = _editing!;
      setState(() {
        _editing = null;
        _input.clear();
      });
      try {
        await ChatService.edit(conv.id, target.id, text);
      } catch (e) {
        failToast(e);
        if (mounted && _input.text.isEmpty) _input.text = text;
      }
      return;
    }

    final reply = _replyTo;
    final mid = ChatService.newMessageId();
    setState(() {
      _input.clear();
      _replyTo = null;
      _sending = true;
      _sendError = null;
    });
    try {
      await ChatService.send(conv: conv, me: me, text: text, replyTo: reply, mid: mid);
    } catch (e) {
      final message = friendlyError(e);
      if (!mounted) return;
      setState(() {
        _sendError = message.toLowerCase().contains('permission')
            ? 'Message not delivered. You may be blocked, suspended, or not allowed to post here.'
            : message;
        if (_input.text.isEmpty) _input.text = text;
      });
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _onType(String v, String me) {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (v.isNotEmpty && now - _lastTyping > 3000) {
      _lastTyping = now;
      ChatService.setTyping(widget.cid, me).catchError((Object _) {});
    }
  }

  Future<void> _react(Msg m, String? emoji) async {
    final me = _me;
    final current = m.reactions[me];
    final next = current == emoji ? null : emoji;
    try {
      await ChatService.react(widget.cid, m.id, me, next);
    } catch (e) {
      failToast(e);
    }
  }

  Future<void> _messageActions(Msg m, Conv conv) async {
    final me = _me;
    final mine = m.senderId == me;
    final canEdit = mine &&
        !m.deletedForAll &&
        DateTime.now().millisecondsSinceEpoch - m.createdAt < 15 * 60 * 1000;

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Wrap(
                alignment: WrapAlignment.center,
                children: <Widget>[
                  for (final e in kEmojis)
                    InkWell(
                      borderRadius: BorderRadius.circular(30),
                      onTap: () {
                        Navigator.pop(ctx);
                        _react(m, e);
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(e, style: const TextStyle(fontSize: 24)),
                      ),
                    ),
                ],
              ),
            ),
            if (!m.deletedForAll)
              ListTile(
                leading: const Icon(Icons.reply),
                title: const Text('Reply'),
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() {
                    _replyTo = m;
                    _editing = null;
                  });
                },
              ),
            if (!m.deletedForAll)
              ListTile(
                leading: const Icon(Icons.copy),
                title: const Text('Copy text'),
                onTap: () async {
                  await Clipboard.setData(ClipboardData(text: m.text));
                  if (ctx.mounted) Navigator.pop(ctx);
                  showToast('Message copied');
                },
              ),
            if (canEdit)
              ListTile(
                leading: const Icon(Icons.edit),
                title: const Text('Edit (15 min window)'),
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() {
                    _editing = m;
                    _replyTo = null;
                    _input.text = m.text;
                  });
                },
              ),
            ListTile(
              leading: const Icon(Icons.visibility_off_outlined),
              title: const Text('Delete for me'),
              onTap: () {
                Navigator.pop(ctx);
                ChatService.deleteForMe(widget.cid, m.id, me).catchError((Object e) {
                  failToast(e);
                });
              },
            ),
            if (mine && !m.deletedForAll)
              ListTile(
                leading: Icon(Icons.delete_forever, color: Theme.of(ctx).colorScheme.error),
                title: Text('Delete for everyone', style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
                onTap: () {
                  Navigator.pop(ctx);
                  ChatService.deleteForEveryone(widget.cid, m.id).catchError((Object e) {
                    failToast(e);
                  });
                },
              ),
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scope = context.app;
    final me = scope.uid;
    final receipts = scope.profile?.privacy.readReceipts ?? true;

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _conversationStream,
      builder: (BuildContext context, AsyncSnapshot<DocumentSnapshot<Map<String, dynamic>>> snap) {
        if (snap.hasError) {
          return Scaffold(
            appBar: AppBar(),
            body: EmptyState(
              icon: Icons.lock_outline,
              title: 'Conversation unavailable',
              text: friendlyError(snap.error!),
            ),
          );
        }
        if (!snap.hasData) return const Scaffold(body: Loader());
        final data = snap.data?.data();
        if (data == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const EmptyState(
              icon: Icons.lock_outline,
              title: 'Conversation unavailable',
              text: "It doesn't exist or you're no longer a member.",
            ),
          );
        }
        final conv = Conv.fromMap(widget.cid, data);
        if (!conv.isMember(me)) {
          return Scaffold(
            appBar: AppBar(),
            body: const EmptyState(
              icon: Icons.lock_outline,
              title: 'Conversation unavailable',
              text: 'You are no longer a member of this chat.',
            ),
          );
        }

        // Reading the chat clears the unread counter; the read timestamp is only
        // written when the user allows read receipts.
        if (conv.unreadFor(me) > 0) {
          WidgetsBinding.instance.addPostFrameCallback((Duration _) {
            ChatService.markRead(conv.id, me, receipts).catchError((Object _) {});
            ChatService.markDelivered(conv.id, me).catchError((Object _) {});
          });
        }

        return _buildChat(context, conv, me);
      },
    );
  }

  Widget _buildChat(BuildContext context, Conv conv, String me) {
    final cs = Theme.of(context).colorScheme;
    final typing = _typingIds(conv, me);
    final canPost = !conv.isGroup || !conv.onlyAdminsSend || conv.isAdmin(me);

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: _header(conv, me, typing, cs),
        actions: <Widget>[
          IconButton(
            tooltip: 'Search in chat',
            icon: Icon(_searching ? Icons.search_off : Icons.search),
            onPressed: () => setState(() {
              _searching = !_searching;
              if (!_searching) {
                _q = '';
                _search.clear();
              }
            }),
          ),
          if (conv.isGroup)
            IconButton(
              tooltip: 'Group info',
              icon: const Icon(Icons.info_outline),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (BuildContext _) => GroupInfoScreen(cid: conv.id)),
              ),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: <Widget>[
          if (_searching) _searchBar(cs),
          if (conv.isGroup && conv.announcement.isNotEmpty) _announcement(conv.announcement, cs),
          Expanded(child: _messageList(conv, me, cs)),
          if (_replyTo != null || _editing != null) _replyBanner(cs),
          if (_sendError != null)
            Container(
              width: double.infinity,
              color: cs.errorContainer.withValues(alpha: .5),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: <Widget>[
                  Icon(Icons.error_outline, size: 16, color: cs.error),
                  const SizedBox(width: 8),
                  Expanded(child: Text(_sendError!, style: const TextStyle(fontSize: 12))),
                  IconButton(
                    icon: const Icon(Icons.close, size: 16),
                    onPressed: () => setState(() => _sendError = null),
                  ),
                ],
              ),
            ),
          _composer(conv, me, canPost, cs),
        ],
      ),
    );
  }

  Widget _header(Conv conv, String me, List<String> typing, ColorScheme cs) {
    if (conv.isGroup) {
      return Row(
        children: <Widget>[
          Avatar(name: conv.name, seed: conv.id, size: 38),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  conv.name.isEmpty ? 'Group' : conv.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                Text(
                  typing.isNotEmpty ? 'someone is typing…' : '${conv.members.length} members',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: typing.isNotEmpty ? cs.primary : cs.onSurface.withValues(alpha: .6),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    final otherId = conv.otherId(me);
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: ProfileService.watchCached(otherId),
      builder: (BuildContext context, AsyncSnapshot<DocumentSnapshot<Map<String, dynamic>>> snap) {
        final data = snap.data?.data();
        final other = data == null ? null : Profile.fromMap(otherId, data);
        final title = other == null ? '…' : convTitle(conv, me, other);
        final sub = typing.isNotEmpty
            ? 'typing…'
            : (lastSeenText(other).isNotEmpty ? lastSeenText(other) : (other != null ? '@${other.username}' : ''));
        return InkWell(
          onTap: () => showUserCardSheet(context, otherId, me: me, conversationId: conv.id),
          child: Row(
            children: <Widget>[
              Avatar(name: title, seed: otherId, size: 38, online: isOnline(other)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                    if (sub.isNotEmpty)
                      Text(
                        sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: typing.isNotEmpty ? cs.primary : cs.onSurface.withValues(alpha: .6),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _searchBar(ColorScheme cs) => Container(
        color: cs.surface,
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            TextField(
              controller: _search,
              autofocus: true,
              onChanged: (String v) => setState(() => _q = v),
              decoration: const InputDecoration(
                hintText: 'Search messages in this chat',
                prefixIcon: Icon(Icons.search, size: 18),
                isDense: true,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              _q.trim().isEmpty
                  ? 'Searches the messages currently loaded - load older to search further back.'
                  : 'Matches are highlighted below.',
              style: TextStyle(fontSize: 11, color: cs.onSurface.withValues(alpha: .55)),
            ),
          ],
        ),
      );

  Widget _announcement(String text, ColorScheme cs) => Container(
        width: double.infinity,
        color: cs.primary.withValues(alpha: .1),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(Icons.campaign_outlined, size: 16, color: cs.primary),
            const SizedBox(width: 8),
            Expanded(child: Text(text, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12))),
          ],
        ),
      );

  Widget _messageList(Conv conv, String me, ColorScheme cs) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _messages(conv.id),
      builder: (BuildContext context, AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>> snap) {
        if (snap.hasError) {
          return ErrorCard(
            message: friendlyError(snap.error!),
            onRetry: () => setState(() {}),
          );
        }
        if (!snap.hasData) return const Loader();
        final docs = snap.data!.docs;

        final all = docs.map((QueryDocumentSnapshot<Map<String, dynamic>> d) {
          var msg = Msg.fromMap(d.id, d.data(), pending: d.metadata.hasPendingWrites);
          if (msg.createdAt == 0) {
            // A just-sent message has no server timestamp yet: place it by send
            // time so the list never flickers or jumps.
            final local = ChatService.localTimes[d.id];
            if (local != null) msg = msg.withLocalTime(local);
          }
          return msg;
        }).toList();

        // Client-side ordering is resilient to pending writes and to missing
        // composite indexes.
        all.sort((Msg a, Msg b) => b.createdAt.compareTo(a.createdAt));

        final visible = all.where((Msg m) => !m.deletedFor.contains(me)).toList();
        final needle = _q.trim().toLowerCase();
        final filtered = needle.isEmpty
            ? visible
            : visible
                .where((Msg m) => !m.deletedForAll && m.text.toLowerCase().contains(needle))
                .toList();

        for (final m in filtered) {
          if (conv.isGroup) _ensurePerson(m.senderId);
        }

        if (filtered.isEmpty) {
          return EmptyState(
            icon: needle.isEmpty ? Icons.waving_hand_outlined : Icons.search_off,
            title: needle.isEmpty ? 'Say hello 👋' : 'No matching messages',
            text: needle.isEmpty ? 'Messages sync in real time across all your devices.' : 'Nothing in the loaded messages matches "$needle".',
          );
        }

        return ListView.builder(
          reverse: true,
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
          itemCount: filtered.length + 1,
          itemBuilder: (BuildContext context, int i) {
            if (i == filtered.length) {
              return Center(
                child: TextButton(
                  onPressed: docs.length >= _take ? () => setState(() => _take += 40) : null,
                  child: Text(docs.length >= _take ? 'Load older messages' : 'Beginning of conversation'),
                ),
              );
            }
            final m = filtered[i];
            final older = i + 1 < filtered.length ? filtered[i + 1] : null;
            final newDay = older == null || !sameDayOf(older.createdAt, m.createdAt);
            final showSender = conv.isGroup && !m.deletedForAll && (older == null || older.senderId != m.senderId || newDay);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (newDay && m.createdAt > 0) _dayChip(m.createdAt, cs),
                _Bubble(
                  msg: m,
                  conv: conv,
                  me: me,
                  sender: _people[m.senderId],
                  showSender: showSender,
                  highlight: needle,
                  onLongPress: m.deletedForAll ? null : () => _messageActions(m, conv),
                  onReact: (String emoji) => _react(m, emoji),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _dayChip(int ms, ColorScheme cs) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: cs.surface,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              dayLabelOf(ms),
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: cs.onSurface.withValues(alpha: .6)),
            ),
          ),
        ),
      );

  Widget _replyBanner(ColorScheme cs) => Container(
        color: cs.surface,
        padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
        child: Row(
          children: <Widget>[
            Icon(_editing != null ? Icons.edit : Icons.reply, size: 18, color: cs.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    _editing != null ? 'Editing message' : 'Replying',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: cs.primary),
                  ),
                  Text(
                    _editing?.text ?? _replyTo?.text ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: cs.onSurface.withValues(alpha: .65)),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close, size: 18),
              onPressed: () => setState(() {
                _editing = null;
                _replyTo = null;
                _input.clear();
              }),
            ),
          ],
        ),
      );

  Widget _composer(Conv conv, String me, bool canPost, ColorScheme cs) {
    if (!canPost) {
      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Icon(Icons.campaign_outlined, size: 15, color: cs.onSurface.withValues(alpha: .6)),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Only admins can send messages in this group.',
                  style: TextStyle(fontSize: 12.5, color: cs.onSurface.withValues(alpha: .65)),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            Expanded(
              child: TextField(
                controller: _input,
                minLines: 1,
                maxLines: 5,
                maxLength: 4000,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (String v) => _onType(v, me),
                buildCounter: (BuildContext _, {required int currentLength, required bool isFocused, required int? maxLength}) => null,
                decoration: InputDecoration(
                  hintText: _editing != null ? 'Edit message' : 'Message',
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 46,
              height: 46,
              child: FilledButton(
                onPressed: () => _send(conv, me),
                style: FilledButton.styleFrom(padding: EdgeInsets.zero, shape: const CircleBorder()),
                child: _sending
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Icon(_editing != null ? Icons.check : Icons.send_rounded, size: 20),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.msg,
    required this.conv,
    required this.me,
    required this.sender,
    required this.showSender,
    required this.highlight,
    required this.onLongPress,
    required this.onReact,
  });

  final Msg msg;
  final Conv conv;
  final String me;
  final Profile? sender;
  final bool showSender;
  final String highlight;
  final VoidCallback? onLongPress;
  final ValueChanged<String> onReact;

  Widget _ticks(ColorScheme cs, Color onBubble) {
    if (msg.pending || msg.createdAt == 0) {
      return Icon(Icons.schedule, size: 12, color: onBubble.withValues(alpha: .7));
    }
    final others = conv.members.where((String m) => m != me).toList(growable: false);
    bool allHave(Map<String, int> receipts) =>
        others.isNotEmpty && others.every((String o) => (receipts[o] ?? 0) >= msg.createdAt);
    final read = allHave(conv.readAt);
    final delivered = read || allHave(conv.deliveredAt);
    if (read) return const Icon(Icons.done_all, size: 14, color: Color(0xFF7DD3FC));
    if (delivered) return Icon(Icons.done_all, size: 14, color: onBubble.withValues(alpha: .85));
    return Icon(Icons.done, size: 14, color: onBubble.withValues(alpha: .85));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final mine = msg.senderId == me;
    final deleted = msg.deletedForAll;
    final fg = mine ? cs.onPrimary : cs.onSurface;

    final counts = <String, int>{};
    for (final String e in msg.reactions.values) {
      counts[e] = (counts[e] ?? 0) + 1;
    }

    final bubble = Container(
      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .78),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
      decoration: BoxDecoration(
        color: mine ? cs.primary : cs.surface,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(18),
          topRight: const Radius.circular(18),
          bottomLeft: Radius.circular(mine ? 18 : 4),
          bottomRight: Radius.circular(mine ? 4 : 18),
        ),
        border: mine ? null : Border.all(color: cs.outlineVariant.withValues(alpha: .35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (showSender && !deleted)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Text(
                sender == null ? '…' : (sender!.displayName.isEmpty ? '@${sender!.username}' : sender!.displayName),
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: cs.primary),
              ),
            ),
          if (msg.hasReply && !deleted)
            Container(
              margin: const EdgeInsets.only(bottom: 5),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: fg.withValues(alpha: .1),
                borderRadius: BorderRadius.circular(8),
                border: Border(left: BorderSide(color: fg.withValues(alpha: .5), width: 3)),
              ),
              child: Text(
                msg.replyText.isEmpty ? 'Original message' : msg.replyText,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, color: fg.withValues(alpha: .85)),
              ),
            ),
          if (deleted)
            Text(
              '🚫 This message was deleted',
              style: TextStyle(fontSize: 13.5, fontStyle: FontStyle.italic, color: fg.withValues(alpha: .8)),
            )
          else
            _highlighted(msg.text, fg),
          const SizedBox(height: 3),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (msg.edited && !deleted)
                Padding(
                  padding: const EdgeInsets.only(right: 5),
                  child: Text('edited', style: TextStyle(fontSize: 10, color: fg.withValues(alpha: .65))),
                ),
              Text(
                clockOf(msg.createdAt),
                style: TextStyle(fontSize: 10, color: fg.withValues(alpha: .7)),
              ),
              if (mine && !deleted) ...<Widget>[
                const SizedBox(width: 4),
                _ticks(cs, fg),
              ],
            ],
          ),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Column(
        crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: <Widget>[
          GestureDetector(
            onLongPress: onLongPress,
            child: Align(
              alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
              child: bubble,
            ),
          ),
          if (counts.isNotEmpty)
            Padding(
              padding: EdgeInsets.only(top: 3, left: mine ? 0 : 6, right: mine ? 6 : 0),
              child: Wrap(
                spacing: 4,
                children: <Widget>[
                  for (final MapEntry<String, int> e in counts.entries)
                    InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => onReact(e.key),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: cs.surface,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: msg.reactions[me] == e.key ? cs.primary : cs.outlineVariant.withValues(alpha: .4),
                          ),
                        ),
                        child: Text(
                          e.value > 1 ? '${e.key} ${e.value}' : e.key,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _highlighted(String text, Color fg) {
    final needle = highlight.trim().toLowerCase();
    if (needle.isEmpty) {
      return Text(text, style: TextStyle(fontSize: 14.5, height: 1.3, color: fg));
    }
    final lower = text.toLowerCase();
    final start = lower.indexOf(needle);
    if (start < 0) {
      return Text(text, style: TextStyle(fontSize: 14.5, height: 1.3, color: fg));
    }
    final end = start + needle.length;
    return RichText(
      text: TextSpan(
        style: TextStyle(fontSize: 14.5, height: 1.3, color: fg),
        children: <TextSpan>[
          TextSpan(text: text.substring(0, start)),
          TextSpan(
            text: text.substring(start, end),
            style: const TextStyle(backgroundColor: Color(0xFFFDE047), color: Colors.black),
          ),
          TextSpan(text: text.substring(end)),
        ],
      ),
    );
  }
}
