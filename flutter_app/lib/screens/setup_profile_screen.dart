import 'dart:async';

import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/toast.dart';
import '../services/profile_service.dart';
import '../state/app_scope.dart';
import '../widgets/ui.dart';

/// First run after registration: claim a unique username. The write is a batch
/// that the security rules verify, so two people can never end up with the name.
class SetupProfileScreen extends StatefulWidget {
  const SetupProfileScreen({super.key});

  @override
  State<SetupProfileScreen> createState() => _SetupProfileScreenState();
}

class _SetupProfileScreenState extends State<SetupProfileScreen> {
  final TextEditingController _username = TextEditingController();
  final TextEditingController _name = TextEditingController();
  Timer? _debounce;
  bool? _free;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _debounce?.cancel();
    _username.dispose();
    _name.dispose();
    super.dispose();
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    final err = usernameError(v);
    setState(() {
      _free = null;
      _error = err;
    });
    if (err != null || v.isEmpty) return;
    _debounce = Timer(const Duration(milliseconds: 400), () async {
      try {
        final isFree = await ProfileService.usernameFree(v);
        if (!mounted) return;
        setState(() => _free = isFree);
      } catch (_) {
        if (!mounted) return;
        setState(() => _free = null);
      }
    });
  }

  Future<void> _save() async {
    final scope = context.app;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ProfileService.createProfile(
        scope.uid,
        _username.text.trim(),
        _name.text.trim(),
      );
      if (!mounted) return;
      showToast('Welcome to GBZ Chat');
      // The users/{uid} listener in RootGate moves the app on by itself.
    } catch (e) {
      if (!mounted) return;
      final message = friendlyError(e);
      setState(() => _error = message.contains('permission') ? 'That username is taken (or the rules are not published).' : message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ok = _error == null && _free == true && _username.text.isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: const Text('Choose your identity')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'Pick a unique username. Your e-mail is never shown to other users.',
                style: TextStyle(color: cs.onSurface.withValues(alpha: .7)),
              ),
              const SizedBox(height: 20),
              GbzField(
                controller: _username,
                label: 'Username',
                hint: 'ghassan_zia',
                maxLength: 30,
                autofocus: true,
                onChanged: _onChanged,
                prefixIcon: Icons.alternate_email,
                helper: _free == null ? '3-30 characters, starts with a letter.' : null,
                error: _error ?? (_free == false ? 'That username is taken' : null),
              ),
              if (_free == true)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14, left: 4),
                  child: Row(
                    children: <Widget>[
                      Icon(Icons.check_circle, size: 16, color: cs.primary),
                      const SizedBox(width: 6),
                      Text('Available', style: TextStyle(fontSize: 12.5, color: cs.primary)),
                    ],
                  ),
                ),
              GbzField(
                controller: _name,
                label: 'Display name (optional)',
                hint: 'Ghassan Bin Zia',
                maxLength: 50,
                helper: 'Defaults to your username.',
              ),
              const SizedBox(height: 6),
              BusyButton(
                label: 'Create my profile',
                busy: _busy,
                onPressed: ok ? _save : null,
              ),
              const SizedBox(height: 16),
              Text(
                'After creating your profile you can change the username once every 30 days.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11.5, color: cs.onSurface.withValues(alpha: .5)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
