import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

/// Firebase project `dan-d-collection`, copied from android/app/google-services.json and
/// ios/Runner/GoogleService-Info.plist. These identify the app to Firebase; they aren't secrets.
/// Only used for push notifications (Firebase Cloud Messaging).
class DefaultFirebaseOptions {
  DefaultFirebaseOptions._();

  /// Null on platforms without push here (web build, desktop, tests).
  static FirebaseOptions? get currentPlatform {
    if (kIsWeb) return null;
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => android,
      TargetPlatform.iOS => ios,
      _ => null,
    };
  }

  static const android = FirebaseOptions(
    apiKey: 'AIzaSyCJeii1zluXhpLvowulLCaFAOUW8flmsvc',
    appId: '1:361214476984:android:9050b894589620fdac2a4d',
    messagingSenderId: '361214476984',
    projectId: 'dan-d-collection',
    storageBucket: 'dan-d-collection.firebasestorage.app',
  );

  static const ios = FirebaseOptions(
    apiKey: 'AIzaSyCwJS88Fr4pyeziMMT_mH4ZUIW7ZRrk_sc',
    appId: '1:361214476984:ios:bd05b47913eb31e4ac2a4d',
    messagingSenderId: '361214476984',
    projectId: 'dan-d-collection',
    storageBucket: 'dan-d-collection.firebasestorage.app',
    iosBundleId: 'com.dandcollection.app',
  );
}
