import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../core/theme_controller.dart';
import '../services/profile_service.dart';
import '../services/push_service.dart';
import 'auth_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.profile, required this.uid});
  final Map<String, dynamic> profile;
  final String uid;

  Map<String, dynamic> get privacy => {...ProfileService.defaultPrivacy, ...Map<String, dynamic>.from(profile['privacy'] ?? {})};

  Future<void> _toggle(BuildContext c, String key, bool v) async {
    try {
      await ProfileService.setPrivacy(uid, {...privacy, key: v});
    } catch (e) {
      ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = privacy;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings', style: TextStyle(fontWeight: FontWeight.w800))),
      body: ListView(children: [
        ListTile(
          leading: CircleAvatar(radius: 28, child: Text('${profile['displayName']}'.isNotEmpty ? '${profile['displayName']}'[0].toUpperCase() : '?')),
          title: Text('${profile['displayName']}', style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text('@${profile['username']}'),
        ),
        const Divider(),
        const _Header('Appearance'),
        ListenableBuilder(
          listenable: themeController,
          builder: (context, _) => Column(children: [
            SwitchListTile(title: const Text('Dark mode'), value: themeController.mode == ThemeMode.dark, onChanged: (v) => themeController.setMode(v ? ThemeMode.dark : ThemeMode.light)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Wrap(
                spacing: 12,
                children: accents.entries
                    .map((e) => GestureDetector(
                          onTap: () => themeController.setAccent(e.key),
                          child: CircleAvatar(radius: 16, backgroundColor: e.value, child: themeController.accentName == e.key ? const Icon(Icons.check, size: 16, color: Colors.white) : null),
                        ))
                    .toList(),
              ),
            ),
          ]),
        ),
        const _Header('Privacy'),
        SwitchListTile(title: const Text('Show when I am online'), value: p['showOnline'] == true, onChanged: (v) => _toggle(context, 'showOnline', v)),
        SwitchListTile(title: const Text('Show my last seen'), subtitle: const Text('If off, it is not stored at all'), value: p['showLastSeen'] == true, onChanged: (v) => _toggle(context, 'showLastSeen', v)),
        SwitchListTile(title: const Text('Read receipts'), value: p['readReceipts'] == true, onChanged: (v) => _toggle(context, 'readReceipts', v)),
        SwitchListTile(title: const Text('Show message previews in notifications'), value: p['notifyPreview'] == true, onChanged: (v) => _toggle(context, 'notifyPreview', v)),
        const _Header('Account'),
        ListTile(leading: const Icon(Icons.logout), title: const Text('Sign out'), onTap: () async {
          await PushService.unregister();
          await FirebaseAuth.instance.signOut();
        }),
        ListTile(leading: const Icon(Icons.delete_forever, color: Colors.redAccent), title: const Text('Delete account', style: TextStyle(color: Colors.redAccent)), onTap: () => _delete(context)),
        const _Header('About'),
        const ListTile(
          leading: Icon(Icons.info_outline),
          title: Text('GBZ Chat 1.0.0'),
          subtitle: Text('Developed by Ghassan Bin Zia\n\nSecurity status: messages are protected by TLS and Firestore rules, but are NOT end-to-end encrypted yet.'),
          isThreeLine: true,
        ),
      ]),
    );
  }

  Future<void> _delete(BuildContext context) async {
    final pw = TextEditingController();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Re-enter your password to permanently delete your account and free your username.'),
          const SizedBox(height: 12),
          TextField(controller: pw, obscureText: true, decoration: const InputDecoration(labelText: 'Password')),
          const SizedBox(height: 12),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: Colors.redAccent), onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete forever')),
        ]),
      ),
    );
    if (ok != true) return;
    try {
      await PushService.unregister();
      await ProfileService.deleteAccount(pw.text);
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(authMessage(e))));
    }
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Text(text.toUpperCase(), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.primary)),
      );
}
