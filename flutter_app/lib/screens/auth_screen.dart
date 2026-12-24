import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/toast.dart';
import '../services/push_service.dart';
import '../state/app_scope.dart';
import '../widgets/ui.dart';

enum AuthMode { login, register, reset }

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final TextEditingController _email = TextEditingController();
  final TextEditingController _pw = TextEditingController();
  final TextEditingController _pw2 = TextEditingController();
  AuthMode _mode = AuthMode.login;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _pw.dispose();
    _pw2.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final scope = context.app;
    final email = _email.text.trim();
    setState(() {
      _error = null;
      _busy = true;
    });
    try {
      if (_mode == AuthMode.login) {
        await FirebaseAuth.instance.signInWithEmailAndPassword(email: email, password: _pw.text);
      } else if (_mode == AuthMode.register) {
        if (!scope.config.registrations) {
          throw StateError('Registrations are currently closed.');
        }
        if (_pw.text != _pw2.text) throw StateError('Passwords do not match.');
        final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
          email: email,
          password: _pw.text,
        );
        // Best effort: a failure here must not block the account.
        final freshUser = cred.user;
        if (freshUser != null) {
          unawaited(freshUser.sendEmailVerification().catchError((Object _) {}));
        }
      } else {
        await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
        if (!mounted) return;
        showToast('If that account exists, a reset link is on its way.');
        setState(() => _mode = AuthMode.login);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final scope = context.app;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Icon(Icons.forum_rounded, size: 60, color: cs.primary),
                  const SizedBox(height: 10),
                  Text(
                    scope.config.appName,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -.5),
                  ),
                  Text(
                    'Developed by Ghassan Bin Zia',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: cs.onSurface.withValues(alpha: .55)),
                  ),
                  const SizedBox(height: 22),
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: cs.surface,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: cs.outlineVariant.withValues(alpha: .35)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        SegmentedButton<AuthMode>(
                          segments: const <ButtonSegment<AuthMode>>[
                            ButtonSegment<AuthMode>(value: AuthMode.login, label: Text('Sign in')),
                            ButtonSegment<AuthMode>(value: AuthMode.register, label: Text('Create account')),
                          ],
                          selected: <AuthMode>{_mode == AuthMode.reset ? AuthMode.login : _mode},
                          onSelectionChanged: (Set<AuthMode> s) => setState(() {
                            _mode = s.first;
                            _error = null;
                          }),
                        ),
                        const SizedBox(height: 18),
                        if (_mode == AuthMode.reset)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Text(
                              "Enter your e-mail and we'll send a password reset link.",
                              style: TextStyle(fontSize: 13, color: cs.onSurface.withValues(alpha: .65)),
                            ),
                          ),
                        GbzField(
                          controller: _email,
                          label: 'E-mail',
                          keyboardType: TextInputType.emailAddress,
                          autofocus: false,
                        ),
                        if (_mode != AuthMode.reset)
                          GbzField(
                            controller: _pw,
                            label: 'Password',
                            obscure: true,
                          ),
                        if (_mode == AuthMode.register)
                          GbzField(
                            controller: _pw2,
                            label: 'Confirm password',
                            obscure: true,
                            helper: 'At least 6 characters.',
                          ),
                        if (_error != null)
                          Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(
                              color: cs.errorContainer.withValues(alpha: .5),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(_error!, style: TextStyle(fontSize: 13, color: cs.onErrorContainer)),
                          ),
                        BusyButton(
                          label: _mode == AuthMode.login
                              ? 'Sign in'
                              : _mode == AuthMode.register
                                  ? 'Create account'
                                  : 'Send reset link',
                          busy: _busy,
                          onPressed: _submit,
                        ),
                        TextButton(
                          onPressed: () => setState(() {
                            _mode = _mode == AuthMode.reset ? AuthMode.login : AuthMode.reset;
                            _error = null;
                          }),
                          child: Text(_mode == AuthMode.reset ? 'Back to sign in' : 'Forgot password?'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Your e-mail is only used for sign-in and is never shown to other users. '
                    'Messages are not end-to-end encrypted yet.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11.5, height: 1.4, color: cs.onSurface.withValues(alpha: .5)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Blocks the app until the sign-in e-mail is verified, because the security
/// rules refuse most writes from unverified accounts. Polls so the screen updates
/// by itself as soon as the link is opened.
class VerifyEmailScreen extends StatefulWidget {
  const VerifyEmailScreen({super.key, required this.refreshUser});

  final Future<void> Function() refreshUser;

  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  Timer? _poll;
  Timer? _cooldown;
  int _seconds = 0;

  @override
  void initState() {
    super.initState();
    _poll = Timer.periodic(const Duration(seconds: 5), (Timer _) => widget.refreshUser());
  }

  @override
  void dispose() {
    _poll?.cancel();
    _cooldown?.cancel();
    super.dispose();
  }

  Future<void> _resend() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      await user.sendEmailVerification();
      showToast('Verification e-mail sent.');
      setState(() => _seconds = 60);
      _cooldown?.cancel();
      _cooldown = Timer.periodic(const Duration(seconds: 1), (Timer t) {
        if (!mounted) {
          t.cancel();
          return;
        }
        if (_seconds <= 1) {
          t.cancel();
          setState(() => _seconds = 0);
        } else {
          setState(() => _seconds--);
        }
      });
    } catch (e) {
      failToast(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final email = FirebaseAuth.instance.currentUser?.email ?? '';
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(26),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(Icons.mark_email_read_rounded, size: 58, color: cs.primary),
                const SizedBox(height: 14),
                const Text('Verify your e-mail', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Text(
                  'We sent a link to $email. Open it and come back - this screen updates automatically.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 18),
                BusyButton(
                  label: "I've verified",
                  icon: Icons.refresh,
                  expanded: false,
                  onPressed: () async {
                    await widget.refreshUser();
                    if (!context.mounted) return;
                    final u = FirebaseAuth.instance.currentUser;
                    if (u != null && !u.emailVerified) {
                      showToast('Not verified yet. Check your inbox and spam folder.', error: true);
                    }
                  },
                ),
                const SizedBox(height: 4),
                TextButton(
                  onPressed: _seconds > 0 ? null : _resend,
                  child: Text(_seconds > 0 ? 'Resend in ${_seconds}s' : 'Resend e-mail'),
                ),
                TextButton(
                  onPressed: () async {
                    await PushService.unregister();
                    await FirebaseAuth.instance.signOut();
                  },
                  child: const Text('Sign out'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
