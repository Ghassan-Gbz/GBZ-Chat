import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

String authMessage(Object e) {
  if (e is FirebaseAuthException) {
    switch (e.code) {
      case 'invalid-credential':
      case 'wrong-password':
        return 'Wrong e-mail or password.';
      case 'user-not-found':
        return 'No account with that e-mail.';
      case 'email-already-in-use':
        return 'That e-mail is already registered.';
      case 'weak-password':
        return 'Password must be at least 6 characters.';
      case 'invalid-email':
        return 'That e-mail address looks invalid.';
      case 'too-many-requests':
        return 'Too many attempts. Please wait and retry.';
      case 'network-request-failed':
        return 'Network error. Check your connection.';
      case 'requires-recent-login':
        return 'Please re-enter your password.';
      default:
        return e.message ?? e.code;
    }
  }
  return e.toString();
}

enum _Mode { login, register, reset }

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _email = TextEditingController();
  final _pw = TextEditingController();
  final _pw2 = TextEditingController();
  _Mode mode = _Mode.login;
  bool busy = false;
  String? error;

  Future<void> _submit() async {
    setState(() {
      busy = true;
      error = null;
    });
    final auth = FirebaseAuth.instance;
    try {
      final email = _email.text.trim();
      if (mode == _Mode.login) {
        await auth.signInWithEmailAndPassword(email: email, password: _pw.text);
      } else if (mode == _Mode.register) {
        if (_pw.text != _pw2.text) throw 'Passwords do not match.';
        final cred = await auth.createUserWithEmailAndPassword(email: email, password: _pw.text);
        await cred.user?.sendEmailVerification();
      } else {
        await auth.sendPasswordResetEmail(email: email);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('If that account exists, a reset link is on its way.')));
          setState(() => mode = _Mode.login);
        }
      }
    } catch (e) {
      setState(() => error = authMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Icon(Icons.chat_bubble_rounded, size: 64, color: cs.primary),
                const SizedBox(height: 8),
                Text('GBZ Chat', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
                Text('Developed by Ghassan Bin Zia', textAlign: TextAlign.center, style: TextStyle(color: cs.onSurface.withValues(alpha: .6), fontSize: 12)),
                const SizedBox(height: 24),
                SegmentedButton<_Mode>(
                  segments: const [
                    ButtonSegment(value: _Mode.login, label: Text('Sign in')),
                    ButtonSegment(value: _Mode.register, label: Text('Create account')),
                  ],
                  selected: {mode == _Mode.reset ? _Mode.login : mode},
                  onSelectionChanged: (s) => setState(() {
                    mode = s.first;
                    error = null;
                  }),
                ),
                const SizedBox(height: 16),
                TextField(controller: _email, keyboardType: TextInputType.emailAddress, autofillHints: const [AutofillHints.email], decoration: const InputDecoration(labelText: 'E-mail')),
                if (mode != _Mode.reset) ...[
                  const SizedBox(height: 12),
                  TextField(controller: _pw, obscureText: true, decoration: const InputDecoration(labelText: 'Password')),
                ],
                if (mode == _Mode.register) ...[
                  const SizedBox(height: 12),
                  TextField(controller: _pw2, obscureText: true, decoration: const InputDecoration(labelText: 'Confirm password')),
                ],
                if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(error!, style: TextStyle(color: cs.error))),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: busy ? null : _submit,
                  child: busy
                      ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : Text(mode == _Mode.login ? 'Sign in' : mode == _Mode.register ? 'Create account' : 'Send reset link'),
                ),
                TextButton(
                  onPressed: () => setState(() => mode = mode == _Mode.reset ? _Mode.login : _Mode.reset),
                  child: Text(mode == _Mode.reset ? 'Back to sign in' : 'Forgot password?'),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class VerifyEmailScreen extends StatefulWidget {
  const VerifyEmailScreen({super.key});
  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  Timer? _t;
  int cooldown = 0;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 5), (_) => _check());
  }

  Future<void> _check() async {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null) return;
    await u.reload();
    await FirebaseAuth.instance.currentUser?.getIdToken(true); // refresh email_verified claim used by the rules
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.mark_email_read_rounded, size: 56, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 12),
            Text('Verify your e-mail', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text('We sent a link to ${user?.email}. Open it and return here - this screen updates automatically.', textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(onPressed: _check, child: const Text("I've verified")),
            TextButton(
              onPressed: cooldown > 0
                  ? null
                  : () async {
                      await user?.sendEmailVerification();
                      setState(() => cooldown = 60);
                      Timer.periodic(const Duration(seconds: 1), (t) {
                        if (!mounted || cooldown <= 1) {
                          t.cancel();
                          if (mounted) setState(() => cooldown = 0);
                        } else {
                          setState(() => cooldown--);
                        }
                      });
                    },
              child: Text(cooldown > 0 ? 'Resend in ${cooldown}s' : 'Resend e-mail'),
            ),
            TextButton(onPressed: () => FirebaseAuth.instance.signOut(), child: const Text('Sign out')),
          ]),
        ),
      ),
    );
  }
}
