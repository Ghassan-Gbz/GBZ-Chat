import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/nav.dart';
import '../core/theme_controller.dart';
import '../core/toast.dart';
import '../models/models.dart';
import '../services/profile_service.dart';
import '../services/push_service.dart';
import '../services/safety_service.dart';
import '../state/app_scope.dart';
import '../widgets/ui.dart';
import 'admin_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  int _taps = 0;
  Timer? _tapTimer;

  @override
  void dispose() {
    _tapTimer?.cancel();
    super.dispose();
  }

  /// The owner console stays hidden: seven taps on the version line. The real
  /// authorisation is the /admins/{uid} document, enforced by the rules.
  void _versionTap() {
    _tapTimer?.cancel();
    _taps++;
    _tapTimer = Timer(const Duration(seconds: 2), () => _taps = 0);
    if (_taps >= 7) {
      _taps = 0;
      pushPage(const AdminScreen());
    }
  }

  @override
  Widget build(BuildContext context) {
    final scope = context.app;
    final profile = scope.profile;
    if (profile == null) return const Scaffold(body: Loader());
    final cs = Theme.of(context).colorScheme;
    final cooldown = remainingCooldown(profile.usernameChangedAt);

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: <Widget>[
            const Text(
              'Settings',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -.5),
            ),
            const SizedBox(height: 14),
            InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => showProfileSheet(context, profile),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: cs.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: cs.outlineVariant.withValues(alpha: .35)),
                ),
                child: Row(
                  children: <Widget>[
                    Avatar(name: profile.displayName, seed: profile.id, size: 60),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            profile.displayName.isEmpty ? '@${profile.username}' : profile.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                          ),
                          Text('@${profile.username}', style: TextStyle(color: cs.primary, fontSize: 13)),
                          Text(
                            profile.bio.isEmpty ? 'Add a bio' : profile.bio,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: cs.onSurface.withValues(alpha: .6)),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right, color: cs.onSurface.withValues(alpha: .35)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            Section(
              title: 'Account',
              children: <Widget>[
                Tile(
                  icon: Icons.person_outline,
                  title: 'Edit profile',
                  subtitle: 'Display name and bio',
                  onTap: () => showProfileSheet(context, profile),
                ),
                Tile(
                  icon: Icons.alternate_email,
                  title: 'Username',
                  subtitle: cooldown > 0
                      ? 'Can be changed again in ${formatDuration(cooldown)}'
                      : 'You can change it now (30-day cooldown after)',
                  onTap: () => showUsernameSheet(context, profile),
                ),
                Tile(
                  icon: Icons.shield_outlined,
                  title: 'Account & security',
                  subtitle: scope.emailVerified ? 'E-mail verified' : 'E-mail not verified',
                  onTap: () => showAccountSheet(context, profile),
                ),
              ],
            ),
            Section(
              title: 'Preferences',
              children: <Widget>[
                ListenableBuilder(
                  listenable: themeController,
                  builder: (BuildContext _, Widget? __) => Tile(
                    icon: Icons.palette_outlined,
                    title: 'Appearance',
                    subtitle:
                        '${themeController.mode == ThemeMode.dark ? 'Dark' : 'Light'} · ${themeController.accentName}',
                    onTap: () => showAppearanceSheet(context),
                  ),
                ),
                Tile(
                  icon: Icons.visibility_outlined,
                  title: 'Privacy',
                  subtitle: 'Last seen, online, read receipts, blocked users',
                  onTap: () => showPrivacySheet(context, profile),
                ),
                Tile(
                  icon: Icons.notifications_none,
                  title: 'Notifications',
                  subtitle: 'Previews and permission',
                  onTap: () => showNotificationSheet(context, profile),
                ),
              ],
            ),
            Section(
              title: 'About',
              children: <Widget>[
                Tile(
                  icon: Icons.info_outline,
                  title: 'About ${scope.config.appName}',
                  subtitle: 'Security status & limitations',
                  onTap: () => showAboutSheet(context, scope.config.appName),
                ),
                Tile(
                  title: 'Version 1.1.0 · Developed by Ghassan Bin Zia',
                  onTap: _versionTap,
                ),
              ],
            ),
            BusyButton(
              label: 'Sign out',
              icon: Icons.logout,
              soft: true,
              onPressed: () async {
                await PushService.unregister();
                await FirebaseAuth.instance.signOut();
              },
            ),
          ],
        ),
      ),
    );
  }
}

/* ───────────────────────── profile ───────────────────────── */

Future<void> showProfileSheet(BuildContext context, Profile profile) => showGbzSheet<void>(
      context,
      title: 'Edit profile',
      builder: (BuildContext _) => _ProfileSheet(profile: profile),
    );

class _ProfileSheet extends StatefulWidget {
  const _ProfileSheet({required this.profile});

  final Profile profile;

  @override
  State<_ProfileSheet> createState() => _ProfileSheetState();
}

class _ProfileSheetState extends State<_ProfileSheet> {
  late final TextEditingController _name = TextEditingController(text: widget.profile.displayName);
  late final TextEditingController _bio = TextEditingController(text: widget.profile.bio);
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (!widget.profile.privacy.showBio) {
      ProfileService.privateBio(widget.profile.id).then((String bio) {
        if (!mounted) return;
        setState(() => _bio.text = bio);
      });
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _bio.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    final navigator = Navigator.of(context);
    try {
      await ProfileService.saveProfile(widget.profile, _name.text, _bio.text);
      if (!mounted) return;
      navigator.pop();
      showToast('Profile saved');
    } catch (e) {
      failToast(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Center(child: Avatar(name: _name.text, seed: widget.profile.id, size: 78)),
        const SizedBox(height: 14),
        GbzField(
          controller: _name,
          label: 'Display name',
          maxLength: 50,
          onChanged: (String _) => setState(() {}),
        ),
        GbzField(controller: _bio, label: 'Bio', maxLength: 200, maxLines: 3),
        Text(
          widget.profile.privacy.showBio
              ? 'Visible to other users.'
              : 'Hidden from others - kept in your private storage.',
          style: TextStyle(fontSize: 11.5, color: cs.onSurface.withValues(alpha: .6)),
        ),
        const SizedBox(height: 16),
        BusyButton(
          label: 'Save',
          busy: _busy,
          onPressed: _name.text.trim().isEmpty ? null : _save,
        ),
      ],
    );
  }
}

/* ───────────────────────── username ───────────────────────── */

Future<void> showUsernameSheet(BuildContext context, Profile profile) => showGbzSheet<void>(
      context,
      title: 'Change username',
      builder: (BuildContext _) => _UsernameSheet(profile: profile),
    );

class _UsernameSheet extends StatefulWidget {
  const _UsernameSheet({required this.profile});

  final Profile profile;

  @override
  State<_UsernameSheet> createState() => _UsernameSheetState();
}

class _UsernameSheetState extends State<_UsernameSheet> {
  late final TextEditingController _input = TextEditingController(text: widget.profile.username);
  Timer? _debounce;
  bool? _free;
  bool _busy = false;

  int get _cooldown => remainingCooldown(widget.profile.usernameChangedAt);
  bool get _same => _input.text.toLowerCase() == widget.profile.usernameLower;
  String? get _err => _same ? null : usernameError(_input.text);

  @override
  void dispose() {
    _debounce?.cancel();
    _input.dispose();
    super.dispose();
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    setState(() => _free = null);
    if (_same || usernameError(v) != null) return;
    _debounce = Timer(const Duration(milliseconds: 400), () async {
      try {
        final free = await ProfileService.usernameFree(v);
        if (mounted) setState(() => _free = free);
      } catch (_) {}
    });
  }

  Future<void> _change() async {
    setState(() => _busy = true);
    final navigator = Navigator.of(context);
    try {
      await ProfileService.changeUsername(widget.profile, _input.text.trim());
      if (!mounted) return;
      navigator.pop();
      showToast('Username updated');
    } catch (e) {
      failToast(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (_cooldown > 0) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFFD97706).withValues(alpha: .12),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          'Usernames can be changed once every 30 days. You can change yours again in '
          '${formatDuration(_cooldown)}.',
        ),
      );
    }
    final enabled = !_busy && (_same ? true : _err == null && _free == true);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        GbzField(
          controller: _input,
          label: 'New username',
          maxLength: 30,
          autofocus: true,
          onChanged: _onChanged,
          error: _err ?? (_free == false ? 'That username is taken' : null),
          helper: _free == true ? '✓ Available' : 'After changing you must wait 30 days.',
        ),
        BusyButton(
          label: 'Change username',
          busy: _busy,
          onPressed: enabled ? _change : null,
        ),
        const SizedBox(height: 8),
        Text(
          'Your old username is released immediately.',
          style: TextStyle(fontSize: 11.5, color: cs.onSurface.withValues(alpha: .55)),
        ),
      ],
    );
  }
}

/* ───────────────────────── appearance ───────────────────────── */

Future<void> showAppearanceSheet(BuildContext context) => showGbzSheet<void>(
      context,
      title: 'Appearance',
      builder: (BuildContext _) => ListenableBuilder(
        listenable: themeController,
        builder: (BuildContext context, Widget? __) {
          final cs = Theme.of(context).colorScheme;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text('Theme', style: TextStyle(fontSize: 12, color: cs.onSurface.withValues(alpha: .6))),
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Expanded(
                    child: _ThemeChoice(
                      label: 'Dark',
                      icon: Icons.dark_mode_outlined,
                      selected: themeController.mode == ThemeMode.dark,
                      onTap: () => themeController.setMode(ThemeMode.dark),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _ThemeChoice(
                      label: 'Light',
                      icon: Icons.light_mode_outlined,
                      selected: themeController.mode == ThemeMode.light,
                      onTap: () => themeController.setMode(ThemeMode.light),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text('Accent colour', style: TextStyle(fontSize: 12, color: cs.onSurface.withValues(alpha: .6))),
              const SizedBox(height: 10),
              Wrap(
                spacing: 16,
                runSpacing: 12,
                children: <Widget>[
                  for (final entry in accents.entries)
                    InkWell(
                      borderRadius: BorderRadius.circular(30),
                      onTap: () => themeController.setAccent(entry.key),
                      child: Column(
                        children: <Widget>[
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: entry.value,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: themeController.accentName == entry.key ? cs.onSurface : Colors.transparent,
                                width: 2,
                              ),
                            ),
                            child: themeController.accentName == entry.key
                                ? const Icon(Icons.check, color: Colors.white, size: 20)
                                : null,
                          ),
                          const SizedBox(height: 4),
                          Text(entry.key, style: const TextStyle(fontSize: 11)),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );

class _ThemeChoice extends StatelessWidget {
  const _ThemeChoice({required this.label, required this.icon, required this.selected, required this.onTap});

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: selected ? cs.primary : cs.outlineVariant, width: selected ? 2 : 1),
          color: selected ? cs.primary.withValues(alpha: .08) : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(icon, size: 18),
            const SizedBox(width: 8),
            Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

/* ───────────────────────── privacy ───────────────────────── */

Future<void> showPrivacySheet(BuildContext context, Profile profile) => showGbzSheet<void>(
      context,
      title: 'Privacy',
      builder: (BuildContext _) => _PrivacySheet(profile: profile),
    );

class _PrivacySheet extends StatefulWidget {
  const _PrivacySheet({required this.profile});

  final Profile profile;

  @override
  State<_PrivacySheet> createState() => _PrivacySheetState();
}

class _PrivacySheetState extends State<_PrivacySheet> {
  bool _busy = false;

  Future<void> _update(Privacy next) async {
    setState(() => _busy = true);
    try {
      await ProfileService.savePrivacy(widget.profile, next);
    } catch (e) {
      failToast(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final p = widget.profile.privacy;
    final me = context.app.uid;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _switchRow(
          context,
          'Show when I am online',
          "If off, nobody can see your online status.",
          p.showOnline,
          (bool v) => _update(p.copyWith(showOnline: v)),
        ),
        _switchRow(
          context,
          'Show my last seen',
          'If off, your last-seen time is not stored at all.',
          p.showLastSeen,
          (bool v) => _update(p.copyWith(showLastSeen: v)),
        ),
        _switchRow(
          context,
          'Read receipts',
          "If off, senders won't see blue ticks for your reads.",
          p.readReceipts,
          (bool v) => _update(p.copyWith(readReceipts: v)),
        ),
        _switchRow(
          context,
          'Show my bio to others',
          'If off, your bio is kept in private storage.',
          p.showBio,
          (bool v) => _update(p.copyWith(showBio: v)),
        ),
        const Divider(height: 26),
        Text('Blocked users', style: TextStyle(fontWeight: FontWeight.w700, color: cs.onSurface)),
        const SizedBox(height: 6),
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: SafetyService.blockedBy(me),
          builder: (BuildContext context, AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>> snap) {
            final ids = snap.data?.docs
                    .map((QueryDocumentSnapshot<Map<String, dynamic>> d) => asStr(d.data()['blocked']))
                    .where((String s) => s.isNotEmpty)
                    .toList() ??
                const <String>[];
            if (ids.isEmpty) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  "You haven't blocked anyone.",
                  style: TextStyle(fontSize: 12, color: cs.onSurface.withValues(alpha: .6)),
                ),
              );
            }
            return Column(
              children: <Widget>[
                for (final uid in ids)
                  UserTile(
                    uid: uid,
                    dense: true,
                    trailing: OutlinedButton(
                      onPressed: () async {
                        try {
                          await SafetyService.unblock(me, uid);
                          showToast('Unblocked');
                        } catch (e) {
                          failToast(e);
                        }
                      },
                      child: const Text('Unblock'),
                    ),
                  ),
              ],
            );
          },
        ),
        if (_busy) const Padding(padding: EdgeInsets.only(top: 10), child: LinearProgressIndicator(minHeight: 2)),
      ],
    );
  }

  Widget _switchRow(BuildContext context, String title, String subtitle, bool value, ValueChanged<bool> onChanged) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 11.5, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .6)),
                ),
              ],
            ),
          ),
          Switch(value: value, onChanged: _busy ? null : onChanged),
        ],
      ),
    );
  }
}

/* ───────────────────────── notifications ───────────────────────── */

Future<void> showNotificationSheet(BuildContext context, Profile profile) => showGbzSheet<void>(
      context,
      title: 'Notifications',
      builder: (BuildContext _) => _NotificationSheet(profile: profile),
    );

class _NotificationSheet extends StatefulWidget {
  const _NotificationSheet({required this.profile});

  final Profile profile;

  @override
  State<_NotificationSheet> createState() => _NotificationSheetState();
}

class _NotificationSheetState extends State<_NotificationSheet> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest.withValues(alpha: .4),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              FutureBuilder<NotificationSettings>(
                future: FirebaseMessaging.instance.getNotificationSettings(),
                builder: (BuildContext context, AsyncSnapshot<NotificationSettings> snap) {
                  final status = snap.data?.authorizationStatus;
                  final text = status == null
                      ? 'Checking permission…'
                      : status == AuthorizationStatus.authorized
                          ? 'Allowed'
                          : status == AuthorizationStatus.denied
                              ? 'Blocked in Android settings'
                              : 'Not requested yet';
                  return Text('Notification permission: $text', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5));
                },
              ),
              const SizedBox(height: 6),
              Text(
                'Background push needs an external relay holding service-account credentials. '
                'The device registers its token now, so delivery works as soon as a relay is deployed '
                '(docs/NOTIFICATIONS_AND_E2EE.md).',
                style: TextStyle(fontSize: 11.5, height: 1.45, color: cs.onSurface.withValues(alpha: .65)),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () async {
                  await FirebaseMessaging.instance.requestPermission();
                  if (mounted) setState(() {});
                },
                child: const Text('Request permission'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text('Show message preview', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                  Text(
                    'If off, notifications only say "New message".',
                    style: TextStyle(fontSize: 11.5, color: cs.onSurface.withValues(alpha: .6)),
                  ),
                ],
              ),
            ),
            Switch(
              value: widget.profile.privacy.notifyPreview,
              onChanged: _busy
                  ? null
                  : (bool v) async {
                      setState(() => _busy = true);
                      try {
                        await ProfileService.savePrivacy(
                          widget.profile,
                          widget.profile.privacy.copyWith(notifyPreview: v),
                        );
                        if (mounted) setState(() {});
                        showToast('Saved');
                      } catch (e) {
                        failToast(e);
                      } finally {
                        if (mounted) setState(() => _busy = false);
                      }
                    },
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          'Mute individual chats from the "⋮" menu in the chat list.',
          style: TextStyle(fontSize: 11.5, color: cs.onSurface.withValues(alpha: .55)),
        ),
      ],
    );
  }
}

/* ───────────────────────── account ───────────────────────── */

Future<void> showAccountSheet(BuildContext context, Profile profile) => showGbzSheet<void>(
      context,
      title: 'Account & security',
      builder: (BuildContext _) => _AccountSheet(profile: profile),
    );

class _AccountSheet extends StatefulWidget {
  const _AccountSheet({required this.profile});

  final Profile profile;

  @override
  State<_AccountSheet> createState() => _AccountSheetState();
}

class _AccountSheetState extends State<_AccountSheet> {
  final TextEditingController _password = TextEditingController();
  bool _confirming = false;
  bool _busy = false;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    setState(() => _busy = true);
    try {
      await PushService.unregister();
      await ProfileService.deleteAccount(_password.text, widget.profile);
      // RootGate reacts to the auth state change and shows the sign-in screen.
    } catch (e) {
      failToast(e);
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final email = FirebaseAuth.instance.currentUser?.email ?? '';
    final verified = FirebaseAuth.instance.currentUser?.emailVerified ?? false;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest.withValues(alpha: .4),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Sign-in e-mail (private - never shown to others)',
                style: TextStyle(fontSize: 11.5, color: cs.onSurface.withValues(alpha: .6)),
              ),
              const SizedBox(height: 2),
              Text(email, style: const TextStyle(fontWeight: FontWeight.w600)),
              Text(
                verified ? '✓ Verified' : 'Not verified',
                style: TextStyle(fontSize: 12, color: verified ? const Color(0xFF34D399) : const Color(0xFFD97706)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        if (!_confirming)
          BusyButton(
            label: 'Delete my account',
            icon: Icons.delete_outline,
            danger: true,
            onPressed: () => setState(() => _confirming = true),
          )
        else
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cs.errorContainer.withValues(alpha: .35),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: cs.error.withValues(alpha: .4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  'This permanently deletes your profile and frees your username. Messages you already '
                  'sent remain visible to other participants. Re-enter your password to confirm.',
                  style: TextStyle(fontSize: 12, color: cs.error),
                ),
                const SizedBox(height: 10),
                GbzField(
                  controller: _password,
                  label: 'Password',
                  obscure: true,
                  onChanged: (String _) => setState(() {}),
                ),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _busy ? null : () => setState(() => _confirming = false),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: BusyButton(
                        label: 'Delete forever',
                        busy: _busy,
                        danger: true,
                        onPressed: _password.text.isEmpty ? null : _delete,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/* ───────────────────────── about ───────────────────────── */

Future<void> showAboutSheet(BuildContext context, String appName) => showGbzSheet<void>(
      context,
      title: 'About $appName',
      builder: (BuildContext context) {
        final cs = Theme.of(context).colorScheme;
        final items = <List<Object>>[
          <Object>[true, 'Real accounts (Firebase Authentication) with verified e-mail'],
          <Object>[true, 'Messages stored in Firestore, protected by security rules and TLS in transit'],
          <Object>[
            false,
            'End-to-end encryption - NOT implemented yet. The Firebase project owner can technically read stored messages.'
          ],
          <Object>[
            false,
            'Background push notifications - need a free external relay (see docs). Tokens are registered.'
          ],
          <Object>[false, 'Photo / video / voice messages and statuses - need Firebase Storage (paid Blaze plan).'],
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'Developed by Ghassan Bin Zia. Real-time messaging on Firebase (Spark plan).',
              style: TextStyle(fontSize: 13, color: cs.onSurface.withValues(alpha: .75)),
            ),
            const SizedBox(height: 14),
            for (final item in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 9),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      item[0] == true ? '✓' : '✕',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: item[0] == true ? const Color(0xFF34D399) : const Color(0xFFD97706),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        item[1] as String,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.35,
                          color: item[0] == true ? null : cs.onSurface.withValues(alpha: .65),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
