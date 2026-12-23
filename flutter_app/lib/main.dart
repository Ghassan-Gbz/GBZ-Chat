import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';

import 'app.dart';
import 'core/theme_controller.dart';
import 'firebase_options.dart';

/// Runs in its own isolate when a push arrives while the app is in background.
/// The system tray shows the notification automatically for "notification" payloads.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await themeController.load();
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  } catch (e) {
    runApp(_FatalError('$e'));
    return;
  }
  runApp(const GbzApp());
}

class _FatalError extends StatelessWidget {
  const _FatalError(this.message);
  final String message;
  @override
  Widget build(BuildContext context) => MaterialApp(
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('Could not start GBZ Chat.\n\n$message', textAlign: TextAlign.center),
            ),
          ),
        ),
      );
}
