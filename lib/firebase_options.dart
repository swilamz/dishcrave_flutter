import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Config for the dishcrave-app Firebase project.
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError('Firebase is not configured for web.');
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      default:
        throw UnsupportedError(
          'Firebase is not configured for this platform.',
        );
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyBAWugJiS_qR8_jBT85CRzTqpspK7faYIg',
    appId: '1:1056700698090:android:d159735a360c1955177693',
    messagingSenderId: '1056700698090',
    projectId: 'dishcrave-app',
    storageBucket: 'dishcrave-app.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyCDv1Zq4DLsiWQeNyRuFIV8cagFnrzqalw',
    appId: '1:1056700698090:ios:c52a27e2603a7fd2177693',
    messagingSenderId: '1056700698090',
    projectId: 'dishcrave-app',
    storageBucket: 'dishcrave-app.firebasestorage.app',
    iosBundleId: 'com.dishcrave.dishcraveFlutter',
  );
}
