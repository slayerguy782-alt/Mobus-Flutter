import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Firebase options pre-wired to the MôBus AI Studio Firebase project.
///
/// For native Android/iOS builds, run:
///   flutterfire configure --project=enhanced-grail-p3rp2
/// to register SHA-1 certificates and generate platform-specific App IDs.
class DefaultFirebaseOptions {
  static const String firestoreDatabaseId =
      'ai-studio-mbustransportees-c0563c9e-2883-4169-86a7-f34cebcf1614';

  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      default:
        return web;
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyAveMKPq7A1rrYb-laBALkmUkiIrWeQlg0',
    appId: '1:170444402239:web:6148fe330d542747f4528a',
    messagingSenderId: '170444402239',
    projectId: 'enhanced-grail-p3rp2',
    authDomain: 'enhanced-grail-p3rp2.firebaseapp.com',
    storageBucket: 'enhanced-grail-p3rp2.firebasestorage.app',
  );

  // Replace with your Android appId from Firebase Console / `flutterfire configure`
  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyAveMKPq7A1rrYb-laBALkmUkiIrWeQlg0',
    appId: '1:170444402239:web:6148fe330d542747f4528a',
    messagingSenderId: '170444402239',
    projectId: 'enhanced-grail-p3rp2',
    storageBucket: 'enhanced-grail-p3rp2.firebasestorage.app',
  );

  // Replace with your iOS appId from Firebase Console / `flutterfire configure`
  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyAveMKPq7A1rrYb-laBALkmUkiIrWeQlg0',
    appId: '1:170444402239:web:6148fe330d542747f4528a',
    messagingSenderId: '170444402239',
    projectId: 'enhanced-grail-p3rp2',
    storageBucket: 'enhanced-grail-p3rp2.firebasestorage.app',
    iosBundleId: 'ao.mobus.app',
  );
}
