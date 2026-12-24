import 'package:flutter/material.dart';

import 'format.dart';

/// One messenger for the whole app so any layer (service, screen, gate) can
/// report success or failure without holding a BuildContext.
final GlobalKey<ScaffoldMessengerState> messengerKey = GlobalKey<ScaffoldMessengerState>();

void showToast(String message, {bool error = false}) {
  final messenger = messengerKey.currentState;
  if (messenger == null) return;
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: Text(message),
      behavior: SnackBarBehavior.floating,
      backgroundColor: error ? const Color(0xFFB3261E) : null,
      duration: Duration(seconds: error ? 5 : 3),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}

/// Toast for a thrown error, with the friendly message.
void failToast(Object e) => showToast(friendlyError(e), error: true);
