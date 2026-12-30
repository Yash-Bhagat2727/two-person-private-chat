# Two-Person Private Communication App (MVP)

Flutter + Firebase starter implementation built from your **Two-Person Private Communication App — Project Blueprint**.

## What is already built

- **Flutter app (`lib/`)**
  - **Welcome Screen**: honest privacy & encryption disclosures, informed acknowledgment checkbox, and a **UI Preview Mode** (sample data) so you can explore every screen before configuring Firebase.
  - **Sign-In / Create Account** (`lib/screens/auth_screen.dart`): Firebase Authentication with email/password.
  - **Two-Person Invite & Approval Flow** (`lib/screens/room_gate_screen.dart`):
    - Account 1 creates a private room and gets an 8-character invite code.
    - Account 2 enters the code to request entry (cannot read the room until approved).
    - Account 1 explicitly approves or declines Account 2.
  - **One-to-One Chat** (`lib/screens/chat_screen.dart`):
    - Real-time text messaging with timestamps and sent/read ticks.
    - Visible active expiry banner (`Off`, `1 hour`, `24 hours`, `7 days`).
    - Long-press actions: **Reply**, **Copy text**, **Delete for me**, and **Delete for both** (clearly distinguished with confirmation).
  - **Settings & Safety** (`lib/screens/settings_screen.dart`):
    - Display name edit, visible expiry setting, notification preview privacy toggle, optional TURN server configuration, Privacy & Data Notice, **Disconnect / Block**, **Sign Out**, and **Delete Account & Data** flow (with password re-authentication).
  - **Voice & Video Calls (WebRTC)** (`lib/screens/call_screen.dart`, `lib/screens/incoming_call_screen.dart`, `lib/services/call_signaling_service.dart`):
    - One-to-one voice and video calls using `flutter_webrtc` with short-lived Firestore signaling under `calls/{callId}` (auto-cleaned after call ends).
    - Mute, Speaker, Camera on/off, Switch camera, and End call controls.
    - Just-in-time microphone/camera permission rationale dialog before starting or accepting a call.
    - Default Google STUN servers plus optional custom TURN relay configuration in Settings.
  - **Returning-user auto-open**: Privacy disclosure is shown once; reopening the app jumps straight into the saved session and existing two-person chat room.
- **Backend Security & Expiry**
  - `firestore.rules`: strictly enforces **only two approved user IDs**, denies room listing, validates expiry timestamps against room settings, prevents spoofing `senderId`, and blocks writes on disconnected/blocked rooms.
  - `storage.rules`: default-deny until optional image sharing is added later.
  - `functions/src/index.ts`: scheduled `cleanupExpiredMessages` Cloud Function (runs every 15 minutes) + `requestAccountDataDeletion` callable function.
  - `firestore.indexes.json`: native Firestore **TTL policy** on `expiresAt` for automatic server-side cleanup.
  - `firebase-tests/rules.test.mjs`: automated security rule tests checking authorized pair access and denying a 3rd unauthorized account (`eve`).

## Honest privacy & security limits

- This app is **not** invisible and cannot hide activity from the device OS or other people using the device.
- **No app can prevent screenshots, screen recordings, notification previews, device backups, or copied text.** Message expiry is a convenience feature, not a guarantee of secrecy.
- Firebase provides **HTTPS/TLS transport encryption** and server-side access rules—this is **not** true end-to-end encryption (E2EE).
- Message content is never logged to analytics or debug logs.

## Setup steps (what you need to install & run)

### 1. Install Flutter & Android Studio
1. Install the **Flutter SDK** (stable channel): https://docs.flutter.dev/get-started/install/windows
2. Install **Android Studio** (Android SDK, emulator, and build tools).
3. Verify your setup:
   ```powershell
   flutter doctor
   ```

### 2. Run the UI Preview right now (no Firebase needed)
```powershell
flutter pub get
flutter run
```
On the Welcome screen, check the disclosure box and tap **Try UI Preview (Sample Data)**.

### 3. Connect your Firebase project (for real two-user chat)
1. Create a project at https://console.firebase.google.com/
2. Enable **Authentication → Email/Password** and **Cloud Firestore**.
3. Install Firebase CLI and FlutterFire CLI:
   ```powershell
   npm install -g firebase-tools
   dart pub global activate flutterfire_cli
   firebase login
   flutterfire configure
   ```
4. This creates `lib/firebase_options.dart` and `android/app/google-services.json` (both are already in `.gitignore` so secrets are never committed).
5. Update `lib/main.dart` to pass `options: DefaultFirebaseOptions.currentPlatform` to `Firebase.initializeApp(...)`.
6. Deploy security rules, indexes (TTL), and expiry Cloud Functions:
   ```powershell
   cd functions
   npm install
   npm run build
   cd ..
   firebase deploy --only firestore:rules,firestore:indexes,storage:rules,functions
   ```
   *(Scheduled Cloud Functions require the Firebase Blaze plan; Firestore TTL policies and rules run on the configured database.)*

### 4. Run the Firestore security rule tests
With Java (already installed) and Firebase CLI installed:
```powershell
cd firebase-tests
npm install
cd ..
firebase emulators:exec --only firestore "npm --prefix firebase-tests test"
```

### 5. Roadmap — What comes next
- **Push notifications (FCM):** Ring/notify even when the app is completely closed in the background.
- **Optional image sharing:** Enable Firebase Storage uploads with strict size/type validation and two-person rules.
- **Release signing & testing:** Test with 2 authorized accounts + 1 unauthorized account, configure a dedicated release keystore/app icon, and build a signed APK:
  ```powershell
  flutter build apk --release
  ```
