import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'app/theme.dart';
import 'firebase_options.dart';
import 'models/app_user.dart';
import 'models/private_room.dart';
import 'screens/auth_screen.dart';
import 'screens/chat_screen.dart';
import 'screens/room_gate_screen.dart';
import 'screens/welcome_screen.dart';
import 'services/app_backend.dart';
import 'services/demo_backend_service.dart';
import 'services/firebase_backend_service.dart';
import 'services/local_prefs_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  bool firebaseReady = false;
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    firebaseReady = true;
  } catch (_) {
    // Firebase isn't configured yet; the app gracefully offers Phase 2 UI Preview.
    firebaseReady = false;
  }

  final consentAccepted =
      await LocalPrefsService().getPrivacyConsentAccepted();

  runApp(
    PrivateTwoChatApp(
      firebaseReady: firebaseReady,
      initialConsentAccepted: consentAccepted,
    ),
  );
}

class PrivateTwoChatApp extends StatefulWidget {
  const PrivateTwoChatApp({
    super.key,
    required this.firebaseReady,
    this.initialConsentAccepted = false,
  });

  final bool firebaseReady;
  final bool initialConsentAccepted;

  @override
  State<PrivateTwoChatApp> createState() => _PrivateTwoChatAppState();
}

class _PrivateTwoChatAppState extends State<PrivateTwoChatApp> {
  final DemoBackendService _demoBackend = DemoBackendService();
  final LocalPrefsService _prefs = LocalPrefsService();
  AppBackend? _activeBackend;
  bool _showAuth = false;

  @override
  void initState() {
    super.initState();
    // Returning users who already accepted the privacy disclosure go straight
    // to their saved session / chat room without seeing the Welcome screen again.
    if (widget.firebaseReady && widget.initialConsentAccepted) {
      _activeBackend = FirebaseBackendService();
      _showAuth = true;
    }
  }

  @override
  void dispose() {
    _demoBackend.dispose();
    super.dispose();
  }

  Future<void> _openLiveAuth() async {
    await _prefs.setPrivacyConsentAccepted(true);
    if (!mounted) return;
    setState(() {
      _activeBackend = FirebaseBackendService();
      _showAuth = true;
    });
  }

  void _openDemoPreview() {
    _demoBackend.startPreviewSession();
    setState(() {
      _activeBackend = _demoBackend;
      _showAuth = false;
    });
  }

  void _backToWelcome() {
    setState(() {
      _activeBackend = null;
      _showAuth = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Two-Person Private Chat',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      home: _buildHome(),
    );
  }

  Widget _buildHome() {
    final backend = _activeBackend;
    if (backend == null) {
      return WelcomeScreen(
        firebaseReady: widget.firebaseReady,
        onContinueToAuth: _openLiveAuth,
        onStartPreview: _openDemoPreview,
      );
    }

    return StreamBuilder<AppUser?>(
      stream: backend.authStateChanges(),
      builder: (context, authSnapshot) {
        // Avoid flashing the Sign In screen while Firebase restores the session.
        if (authSnapshot.connectionState == ConnectionState.waiting &&
            !backend.isDemoMode) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final user = authSnapshot.data;
        if (user == null) {
          if (_showAuth || !backend.isDemoMode) {
            return AuthScreen(
              backend: backend,
              onBackToWelcome: _backToWelcome,
            );
          }
          return WelcomeScreen(
            firebaseReady: widget.firebaseReady,
            onContinueToAuth: _openLiveAuth,
            onStartPreview: _openDemoPreview,
          );
        }

        final roomId = user.activeRoomId;
        if (roomId == null || roomId.isEmpty) {
          return RoomGateScreen(
            backend: backend,
            user: user,
            room: null,
          );
        }

        return StreamBuilder<PrivateRoom?>(
          stream: backend.watchActiveRoom(roomId),
          builder: (context, roomSnapshot) {
            if (roomSnapshot.connectionState == ConnectionState.waiting) {
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }
            final room = roomSnapshot.data;
            if (room == null || !room.isActive) {
              return RoomGateScreen(
                backend: backend,
                user: user,
                room: room,
              );
            }
            return ChatScreen(
              backend: backend,
              user: user,
              room: room,
            );
          },
        );
      },
    );
  }
}
