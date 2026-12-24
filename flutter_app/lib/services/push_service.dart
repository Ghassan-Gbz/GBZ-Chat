import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';

import '../core/nav.dart';
import '../screens/chat_screen.dart';

/// Client half of push notifications: permission, token registration, refresh and
/// deep links.
///
/// Delivering a push requires a trusted sender holding service-account
/// credentials. The Spark plan has no Cloud Functions and credentials must never
/// ship in the APK - see docs/NOTIFICATIONS_AND_E2EE.md for the free relay design.
/// Until a relay is deployed, devices register tokens correctly but no background
/// push is sent.
class PushService {
  static StreamSubscription<String>? _refreshSub;
  static StreamSubscription<RemoteMessage>? _openSub;
  static String? _token;

  static String? get token => _token;

  static Future<void> init(String uid) async {
    try {
      final fm = FirebaseMessaging.instance;
      // Android 13+ shows the POST_NOTIFICATIONS runtime prompt here.
      final settings = await fm.requestPermission();
      if (settings.authorizationStatus == AuthorizationStatus.denied) return;

      _token = await fm.getToken();
      final token = _token;
      if (token != null) await _save(uid, token);

      await _refreshSub?.cancel();
      _refreshSub = fm.onTokenRefresh.listen((String t) {
        _token = t;
        _save(uid, t);
      });

      // Deep links: tapping a notification opens its conversation.
      await _openSub?.cancel();
      _openSub = FirebaseMessaging.onMessageOpenedApp.listen(_open);
      final initial = await fm.getInitialMessage();
      if (initial != null) _open(initial);
    } catch (_) {
      // Messaging is optional: never block sign-in because of it.
    }
  }

  static void _open(RemoteMessage m) {
    final cid = m.data['conversationId'];
    if (cid is! String || cid.isEmpty) return;
    navigatorKey.currentState?.push(
      MaterialPageRoute<void>(builder: (_) => ChatScreen(cid: cid)),
    );
  }

  static Future<void> _save(String uid, String token) async {
    try {
      await FirebaseFirestore.instance.doc('users/$uid/private/fcm').set(
        <String, dynamic>{
          'tokens': FieldValue.arrayUnion(<String>[token]),
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
    } catch (_) {}
  }

  /// Call before sign-out so a logged-out device stops receiving pushes.
  static Future<void> unregister() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    await _refreshSub?.cancel();
    await _openSub?.cancel();
    final token = _token;
    if (uid != null && token != null) {
      try {
        await FirebaseFirestore.instance.doc('users/$uid/private/fcm').set(
          <String, dynamic>{
            'tokens': FieldValue.arrayRemove(<String>[token]),
          },
          SetOptions(merge: true),
        );
      } catch (_) {}
    }
    try {
      await FirebaseMessaging.instance.deleteToken();
    } catch (_) {}
    _token = null;
  }
}
