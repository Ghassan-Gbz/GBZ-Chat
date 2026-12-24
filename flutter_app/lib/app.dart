import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'core/format.dart';
import 'core/nav.dart';
import 'core/theme_controller.dart';
import 'core/toast.dart';
import 'models/models.dart';
import 'screens/auth_screen.dart';
import 'screens/home_screen.dart';
import 'screens/setup_profile_screen.dart';
import 'services/push_service.dart';
import 'state/app_scope.dart';

/// Owns auth + profile + config state for the whole app and publishes it through
/// [AppScope] above the Navigator, so any page or sheet can read it.
class GbzApp extends StatefulWidget {
  const GbzApp({super.key});

  @override
  State<GbzApp> createState() => _GbzAppState();
}

class _GbzAppState extends State<GbzApp> with WidgetsBindingObserver {
  User? _user;
  bool _authReady = false;
  Profile? _profile;
  AppConfig _config = AppConfig.defaults;
  String _profileState = 'loading';
  String _profileError = '';

  StreamSubscription<User?>? _authSub;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _profileSub;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _configSub;
  Timer? _profileTimeout;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _authSub = FirebaseAuth.instance.authStateChanges().listen((User? user) {
      if (!mounted) return;
      setState(() {
        _user = user;
        _authReady = true;
        if (user == null) {
          _profile = null;
          _profileState = 'loading';
        }
      });
      _subscribeProfile(user);
    }, onError: (Object _) {});

    // App name + feature flags are public documents (see firestore.rules).
    _configSub = FirebaseFirestore.instance.doc('app_config/public').snapshots().listen(
      (DocumentSnapshot<Map<String, dynamic>> snap) {
        if (!mounted) return;
        setState(() => _config = AppConfig.fromMap(snap.data()));
      },
      onError: (Object _) {},
    );
  }

  void _subscribeProfile(User? user) {
    _profileSub?.cancel();
    _profileTimeout?.cancel();
    if (user == null) return;

    setState(() {
      _profileState = 'loading';
      _profileError = '';
    });

    _profileTimeout = Timer(const Duration(seconds: 12), () {
      if (!mounted || _profileState != 'loading') return;
      setState(() {
        _profileState = 'error';
        _profileError = 'Timed out while loading your profile. Check your connection.';
      });
    });

    _profileSub = FirebaseFirestore.instance.doc('users/${user.uid}').snapshots().listen(
      (DocumentSnapshot<Map<String, dynamic>> snap) {
        if (!mounted) return;
        _profileTimeout?.cancel();
        final data = snap.data();
        setState(() {
          _profileError = '';
          if (data == null) {
            _profile = null;
            _profileState = 'missing';
          } else {
            _profile = Profile.fromMap(user.uid, data);
            _profileState = 'ready';
          }
        });
      },
      onError: (Object e) {
        if (!mounted) return;
        _profileTimeout?.cancel();
        setState(() {
          _profileState = 'error';
          _profileError = friendlyError(e);
        });
      },
    );
  }

  Future<void> _refreshUser() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      await user.reload();
      await user.getIdToken(true); // the email_verified claim the rules read
    } catch (_) {}
    if (!mounted) return;
    setState(() => _user = FirebaseAuth.instance.currentUser);
  }

  void _retry() {
    setState(() => _profileState = 'loading');
    _subscribeProfile(FirebaseAuth.instance.currentUser);
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _profileSub?.cancel();
    _configSub?.cancel();
    _profileTimeout?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: themeController,
      builder: (BuildContext context, Widget? _) => MaterialApp(
        title: _config.appName,
        navigatorKey: navigatorKey,
        scaffoldMessengerKey: messengerKey,
        debugShowCheckedModeBanner: false,
        themeMode: themeController.mode,
        theme: buildTheme(Brightness.light, themeController.accent),
        darkTheme: buildTheme(Brightness.dark, themeController.accent),
        // Above the Navigator: available to every route and sheet.
        builder: (BuildContext context, Widget? child) => AppScope(
          user: _user,
          profile: _profile,
          config: _config,
          authReady: _authReady,
          profileState: _profileState,
          profileError: _profileError,
          refreshUser: _refreshUser,
          retry: _retry,
          child: child ?? const SizedBox.shrink(),
        ),
        home: const Gate(),
      ),
    );
  }
}

/// auth state -> profile document -> account status -> verified e-mail -> app.
/// Each stage has a timeout, so a bad network can never leave a blank spinner.
class Gate extends StatelessWidget {
  const Gate({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = context.app;

    if (!scope.authReady) return const Splash();
    if (scope.user == null) return const AuthScreen();
    if (scope.profileState == 'loading') return const Splash();
    if (scope.profileState == 'error') {
      return Splash(message: scope.profileError, onRetry: scope.retry);
    }
    final profile = scope.profile;
    if (profile == null) return const SetupProfileScreen();
    if (!profile.isActive) return BlockedScreen(profile: profile);
    if (!scope.emailVerified) return VerifyEmailScreen(refreshUser: scope.refreshUser);
    return HomeScreen(uid: scope.uid);
  }
}

class Splash extends StatefulWidget {
  const Splash({super.key, this.message, this.onRetry});

  final String? message;
  final VoidCallback? onRetry;

  @override
  State<Splash> createState() => _SplashState();
}

class _SplashState extends State<Splash> {
  Timer? _timer;
  bool _slow = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(seconds: 12), () {
      if (mounted) setState(() => _slow = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final message = widget.message ?? (_slow ? 'Taking longer than expected. Check your connection.' : null);
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(Icons.forum_rounded, size: 56, color: cs.primary),
              const SizedBox(height: 16),
              if (message == null)
                const CircularProgressIndicator()
              else
                Text(message, textAlign: TextAlign.center),
              if (message != null || _slow) ...<Widget>[
                const SizedBox(height: 20),
                if (widget.onRetry != null)
                  FilledButton(onPressed: widget.onRetry, child: const Text('Retry')),
                TextButton(
                  onPressed: () async {
                    await PushService.unregister();
                    await FirebaseAuth.instance.signOut();
                  },
                  child: const Text('Sign out'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A suspended or banned account is locked out of the whole app - and the rules
/// refuse its writes anyway, so this is a courtesy screen, not the enforcement.
class BlockedScreen extends StatelessWidget {
  const BlockedScreen({super.key, required this.profile});

  final Profile profile;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isBanned = profile.status == 'banned';
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(isBanned ? Icons.block : Icons.pause_circle_outline, size: 56, color: cs.error),
              const SizedBox(height: 14),
              Text(
                'Your account is ${profile.status}',
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                profile.statusReason.isEmpty
                    ? 'Contact an administrator if you think this is a mistake.'
                    : profile.statusReason,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              FilledButton(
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
    );
  }
}
