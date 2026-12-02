// Firebase configuration generated from android/app/google-services.json
// and the MediGlow Firebase Realtime Database URL.
// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError(
        'DefaultFirebaseOptions have not been configured for web - '
        'MediGlow targets Android.',
      );
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are only configured for Android.',
        );
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyDTqeKzP7v8HtDUqregg-BvVQPi0Vx_5tw',
    appId: '1:871696802108:android:eb9eace31d9ff684317e39',
    messagingSenderId: '871696802108',
    projectId: 'mediglow-e4699',
    databaseURL: 'https://mediglow-e4699-default-rtdb.firebaseio.com',
    storageBucket: 'mediglow-e4699.firebasestorage.app',
  );
}
