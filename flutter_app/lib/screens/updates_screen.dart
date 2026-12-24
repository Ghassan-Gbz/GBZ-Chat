import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/toast.dart';
import '../models/models.dart';
import '../services/chat_service.dart';
import '../services/profile_service.dart';
import '../services/status_service.dart';
import '../state/app_scope.dart';
import '../widgets/pickers.dart';
import '../widgets/ui.dart';

/// 24-hour text statuses ("Updates"): post, view, count views and delete.
class UpdatesTab extends StatefulWidget {
  const UpdatesTab({super.key});

  @override
  State<UpdatesTab> createState() => _UpdatesTabState();
}

class _UpdatesTabState extends State<UpdatesTab> {
  int _tick = 0;
  Timer? _minute;

  @override
  void initState() {
    super.initState();
    // Statuses expire on their own; this only refreshes the "1 h ago" labels.
    _minute = Timer.periodic(const Duration(minutes: 1), (Timer _) {
      if (mounted) setState(() => _tick++);
    });
  }

  @override
  void dispose() {
    _minute?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scope = context.app;
    final me = scope.uid;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Updates', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: <Widget>[
          IconButton(
            tooltip: 'New status',
            icon: const Icon(Icons.add_circle_outline),
            onPressed: () => showStatusComposer(context, me),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: StatusService.feed(me),
        builder: (BuildContext context, AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>> snap) {
          if (snap.hasError) {
            return ListView(children: <Widget>[ErrorCard(message: friendlyError(snap.error!))]);
          }
          if (!snap.hasData) return const Loader();
          final all = snap.data!.docs
              .map((QueryDocumentSnapshot<Map<String, dynamic>> d) => StatusPost.fromMap(d.id, d.data()))
              .toList();
          final grouped = StatusService.groupByAuthor(all);
          final mine = grouped[me] ?? const <StatusPost>[];
          final others = grouped.entries.where((MapEntry<String, List<StatusPost>> e) => e.key != me).toList()
            ..sort((MapEntry<String, List<StatusPost>> a, MapEntry<String, List<StatusPost>> b) {
              final aSeen = a.value.every((StatusPost s) => s.seenBy(me));
              final bSeen = b.value.every((StatusPost s) => s.seenBy(me));
              if (aSeen != bSeen) return aSeen ? 1 : -1;
              return (b.value.last.createdAt).compareTo(a.value.last.createdAt);
            });

          return ListView(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 32),
            children: <Widget>[
              InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () {
                  if (mine.isNotEmpty) {
                    _openViewer(context, me, mine);
                  } else {
                    showStatusComposer(context, me);
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                  child: Row(
                    children: <Widget>[
                      Avatar(
                        name: scope.profile?.displayName ?? '',
                        seed: me,
                        size: 48,
                        ring: mine.isNotEmpty,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            const Text('My status', style: TextStyle(fontWeight: FontWeight.w700)),
                            Text(
                              mine.isEmpty
                                  ? 'Share a text update that disappears in 24 hours'
                                  : '${mine.length} active · tap to view',
                              style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .6)),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.add_circle_outline),
                        onPressed: () => showStatusComposer(context, me),
                      ),
                    ],
                  ),
                ),
              ),
              if (mine.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
                  child: Row(
                    children: <Widget>[
                      Icon(Icons.visibility_outlined, size: 13, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .5)),
                      const SizedBox(width: 6),
                      Text(
                        'Seen by ${mine.expand((StatusPost s) => s.viewedBy).toSet().length}',
                        style: TextStyle(fontSize: 11.5, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .6)),
                      ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 14, 8, 4),
                child: Text(
                  'RECENT UPDATES',
                  style: TextStyle(
                    fontSize: 11,
                    letterSpacing: .6,
                    fontWeight: FontWeight.w700,
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .55),
                  ),
                ),
              ),
              if (others.isEmpty)
                const EmptyState(
                  icon: Icons.circle_outlined,
                  title: 'No updates yet',
                  text: 'Statuses from people you chat with appear here for 24 hours.',
                ),
              for (final entry in others)
                _AuthorRow(
                  authorId: entry.key,
                  items: entry.value,
                  me: me,
                  onOpen: () => _openViewer(context, entry.key, entry.value),
                ),
              const SizedBox(height: 16),
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 6),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Icon(Icons.hide_image_outlined, size: 16, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .5)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Photo, video and voice statuses are not available: they need Firebase Storage, '
                        'which requires the paid Blaze plan. Text statuses are fully functional.',
                        style: TextStyle(fontSize: 11.5, height: 1.45, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .6)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _openViewer(BuildContext context, String authorId, List<StatusPost> items) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (BuildContext _) => StatusViewer(authorId: authorId, items: items, me: context.app.uid),
      ),
    );
  }
}

class _AuthorRow extends StatefulWidget {
  const _AuthorRow({required this.authorId, required this.items, required this.me, required this.onOpen});

  final String authorId;
  final List<StatusPost> items;
  final String me;
  final VoidCallback onOpen;

  @override
  State<_AuthorRow> createState() => _AuthorRowState();
}

class _AuthorRowState extends State<_AuthorRow> {
  Profile? _profile;

  @override
  void initState() {
    super.initState();
    ProfileCache.fetch(widget.authorId).then((Profile? p) {
      if (mounted && p != null) setState(() => _profile = p);
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final p = _profile;
    final unseen = widget.items.any((StatusPost s) => !s.seenBy(widget.me));
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: widget.onOpen,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
        child: Row(
          children: <Widget>[
            Avatar(name: p?.displayName ?? '', seed: widget.authorId, size: 48, ring: unseen),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    p == null ? '…' : (p.displayName.isEmpty ? '@${p.username}' : p.displayName),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    '${widget.items.length} update${widget.items.length > 1 ? 's' : ''} · ${timeShort(widget.items.last.createdAt)}',
                    style: TextStyle(fontSize: 12, color: cs.onSurface.withValues(alpha: .6)),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: cs.onSurface.withValues(alpha: .35), size: 20),
          ],
        ),
      ),
    );
  }
}

/// Tiny cache so the list does not re-fetch the same author on every rebuild.
class ProfileCache {
  static final Map<String, Profile> _cache = <String, Profile>{};

  static Future<Profile?> fetch(String uid) async {
    final cached = _cache[uid];
    if (cached != null) return cached;
    final p = await ProfileService.fetch(uid);
    if (p != null) _cache[uid] = p;
    return p;
  }
}

/* ───────────────────────── viewer ───────────────────────── */

class StatusViewer extends StatefulWidget {
  const StatusViewer({super.key, required this.authorId, required this.items, required this.me});

  final String authorId;
  final List<StatusPost> items;
  final String me;

  @override
  State<StatusViewer> createState() => _StatusViewerState();
}

class _StatusViewerState extends State<StatusViewer> {
  int _index = 0;
  Timer? _timer;
  Profile? _author;

  bool get _mine => widget.authorId == widget.me;

  @override
  void initState() {
    super.initState();
    _start();
    ProfileCache.fetch(widget.authorId).then((Profile? p) {
      if (mounted && p != null) setState(() => _author = p);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _start() {
    _timer?.cancel();
    final current = widget.items[_index];
    if (!_mine && !current.seenBy(widget.me)) {
      StatusService.markViewed(current.id, widget.me).catchError((Object _) {});
    }
    _timer = Timer(const Duration(seconds: 6), _next);
  }

  void _next() {
    if (!mounted) return;
    if (_index < widget.items.length - 1) {
      setState(() => _index++);
      _start();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  void _previous() {
    if (_index == 0) return;
    setState(() => _index--);
    _start();
  }

  Future<void> _delete(StatusPost s) async {
    try {
      await StatusService.delete(s.id);
      if (!mounted) return;
      Navigator.of(context).maybePop();
      showToast('Status deleted');
    } catch (e) {
      failToast(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.items[_index];
    final bg = colorFromHex(s.color);

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Stack(
          children: <Widget>[
            Positioned.fill(
              child: Column(
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                    child: Row(
                      children: <Widget>[
                        for (var k = 0; k < widget.items.length; k++)
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 2),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: k < _index
                                    ? const LinearProgressIndicator(value: 1, minHeight: 3, color: Colors.white, backgroundColor: Colors.white24)
                                    : k == _index
                                        ? TweenAnimationBuilder<double>(
                                            key: ValueKey<String>(widget.items[k].id),
                                            tween: Tween<double>(begin: 0, end: 1),
                                            duration: const Duration(seconds: 6),
                                            builder: (BuildContext _, double v, Widget? __) => LinearProgressIndicator(
                                              value: v,
                                              minHeight: 3,
                                              color: Colors.white,
                                              backgroundColor: Colors.white24,
                                            ),
                                          )
                                        : const LinearProgressIndicator(value: 0, minHeight: 3, color: Colors.white, backgroundColor: Colors.white24),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 4, 0),
                    child: Row(
                      children: <Widget>[
                        Avatar(name: _mine ? 'Me' : '', seed: widget.authorId, size: 36),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                _mine ? 'My status' : _authorName(),
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                              ),
                              Text(
                                timeShort(s.createdAt),
                                style: const TextStyle(color: Colors.white70, fontSize: 11.5),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, color: Colors.white),
                          onPressed: () => Navigator.of(context).maybePop(),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
                        child: Text(
                          s.text,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w700, height: 1.35),
                        ),
                      ),
                    ),
                  ),
                  if (_mine)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
                      child: Row(
                        children: <Widget>[
                          const Icon(Icons.visibility_outlined, color: Colors.white, size: 18),
                          const SizedBox(width: 8),
                          Text(
                            '${s.viewedBy.length} view${s.viewedBy.length == 1 ? '' : 's'}',
                            style: const TextStyle(color: Colors.white, fontSize: 13),
                          ),
                          const Spacer(),
                          IconButton(
                            onPressed: () => _delete(s),
                            icon: const Icon(Icons.delete_outline, color: Colors.white),
                            tooltip: 'Delete status',
                          ),
                        ],
                      ),
                    )
                  else
                    const SizedBox(height: 18),
                ],
              ),
            ),
            Positioned(
              left: 0,
              top: 90,
              bottom: 70,
              width: MediaQuery.of(context).size.width / 3,
              child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: _previous),
            ),
            Positioned(
              right: 0,
              top: 90,
              bottom: 70,
              width: MediaQuery.of(context).size.width / 3,
              child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: _next),
            ),
          ],
        ),
      ),
    );
  }

  String _authorName() {
    final p = _author;
    if (p == null) return '…';
    return p.displayName.isEmpty ? '@${p.username}' : p.displayName;
  }
}

/* ───────────────────────── composer ───────────────────────── */

Future<void> showStatusComposer(BuildContext context, String me) => showGbzSheet<void>(
      context,
      title: 'New text status',
      builder: (BuildContext _) => _ComposerBody(me: me),
    );

class _ComposerBody extends StatefulWidget {
  const _ComposerBody({required this.me});

  final String me;

  @override
  State<_ComposerBody> createState() => _ComposerBodyState();
}

class _ComposerBodyState extends State<_ComposerBody> {
  final TextEditingController _text = TextEditingController();
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _convStream =
      ChatService.conversations(widget.me);
  String _color = kStatusColors.first;
  bool _selectedOnly = false;
  Set<String> _selected = <String>{};
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _post(List<String> contacts) async {
    setState(() => _busy = true);
    final navigator = Navigator.of(context);
    try {
      await StatusService.post(
        me: widget.me,
        text: _text.text,
        color: _color,
        visibleTo: _selectedOnly ? _selected.toList() : contacts,
      );
      if (!mounted) return;
      navigator.pop();
      showToast('Status posted for 24 hours');
    } catch (e) {
      failToast(e);
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _convStream,
      builder: (BuildContext context, AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>> snap) {
        final contacts = <String>{};
        for (final doc in snap.data?.docs ?? const <QueryDocumentSnapshot<Map<String, dynamic>>>[]) {
          final c = Conv.fromMap(doc.id, doc.data());
          if (c.type == 'direct' && c.members.length == 2) {
            contacts.add(c.members[0] == widget.me ? c.members[1] : c.members[0]);
          }
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: colorFromHex(_color),
                borderRadius: BorderRadius.circular(22),
              ),
              child: TextField(
                controller: _text,
                autofocus: true,
                maxLength: 700,
                maxLines: 4,
                minLines: 3,
                style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w700),
                textAlign: TextAlign.center,
                decoration: const InputDecoration(
                  hintText: "What's on your mind?",
                  hintStyle: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600),
                  border: InputBorder.none,
                  counterStyle: TextStyle(color: Colors.white70),
                  filled: false,
                ),
                onChanged: (String _) => setState(() {}),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                for (final c in kStatusColors)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => setState(() => _color = c),
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: colorFromHex(c),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _color == c ? cs.onSurface : Colors.transparent,
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                Expanded(
                  child: ChoiceChip(
                    label: Text('All my contacts (${contacts.length})', textAlign: TextAlign.center),
                    selected: !_selectedOnly,
                    onSelected: (bool _) => setState(() => _selectedOnly = false),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ChoiceChip(
                    label: const Text('Only selected', textAlign: TextAlign.center),
                    selected: _selectedOnly,
                    onSelected: (bool _) => setState(() => _selectedOnly = true),
                  ),
                ),
              ],
            ),
            if (_selectedOnly) ...<Widget>[
              const SizedBox(height: 10),
              MemberPicker(
                me: widget.me,
                selected: _selected,
                max: 499,
                onChanged: (Set<String> s) => setState(() => _selected = s),
              ),
            ],
            const SizedBox(height: 18),
            BusyButton(
              label: 'Post status',
              icon: Icons.send_rounded,
              busy: _busy,
              onPressed: _text.text.trim().isEmpty || (_selectedOnly && _selected.isEmpty)
                  ? null
                  : () => _post(contacts.toList()),
            ),
            const SizedBox(height: 8),
            Text(
              'Only the people you choose can see this. It is deleted automatically after 24 hours.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: cs.onSurface.withValues(alpha: .55)),
            ),
          ],
        );
      },
    );
  }
}
