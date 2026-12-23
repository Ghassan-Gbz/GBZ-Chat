import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/profile_service.dart';

class SetupProfileScreen extends StatefulWidget {
  const SetupProfileScreen({super.key});
  @override
  State<SetupProfileScreen> createState() => _SetupProfileScreenState();
}

class _SetupProfileScreenState extends State<SetupProfileScreen> {
  final _username = TextEditingController();
  final _name = TextEditingController();
  Timer? _debounce;
  bool? free;
  bool busy = false;
  String? error;

  void _onChanged(String v) {
    _debounce?.cancel();
    setState(() {
      free = null;
      error = usernameError(v);
    });
    if (error != null) return;
    _debounce = Timer(const Duration(milliseconds: 400), () async {
      try {
        final f = await ProfileService.usernameFree(v);
        if (mounted) setState(() => free = f);
      } catch (_) {}
    });
  }

  Future<void> _save() async {
    setState(() => busy = true);
    try {
      await ProfileService.createProfile(FirebaseAuth.instance.currentUser!.uid, _username.text.trim(), _name.text);
    } on FirebaseException catch (e) {
      setState(() => error = e.code == 'permission-denied' ? 'That username is taken (or rules are not published).' : e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ok = error == null && free == true && _username.text.isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: const Text('Choose your identity')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Pick a unique username. Your e-mail is never shown to other users.'),
          const SizedBox(height: 16),
          TextField(
            controller: _username,
            onChanged: _onChanged,
            maxLength: 30,
            decoration: InputDecoration(
              labelText: 'Username',
              prefixText: '@',
              errorText: error ?? (free == false ? 'Username is taken' : null),
              helperText: free == true ? 'Available' : '3-30 chars, letters/numbers/_, starts with a letter',
            ),
          ),
          const SizedBox(height: 12),
          TextField(controller: _name, maxLength: 50, decoration: const InputDecoration(labelText: 'Display name')),
          const SizedBox(height: 12),
          FilledButton(onPressed: ok && !busy ? _save : null, child: busy ? const CircularProgressIndicator() : const Text('Continue')),
          TextButton(onPressed: () => FirebaseAuth.instance.signOut(), child: const Text('Sign out')),
        ]),
      ),
    );
  }
}
