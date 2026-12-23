import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../services/chat_service.dart';
import '../services/profile_service.dart';
import '../services/push_service.dart';
import 'chat_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.profile, required this.uid});
  final Map<String, dynamic> profile;
  final String uid;
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  int index = 0;

  Map<String, dynamic> get privacy => Map<String, dynamic>.from(widget.profile['privacy'] ?? ProfileService.defaultPrivacy);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    PushService.init(widget.uid);
    ProfileService.writePresence(widget.uid, privacy, true).catchError((_) {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    ProfileService.writePresence(widget.uid, privacy, state == AppLifecycleState.resumed).catchError((_) {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      ChatsTab(uid: widget.uid),
      const _NotPorted(title: 'Updates', text: 'Text statuses are implemented in the web client (src/screens/Updates.tsx). The Flutter port of this tab is still to do.'),
      const _NotPorted(title: 'Groups', text: 'Group chats are implemented in the web client (src/screens/GroupInfo.tsx) and fully covered by firestore.rules. The Flutter port of this tab is still to do.'),
      SettingsScreen(profile: widget.profile, uid: widget.uid),
    ];
    return Scaffold(
      body: AnimatedSwitcher(duration: const Duration(milliseconds: 200), child: KeyedSubtree(key: ValueKey(index), child: pages[index])),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) => setState(() => index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.chat_bubble_outline), selectedIcon: Icon(Icons.chat_bubble), label: 'Chats'),
          NavigationDestination(icon: Icon(Icons.motion_photos_on_outlined), selectedIcon: Icon(Icons.motion_photos_on), label: 'Updates'),
          NavigationDestination(icon: Icon(Icons.groups_outlined), selectedIcon: Icon(Icons.groups), label: 'Groups'),
          NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: 'Settings'),
        ],
      ),
    );
  }
}

class _NotPorted extends StatelessWidget {
  const _NotPorted({required this.title, required this.text});
  final String title;
  final String text;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: Center(child: Padding(padding: const EdgeInsets.all(32), child: Text(text, textAlign: TextAlign.center))),
      );
}

class ChatsTab extends StatefulWidget {
  const ChatsTab({super.key, required this.uid});
  final String uid;
  @override
  State<ChatsTab> createState() => _ChatsTabState();
}

class _ChatsTabState extends State<ChatsTab> {
  final Map<String, int> _delivered = {};
  String q = '';

  void _markDelivered(List<QueryDocumentSnapshot<Map<String, dynamic>>> docs) {
    for (final d in docs) {
      final data = d.data();
      final last = data['lastMessage'] as Map<String, dynamic>?;
      final at = millis(data['lastMessageAt']);
      final mine = millis((data['deliveredAt'] as Map?)?[widget.uid]);
      if (last != null && last['senderId'] != widget.uid && at > mine && at > (_delivered[d.id] ?? 0)) {
        _delivered[d.id] = at;
        ChatService.markDelivered(d.id, widget.uid).catchError((_) {});
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Chats', style: TextStyle(fontWeight: FontWeight.w800))),
      floatingActionButton: FloatingActionButton(
        onPressed: () => showModalBottomSheet(context: context, isScrollControlled: true, builder: (_) => NewChatSheet(uid: widget.uid)),
        child: const Icon(Icons.edit_outlined),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: TextField(onChanged: (v) => setState(() => q = v.toLowerCase()), decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search conversations')),
        ),
        Expanded(
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: ChatService.conversations(widget.uid),
            builder: (context, snap) {
              if (snap.hasError) {
                return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Could not load chats.\n${snap.error}\n\n(First run? Deploy firestore.indexes.json and firestore.rules.)', textAlign: TextAlign.center)));
              }
              if (!snap.hasData) return const _ChatSkeleton();
              final docs = snap.data!.docs.where((d) => d.data()['type'] == 'direct' && d.data()['lastMessage'] != null).toList();
              _markDelivered(snap.data!.docs);
              if (docs.isEmpty) {
                return const Center(child: Padding(padding: EdgeInsets.all(32), child: Text('No conversations yet.\nTap the pencil to find a friend by @username.', textAlign: TextAlign.center)));
              }
              return ListView.builder(
                itemCount: docs.length,
                itemBuilder: (context, i) => _ConvTile(doc: docs[i], me: widget.uid, query: q),
              );
            },
          ),
        ),
      ]),
    );
  }
}

class _ChatSkeleton extends StatelessWidget {
  const _ChatSkeleton();
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme.onSurface.withValues(alpha: .08);
    return ListView(
      children: List.generate(
        6,
        (_) => ListTile(
          leading: CircleAvatar(backgroundColor: c),
          title: Container(height: 12, width: 90, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(6))),
          subtitle: Container(height: 10, margin: const EdgeInsets.only(top: 6), decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(6))),
        ),
      ),
    );
  }
}

class _ConvTile extends StatelessWidget {
  const _ConvTile({required this.doc, required this.me, required this.query});
  final QueryDocumentSnapshot<Map<String, dynamic>> doc;
  final String me;
  final String query;

  @override
  Widget build(BuildContext context) {
    final d = doc.data();
    final other = (d['members'] as List).firstWhere((m) => m != me, orElse: () => me) as String;
    final unread = ((d['unread'] as Map?)?[me] ?? 0) as int;
    final last = d['lastMessage'] as Map<String, dynamic>?;
    final when = DateTime.fromMillisecondsSinceEpoch(millis(d['lastMessageAt']));
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.doc('users/$other').snapshots(),
      builder: (context, snap) {
        final u = snap.data?.data();
        final name = (u?['displayName'] as String?) ?? '…';
        final text = (last?['text'] as String?) ?? '';
        if (query.isNotEmpty && !name.toLowerCase().contains(query) && !text.toLowerCase().contains(query)) return const SizedBox.shrink();
        return ListTile(
          leading: CircleAvatar(child: Text(name.isNotEmpty ? name[0].toUpperCase() : '?')),
          title: Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(text.isEmpty ? 'Message deleted' : text, maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${when.hour.toString().padLeft(2, '0')}:${when.minute.toString().padLeft(2, '0')}', style: const TextStyle(fontSize: 11)),
            if (unread > 0) Badge(label: Text('$unread')),
          ]),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatScreen(cid: doc.id))),
        );
      },
    );
  }
}

class NewChatSheet extends StatefulWidget {
  const NewChatSheet({super.key, required this.uid});
  final String uid;
  @override
  State<NewChatSheet> createState() => _NewChatSheetState();
}

class _NewChatSheetState extends State<NewChatSheet> {
  List<QueryDocumentSnapshot<Map<String, dynamic>>> results = [];
  bool busy = false;

  Future<void> _search(String v) async {
    setState(() => busy = true);
    try {
      final r = await ProfileService.search(v);
      if (mounted) setState(() => results = r.where((d) => d.id != widget.uid && d.data()['status'] == 'active').toList());
    } catch (_) {
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(autofocus: true, onChanged: _search, decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search by @username')),
        if (busy) const LinearProgressIndicator(),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 320),
          child: ListView(
            shrinkWrap: true,
            children: results
                .map((d) => ListTile(
                      leading: CircleAvatar(child: Text((d.data()['displayName'] as String? ?? '?')[0].toUpperCase())),
                      title: Text(d.data()['displayName'] ?? ''),
                      subtitle: Text('@${d.data()['username']}'),
                      onTap: () async {
                        final nav = Navigator.of(context);
                        final cid = await ChatService.openDirect(widget.uid, d.id);
                        nav.pop();
                        nav.push(MaterialPageRoute(builder: (_) => ChatScreen(cid: cid)));
                      },
                    ))
                .toList(),
          ),
        ),
      ]),
    );
  }
}
