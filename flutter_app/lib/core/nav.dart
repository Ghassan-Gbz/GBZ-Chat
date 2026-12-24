import 'package:flutter/material.dart';

/// Root navigator, used by push notification deep links so a tapped message can
/// open its conversation without a BuildContext.
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

/// Push a full-screen page from anywhere (sheet callbacks, services, deep links).
void pushPage(Widget page) {
  navigatorKey.currentState?.push(MaterialPageRoute<void>(builder: (BuildContext _) => page));
}
