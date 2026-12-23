import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'core/theme_controller.dart';
import 'screens/auth_screen.dart';
import 'screens/home_screen.dart';
import 'screens/setup_profile_screen.dart';
import 'services/push_service.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

class GbzApp extends StatelessWidget {
  const GbzApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: themeController,
      builder: (context, _) => MaterialApp(
        title: 'GBZ Chat',
        navigatorKey: navigatorKey,
        debugShowCheckedModeBanner: false,
        themeMode: themeController.mode,
        theme: buildTheme(Brightness.light, themeController.accent),
        darkTheme: buildTheme(Brightness.dark, themeController.accent),
        home: const AuthGate(),
      ),
    );
  }
}

/// Auth state -> profile state -> e-mail verification -> app.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.userChanges(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) return const Splash();
        final user = snap.data;
        if (user == null) return const AuthScreen();
        return _ProfileGate(user: user);
      },
    );
  }
}

class _ProfileGate extends StatelessWidget {
  const _ProfileGate({required this.user});
  final User user;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.doc('users/${user.uid}').snapshots(),
      builder: (context, snap) {
        if (snap.hasError) {
          return Splash(message: 'Could not load your profile.\n${snap.error}', showActions: true);
        }
        if (!snap.hasData) return const Splash();
        final doc = snap.data!;
        if (!doc.exists) return const SetupProfileScreen();
        final data = doc.data()!;
        final status = data['status'] as String? ?? 'active';
        if (status != 'active') {
          return Splash(message: 'Your account is $status.\n${data['statusReason'] ?? ''}', showActions: true);
        }
        if (!user.emailVerified) return const VerifyEmailScreen();
        return HomeScreen(profile: data, uid: user.uid);
      },
    );
  }
}

/// Never spins forever: after 12 s it offers sign-out / retry.
class Splash extends StatefulWidget {
  const Splash({super.key, this.message, this.showActions = false});
  final String? message;
  final bool showActions;
  @override
  State<Splash> createState() => _SplashState();
}

class _SplashState extends State<Splash> {
  bool slow = false;
  Timer? t;
  @override
  void initState() {
    super.initState();
    t = Timer(const Duration(seconds: 12), () => mounted ? setState(() => slow = true) : null);
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final msg = widget.message ?? (slow ? 'Taking longer than expected. Check your connection.' : null);
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.chat_bubble_rounded, size: 56, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 16),
            if (msg == null) const CircularProgressIndicator() else Text(msg, textAlign: TextAlign.center),
            if (widget.showActions || slow) ...[
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () async {
                  await PushService.unregister();
                  await FirebaseAuth.instance.signOut();
                },
                child: const Text('Sign out'),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}
