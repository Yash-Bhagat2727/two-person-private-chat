// Template file ONLY. Do not commit real keys!
// Run `flutterfire configure` inside this project folder to generate
// `lib/firebase_options.dart` (already listed in .gitignore).

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

class DefaultFirebaseOptionsExample {
  static FirebaseOptions get android => const FirebaseOptions(
        apiKey: 'REPLACE_WITH_YOUR_ANDROID_API_KEY',
        appId: 'REPLACE_WITH_YOUR_ANDROID_APP_ID',
        messagingSenderId: 'REPLACE_WITH_YOUR_SENDER_ID',
        projectId: 'REPLACE_WITH_YOUR_PROJECT_ID',
        storageBucket: 'REPLACE_WITH_YOUR_STORAGE_BUCKET',
      );
}
