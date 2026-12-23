import 'package:firebase_core/firebase_core.dart';

/// Values copied from google-services.json (project "ghassan-messenger").
/// These are public client identifiers, not secrets. Access control is done by
/// Firestore Security Rules (see /firestore.rules).
class DefaultFirebaseOptions {
  static const FirebaseOptions currentPlatform = FirebaseOptions(
    apiKey: 'AIzaSyBbjIPmQfAChalydpezlfzUl-DfWMA4j7o',
    appId: '1:657773308851:android:2b5c03523f3661fac5b9c6',
    messagingSenderId: '657773308851',
    projectId: 'ghassan-messenger',
    storageBucket: 'ghassan-messenger.firebasestorage.app',
  );
}
