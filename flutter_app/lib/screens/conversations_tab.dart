import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/nav.dart';
import '../core/toast.dart';
import '../models/models.dart';
import '../services/chat_service.dart';
import '../services/group_service.dart';
import '../services/profile_service.dart';
import '../widgets/pickers.dart';
import '../widgets/ui.dart';
import 'chat_screen.dart';

/// Chats and Groups share this tab; [kind] decides which slice to show.
class ConversationsTab extends StatefulWidget {
  const ConversationsTab({
    super.key,
    required this.kind,
    required this.me,
    required this.convs,
    required this.loading,
    required this.error,
    required this.onRetry,
  });

  final String kind; // direct | group
  final String me;
  final List<Conv> convs;
  final bool loading;
  final String? error;
  final VoidCallback onRetry;

  @override
  State<ConversationsTab> createState() => _ConversationsTabState();
}

class _ConversationsTabState extends State<ConversationsTab> {
  final TextEditingController _query = TextEditingController();
  final Map<String, Profile> _names = <String, Profile>{};
  bool _archived = false;
  String _q = '';

  bool get _isGroup => widget.kind == 'group';

  @override
  void initState() {
    super.initState();
    _loadNames();
  }

  @override
  void didUpdateWidget(covariant ConversationsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    _loadNames();
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  /// Names are only used for search and ordering; the tiles themselves stream
  /// their profile so online state stays live.
  Future<void> _loadNames() async {
    final missing = widget.convs
        .where((Conv c) => c.type == 'direct')
        .map((Conv c) => c.otherId(widget.me))
        .where((String id) => id != widget.me && !_names.containsKey(id))
        .toSet()
        .toList();
    if (missing.isEmpty) return;
    final people = await ProfileService.fetchAll(missing);
    if (!mounted || people.isEmpty) return;
    setState(() => _names.addEntries(people.map((Profile p) => MapEntry<String, Profile>(p.id, p))));
  }

  String _titleOf(Conv c) {
    if (c.isGroup) return c.name.isEmpty ? 'Group' : c.name;
    final other = _names[c.otherId(widget.me)];
    if (other != null) return other.displayName.isEmpty ? '@${other.username}' : other.displayName;
    return '…';
  }

  bool _matches(Conv c) {
    final needle = _q.trim().toLowerCase();
    if (needle.isEmpty) return true;
    if (_titleOf(c).toLowerCase().contains(needle)) return true;
    final other = c.isGroup ? null : _names[c.otherId(widget.me)];
    if (other != null && other.username.toLowerCase().contains(needle.replaceFirst('@', ''))) return true;
    return c.lastMessageText.toLowerCase().contains(needle);
  }

  void _openNew() {
    if (_isGroup) {
      showNewGroupSheet(context, widget.me);
    } else {
      showNewChatSheet(context, widget.me);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = widget.me;
    final list = widget.convs
        .where((Conv c) => c.type == widget.kind)
        .where((Conv c) => _isGroup || c.hasLastMessage)
        .where((Conv c) => c.archivedFor(me) == _archived)
        .where(_matches)
        .toList()
      ..sort((Conv a, Conv b) {
        final pinned = (b.pinnedFor(me) ? 1 : 0) - (a.pinnedFor(me) ? 1 : 0);
        if (pinned != 0) return pinned;
        return b.lastMessageAt.compareTo(a.lastMessageAt);
      });

    final archivedCount =
        widget.convs.where((Conv c) => c.type == widget.kind && c.archivedFor(me)).length;

    return Scaffold(
      appBar: AppBar(
        title: Text(_isGroup ? 'Groups' : 'Chats', style: const TextStyle(fontWeight: FontWeight.w800)),
        actions: <Widget>[
          if (_isGroup)
            IconButton(
              tooltip: 'Discover groups',
              onPressed: () => showDiscoverGroupsSheet(context, me),
              icon: const Icon(Icons.explore_outlined),
            ),
          IconButton(
            tooltip: _isGroup ? 'New group' : 'New chat',
            onPressed: _openNew,
            icon: const Icon(Icons.add_circle_outline),
          ),
          const SizedBox(width: 4),
        ],
      ),
      floatingActionButton: list.isEmpty
          ? null
          : FloatingActionButton(
              onPressed: _openNew,
              child: Icon(_isGroup ? Icons.group_add_outlined : Icons.edit_outlined),
            ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
            child: TextField(
              controller: _query,
              onChanged: (String v) => setState(() => _q = v),
              decoration: const InputDecoration(
                hintText: 'Search conversations',
                prefixIcon: Icon(Icons.search, size: 20),
                isDense: true,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: <Widget>[
                ChoiceChip(
                  label: const Text('Active'),
                  selected: !_archived,
                  onSelected: (bool _) => setState(() => _archived = false),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text(archivedCount > 0 ? 'Archived ($archivedCount)' : 'Archived'),
                  selected: _archived,
                  onSelected: (bool _) => setState(() => _archived = true),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Expanded(
            child: Builder(
              builder: (BuildContext context) {
                if (widget.error != null) {
                  return ListView(
                    children: <Widget>[
                      ErrorCard(message: widget.error!, onRetry: widget.onRetry),
                    ],
                  );
                }
                if (widget.loading && widget.convs.isEmpty) {
                  return const Loader();
                }
                if (list.isEmpty) {
                  if (_archived) {
                    return const EmptyState(icon: Icons.archive_outlined, title: 'Nothing archived');
                  }
                  if (_isGroup) {
                    return EmptyState(
                      icon: Icons.groups_outlined,
                      title: 'No groups yet',
                      text: 'Create a group or discover public ones.',
                      action: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          FilledButton(onPressed: _openNew, child: const Text('Create group')),
                          const SizedBox(width: 8),
                          OutlinedButton(
                            onPressed: () => showDiscoverGroupsSheet(context, me),
                            child: const Text('Discover'),
                          ),
                        ],
                      ),
                    );
                  }
                  return EmptyState(
                    icon: Icons.forum_outlined,
                    title: 'No conversations yet',
                    text: 'Find a friend by their @username to start a real, private chat.',
                    action: FilledButton(onPressed: _openNew, child: const Text('Start a chat')),
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(6, 4, 6, 96),
                  itemCount: list.length,
                  itemBuilder: (BuildContext context, int i) => _ConvTile(
                    conv: list[i],
                    me: me,
                    fallbackTitle: _titleOf(list[i]),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ConvTile extends StatelessWidget {
  const _ConvTile({required this.conv, required this.me, required this.fallbackTitle});

  final Conv conv;
  final String me;
  final String fallbackTitle;

  Future<void> _flag(String field, bool on) async {
    try {
      await ChatService.setFlag(conv.id, field, me, on);
    } catch (e) {
      failToast(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (conv.isGroup) return _body(context, null);
    final otherId = conv.otherId(me);
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: ProfileService.watchCached(otherId),
      builder: (BuildContext context, AsyncSnapshot<DocumentSnapshot<Map<String, dynamic>>> snap) {
        final data = snap.data?.data();
        return _body(context, data == null ? null : Profile.fromMap(otherId, data));
      },
    );
  }

  Widget _body(BuildContext context, Profile? other) {
    final cs = Theme.of(context).colorScheme;
    final title = conv.isGroup
        ? (conv.name.isEmpty ? 'Group' : conv.name)
        : (other != null ? convTitle(conv, me, other) : fallbackTitle);
    final resolvedTitle = title.isEmpty ? fallbackTitle : title;
    final unread = conv.unreadFor(me);
    final muted = conv.mutedFor(me);
    final pinned = conv.pinnedFor(me);
    final archived = conv.archivedFor(me);
    final preview = conv.hasLastMessage
        ? (conv.lastMessageText.isEmpty ? 'Message deleted' : conv.lastMessageText)
        : 'No messages yet';

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => pushPage(ChatScreen(cid: conv.id)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 2, 8),
        child: Row(
          children: <Widget>[
            Avatar(
              name: resolvedTitle,
              seed: conv.isGroup ? conv.id : (other?.id ?? conv.otherId(me)),
              size: 48,
              online: !conv.isGroup && isOnline(other),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          resolvedTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                        ),
                      ),
                      if (pinned)
                        Padding(
                          padding: const EdgeInsets.only(left: 4),
                          child: Icon(Icons.push_pin, size: 13, color: cs.onSurface.withValues(alpha: .45)),
                        ),
                      if (muted)
                        Padding(
                          padding: const EdgeInsets.only(left: 4),
                          child: Icon(Icons.notifications_off_outlined, size: 13, color: cs.onSurface.withValues(alpha: .45)),
                        ),
                      const SizedBox(width: 6),
                      Text(
                        timeShort(conv.lastMessageAt),
                        style: TextStyle(
                          fontSize: 11,
                          color: unread > 0 ? cs.primary : cs.onSurface.withValues(alpha: .5),
                          fontWeight: unread > 0 ? FontWeight.w700 : FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: <Widget>[
                      if (conv.lastMessageSenderId == me && conv.hasLastMessage)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: Icon(Icons.done, size: 14, color: cs.onSurface.withValues(alpha: .45)),
                        ),
                      Expanded(
                        child: Text(
                          preview,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13, color: cs.onSurface.withValues(alpha: .62)),
                        ),
                      ),
                      if (unread > 0)
                        Container(
                          margin: const EdgeInsets.only(left: 6),
                          constraints: const BoxConstraints(minWidth: 20),
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: muted ? cs.outlineVariant : cs.primary,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            unread > 99 ? '99+' : '$unread',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: muted ? cs.onSurface : cs.onPrimary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            PopupMenuButton<String>(
              tooltip: 'Conversation options',
              icon: Icon(Icons.more_vert, size: 18, color: cs.onSurface.withValues(alpha: .5)),
              onSelected: (String v) {
                if (v == 'pin') _flag('pinnedBy', !pinned);
                if (v == 'mute') _flag('mutedBy', !muted);
                if (v == 'archive') _flag('archivedBy', !archived);
              },
              itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
                PopupMenuItem<String>(
                  value: 'pin',
                  child: Row(children: <Widget>[
                    const Icon(Icons.push_pin, size: 16),
                    const SizedBox(width: 10),
                    Text(pinned ? 'Unpin' : 'Pin'),
                  ]),
                ),
                PopupMenuItem<String>(
                  value: 'mute',
                  child: Row(children: <Widget>[
                    const Icon(Icons.notifications_off_outlined, size: 16),
                    const SizedBox(width: 10),
                    Text(muted ? 'Unmute' : 'Mute'),
                  ]),
                ),
                PopupMenuItem<String>(
                  value: 'archive',
                  child: Row(children: <Widget>[
                    const Icon(Icons.archive_outlined, size: 16),
                    const SizedBox(width: 10),
                    Text(archived ? 'Unarchive' : 'Archive'),
                  ]),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/* ───────────────────────── new chat ───────────────────────── */

Future<void> showNewChatSheet(BuildContext context, String me) => showGbzSheet<void>(
      context,
      title: 'New chat',
      builder: (BuildContext _) => _NewChatBody(me: me),
    );

class _NewChatBody extends StatefulWidget {
  const _NewChatBody({required this.me});

  final String me;

  @override
  State<_NewChatBody> createState() => _NewChatBodyState();
}

class _NewChatBodyState extends State<_NewChatBody> {
  final TextEditingController _query = TextEditingController();
  Timer? _debounce;
  List<Profile> _results = const <Profile>[];
  bool _busy = false;
  String? _opening;

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _search(String v) {
    _debounce?.cancel();
    if (v.replaceFirst('@', '').trim().length < 2) {
      setState(() => _results = const <Profile>[]);
      return;
    }
    setState(() => _busy = true);
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final found = await ProfileService.search(v);
        if (!mounted) return;
        setState(() {
          _results = found.where((Profile p) => p.id != widget.me).toList(growable: false);
          _busy = false;
        });
      } catch (e) {
        if (!mounted) return;
        setState(() => _busy = false);
        failToast(e);
      }
    });
  }

  Future<void> _open(Profile p) async {
    setState(() => _opening = p.id);
    final navigator = Navigator.of(context);
    try {
      final cid = await ChatService.openDirect(widget.me, p.id);
      if (!mounted) return;
      navigator.pop();
      pushPage(ChatScreen(cid: cid));
    } catch (e) {
      failToast(e);
      if (mounted) setState(() => _opening = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TextField(
          controller: _query,
          autofocus: true,
          onChanged: _search,
          decoration: InputDecoration(
            hintText: 'Search by @username',
            prefixIcon: const Icon(Icons.search, size: 20),
            suffixIcon: _busy
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                : null,
          ),
        ),
        const SizedBox(height: 10),
        if (_query.text.replaceFirst('@', '').length < 2)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 22),
            child: Text(
              'Type at least 2 characters of a username to find someone.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: cs.onSurface.withValues(alpha: .6)),
            ),
          ),
        if (_query.text.replaceFirst('@', '').length >= 2 && !_busy && _results.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 22),
            child: Text(
              'No user found with that username.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: cs.onSurface.withValues(alpha: .6)),
            ),
          ),
        for (final p in _results)
          ProfileRow(
            profile: p,
            onTap: _opening == null ? () => _open(p) : null,
            trailing: _opening == p.id
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : Icon(Icons.person_add_alt_1, size: 20, color: cs.primary),
          ),
      ],
    );
  }
}

/* ───────────────────────── new group ───────────────────────── */

Future<void> showNewGroupSheet(BuildContext context, String me) => showGbzSheet<void>(
      context,
      title: 'New group',
      builder: (BuildContext _) => _NewGroupBody(me: me),
    );

class _NewGroupBody extends StatefulWidget {
  const _NewGroupBody({required this.me});

  final String me;

  @override
  State<_NewGroupBody> createState() => _NewGroupBodyState();
}

class _NewGroupBodyState extends State<_NewGroupBody> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _description = TextEditingController();
  Set<String> _members = <String>{};
  bool _isPublic = false;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (_name.text.trim().isEmpty) return;
    setState(() => _busy = true);
    final navigator = Navigator.of(context);
    try {
      final cid = await GroupService.create(
        me: widget.me,
        name: _name.text,
        description: _description.text,
        members: _members.toList(),
        isPublic: _isPublic,
      );
      if (!mounted) return;
      navigator.pop();
      showToast('Group created');
      pushPage(ChatScreen(cid: cid));
    } catch (e) {
      failToast(e);
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        GbzField(
          controller: _name,
          label: 'Group name',
          hint: 'Weekend plans',
          maxLength: 60,
          autofocus: true,
          onChanged: (String _) => setState(() {}),
        ),
        GbzField(
          controller: _description,
          label: 'Description (optional)',
          maxLength: 300,
          maxLines: 2,
        ),
        Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest.withValues(alpha: .4),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Text('Discoverable group', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                    Text(
                      'Anyone can find it and request to join. Admins approve requests.',
                      style: TextStyle(fontSize: 11.5, color: cs.onSurface.withValues(alpha: .6)),
                    ),
                  ],
                ),
              ),
              Switch(
                value: _isPublic,
                onChanged: (bool v) => setState(() => _isPublic = v),
              ),
            ],
          ),
        ),
        Text(
          'Add members (${_members.length}) - up to 99',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: cs.onSurface.withValues(alpha: .6)),
        ),
        const SizedBox(height: 6),
        MemberPicker(
          me: widget.me,
          selected: _members,
          max: 99,
          onChanged: (Set<String> s) => setState(() => _members = s),
        ),
        const SizedBox(height: 18),
        BusyButton(
          label: 'Create group',
          icon: Icons.groups,
          busy: _busy,
          onPressed: _name.text.trim().isEmpty ? null : _create,
        ),
      ],
    );
  }
}

/* ───────────────────────── discover ───────────────────────── */

Future<void> showDiscoverGroupsSheet(BuildContext context, String me) => showGbzSheet<void>(
      context,
      title: 'Discover groups',
      builder: (BuildContext _) => _DiscoverBody(me: me),
    );

class _DiscoverBody extends StatefulWidget {
  const _DiscoverBody({required this.me});

  final String me;

  @override
  State<_DiscoverBody> createState() => _DiscoverBodyState();
}

class _DiscoverBodyState extends State<_DiscoverBody> {
  final TextEditingController _filter = TextEditingController();
  List<Conv>? _groups;
  final Set<String> _asked = <String>{};
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _filter.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final groups = await GroupService.discover();
      if (!mounted) return;
      setState(() => _groups = groups);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _groups = <Conv>[];
        _error = friendlyError(e);
      });
    }
  }

  Future<void> _request(Conv g) async {
    try {
      await GroupService.requestJoin(g.id, widget.me);
      if (!mounted) return;
      setState(() => _asked.add(g.id));
      showToast('Join request sent');
    } catch (e) {
      failToast(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final groups = _groups;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TextField(
          controller: _filter,
          onChanged: (String _) => setState(() {}),
          decoration: const InputDecoration(hintText: 'Filter by name', prefixIcon: Icon(Icons.search, size: 20)),
        ),
        const SizedBox(height: 10),
        if (_error != null) ErrorCard(message: _error!, onRetry: _load),
        if (groups == null) const Padding(padding: EdgeInsets.all(24), child: Loader()),
        if (groups != null && groups.isEmpty && _error == null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text(
              'No discoverable groups right now.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: cs.onSurface.withValues(alpha: .6)),
            ),
          ),
        for (final g in (groups ?? const <Conv>[]).where(
          (Conv g) => g.name.toLowerCase().contains(_filter.text.trim().toLowerCase()),
        ))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: <Widget>[
                Avatar(name: g.name, seed: g.id, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(g.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text(
                        '${g.members.length} members${g.description.isEmpty ? '' : ' · ${g.description}'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: cs.onSurface.withValues(alpha: .6)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: _asked.contains(g.id) || g.members.contains(widget.me) ? null : () => _request(g),
                  child: Text(_asked.contains(g.id) ? 'Requested' : 'Request'),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
