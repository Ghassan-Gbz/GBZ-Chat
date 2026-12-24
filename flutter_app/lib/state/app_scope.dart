import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/widgets.dart';

import '../models/models.dart';

/// Everything the signed-in part of the app needs, published once by app.dart.
///
/// It is installed through `MaterialApp.builder`, i.e. **above** the Navigator, so
/// pushed pages and modal bottom sheets can read it too - not only the home tree.
class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.user,
    required this.profile,
    required this.config,
    required this.authReady,
    required this.profileState,
    required this.profileError,
    required this.refreshUser,
    required this.retry,
    required super.child,
  });

  final User? user;
  final Profile? profile;
  final AppConfig config;
  final bool authReady;
  final String profileState; // loading | ready | missing | error
  final String profileError;
  final Future<void> Function() refreshUser;
  final VoidCallback retry;

  String get uid => user?.uid ?? '';
  String get email => user?.email ?? '';
  bool get emailVerified => user?.emailVerified ?? false;

  static AppScope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope is missing above this widget');
    return scope!;
  }

  static AppScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>();

  @override
  bool updateShouldNotify(AppScope oldWidget) =>
      oldWidget.user != user ||
      oldWidget.profile != profile ||
      oldWidget.config != config ||
      oldWidget.authReady != authReady ||
      oldWidget.profileState != profileState ||
      oldWidget.profileError != profileError;
}

extension AppScopeContext on BuildContext {
  AppScope get app => AppScope.of(this);
}
