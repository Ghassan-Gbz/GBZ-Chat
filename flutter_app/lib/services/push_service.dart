import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';

import '../app.dart';
import '../screens/chat_screen.dart';

/// Client half of push notifications: permission, token registration, refresh, deep links.
///
/// Delivering a push requires a TRUSTED sender holding Firebase service-account
/// credentials. Spark has no Cloud Functions, and credentials must never ship in the
/// APK - see docs/NOTIFICATIONS_AND_E2EE.md for the free relay architecture. Until a relay is
/// deployed, devices register tokens correctly but no background push is sent.
class PushService {
  static StreamSubscription<String>? _refreshSub;
  static StreamSubscription<RemoteMessage>? _openSub;
  static String? _token;

  static Future<void> init(String uid) async {
    final fm = FirebaseMessaging.instance;
    // Android 13+ shows the POST_NOTIFICATIONS runtime prompt here.
    final settings = await fm.requestPermission();
    if (settings.authorizationStatus == AuthorizationStatus.denied) return;

    _token = await fm.getToken();
    if (_token != null) await _save(uid, _token!);
    await _refreshSub?.cancel();
    _refreshSub = fm.onTokenRefresh.listen((t) {
      _token = t;
      _save(uid, t);
    });

    // Deep links: tapping a notification opens its conversation.
    await _openSub?.cancel();
    _openSub = FirebaseMessaging.onMessageOpenedApp.listen(_open);
    final initial = await fm.getInitialMessage();
    if (initial != null) _open(initial);
  }

  static void _open(RemoteMessage m) {
    final cid = m.data['conversationId'] as String?;
    if (cid == null) return;
    navigatorKey.currentState?.push(MaterialPageRoute(builder: (_) => ChatScreen(cid: cid)));
  }

  static Future<void> _save(String uid, String token) => FirebaseFirestore.instance.doc('users/$uid/private/fcm').set({
        'tokens': FieldValue.arrayUnion([token]),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

  /// Call before sign-out so a logged-out device stops receiving pushes.
  static Future<void> unregister() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    await _refreshSub?.cancel();
    await _openSub?.cancel();
    if (uid != null && _token != null) {
      try {
        await FirebaseFirestore.instance.doc('users/$uid/private/fcm').set({
          'tokens': FieldValue.arrayRemove([_token]),
        }, SetOptions(merge: true));
      } catch (_) {}
    }
    try {
      await FirebaseMessaging.instance.deleteToken();
    } catch (_) {}
  }
}
