import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../core/format.dart';
import '../models/models.dart';
import '../services/chat_service.dart';
import '../services/profile_service.dart';
import '../services/push_service.dart';
import '../state/app_scope.dart';
import 'conversations_tab.dart';
import 'settings_screen.dart';
import 'updates_screen.dart';

/// The signed-in shell. It owns the single conversation-list subscription and the
/// presence heartbeat, and hands both down to the tabs - one listener for the
/// whole app instead of one per screen.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.uid});

  final String uid;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  int _index = 0;
  List<Conv> _convs = const <Conv>[];
  bool _loading = true;
  String? _error;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _convSub;
  final Map<String, int> _delivered = <String, int>{};
  Timer? _heartbeat;
  Profile? _presenceProfile;
  bool _presenceStarted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _watchConversations();
    unawaited(PushService.init(widget.uid));
    // 4-minute heartbeat: keeps free-plan write usage low (see docs/KNOWN_LIMITATIONS.md).
    _heartbeat = Timer.periodic(const Duration(minutes: 4), (Timer _) {
      if (mounted) _writePresence(true);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _presenceProfile = AppScope.maybeOf(context)?.profile;
    if (!_presenceStarted && _presenceProfile != null) {
      _presenceStarted = true;
      _writePresence(true);
    }
  }

  @override
  void dispose() {
    _heartbeat?.cancel();
    _convSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _writePresence(bool online) {
    final profile = _presenceProfile;
    if (profile == null) return;
    ProfileService.writePresence(profile, online).catchError((Object _) {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _writePresence(state == AppLifecycleState.resumed);
  }

  void _watchConversations() {
    _convSub?.cancel();
    setState(() {
      _loading = true;
      _error = null;
    });
    _convSub = ChatService.conversations(widget.uid).listen(
      (QuerySnapshot<Map<String, dynamic>> snap) {
        if (!mounted) return;
        final list = snap.docs
            .map((QueryDocumentSnapshot<Map<String, dynamic>> d) => Conv.fromMap(d.id, d.data()))
            .toList(growable: false);
        setState(() {
          _convs = list;
          _loading = false;
          _error = null;
        });
        _maybeMarkDelivered(list);
      },
      onError: (Object e) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _error = friendlyError(e);
        });
      },
    );
  }

  /// Delivery receipt: this device has now received the newest message from
  /// somebody else. Written once per message, never for the initial load of a
  /// conversation whose timestamp we already acknowledged.
  void _maybeMarkDelivered(List<Conv> list) {
    for (final c in list) {
      if (!c.hasLastMessage) continue;
      if (c.lastMessageSenderId == widget.uid) continue;
      if (c.lastMessageAt <= (_delivered[c.id] ?? 0)) continue;
      if (c.lastMessageAt <= (c.deliveredAt[widget.uid] ?? 0)) continue;
      _delivered[c.id] = c.lastMessageAt;
      ChatService.markDelivered(c.id, widget.uid).catchError((Object _) {});
    }
  }

  int _unread(String type, String me) => _convs
      .where((Conv c) => c.type == type && !c.mutedFor(me))
      .fold<int>(0, (int total, Conv c) => total + c.unreadFor(me));

  @override
  Widget build(BuildContext context) {
    final scope = context.app;
    final me = scope.uid;
    final config = scope.config;

    final tabs = <_NavTab>[
      _NavTab('Chats', Icons.chat_bubble_outline, Icons.chat_bubble, _unread('direct', me)),
      if (config.statuses) const _NavTab('Updates', Icons.motion_photos_on_outlined, Icons.motion_photos_on, 0),
      if (config.groups) _NavTab('Groups', Icons.groups_outlined, Icons.groups, _unread('group', me)),
      const _NavTab('Settings', Icons.settings_outlined, Icons.settings, 0),
    ];

    final pages = <Widget>[
      ConversationsTab(
        kind: 'direct',
        me: me,
        convs: _convs,
        loading: _loading,
        error: _error,
        onRetry: _watchConversations,
      ),
      if (config.statuses) const UpdatesTab(),
      if (config.groups)
        ConversationsTab(
          kind: 'group',
          me: me,
          convs: _convs,
          loading: _loading,
          error: _error,
          onRetry: _watchConversations,
        ),
      const SettingsScreen(),
    ];

    final index = _index < tabs.length ? _index : tabs.length - 1;

    return Scaffold(
      body: IndexedStack(index: index, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (int i) => setState(() => _index = i),
        destinations: <Widget>[
          for (final t in tabs)
            NavigationDestination(
              icon: Badge(
                isLabelVisible: t.badge > 0,
                label: Text(t.badge > 99 ? '99+' : '${t.badge}'),
                child: Icon(t.icon),
              ),
              selectedIcon: Badge(
                isLabelVisible: t.badge > 0,
                label: Text(t.badge > 99 ? '99+' : '${t.badge}'),
                child: Icon(t.selected),
              ),
              label: t.label,
            ),
        ],
      ),
    );
  }
}

class _NavTab {
  const _NavTab(this.label, this.icon, this.selected, this.badge);

  final String label;
  final IconData icon;
  final IconData selected;
  final int badge;
}
