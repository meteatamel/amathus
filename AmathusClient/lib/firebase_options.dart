import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show kIsWeb;

/// Web Push (VAPID) public key from Firebase Console -> Project Settings -> Cloud Messaging.
const String kWebPushVapidKey =
    'BIZ4atnJ4rFkE_29O4ENJXId8BuUbEUwPaEpRC5GkBs8APSSuW5gEZV4zPYv_amWXAVylXpgpoPCiYSWZozDU2U';

/// Firebase configuration for Amathus (project: cbn-amathus-atamel).
///
/// Web is configured directly below. When building native Android/iOS store
/// releases, drop in `google-services.json` (Android) and
/// `GoogleService-Info.plist` (iOS) or run `flutterfire configure` —
/// `Firebase.initializeApp()` will pick them up automatically.
class DefaultFirebaseOptions {
  static FirebaseOptions? get currentPlatformOrNull {
    if (kIsWeb) {
      return web;
    }
    return null;
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyB72jhjMa7a-27Bs-aSYGdCeRW88nN_OKo',
    appId: '1:652159231495:web:f8436cf05a1c13f2e1eca2',
    messagingSenderId: '652159231495',
    projectId: 'cbn-amathus-atamel',
    authDomain: 'cbn-amathus-atamel.firebaseapp.com',
    storageBucket: 'cbn-amathus-atamel.firebasestorage.app',
  );
}
