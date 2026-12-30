import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/call_session.dart';

/// Requests microphone (and camera for video calls) ONLY right when the user
/// starts or accepts a call, explaining why each permission is needed first.
Future<bool> requestCallPermissions(
  BuildContext context, {
  required CallType callType,
}) async {
  final needCamera = callType == CallType.video;

  final micStatus = await Permission.microphone.status;
  final camStatus = needCamera ? await Permission.camera.status : PermissionStatus.granted;

  if (micStatus.isGranted && camStatus.isGranted) {
    return true;
  }

  if (!context.mounted) return false;
  final agreed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(
        needCamera ? 'Camera & microphone needed' : 'Microphone needed',
      ),
      content: Text(
        needCamera
            ? 'To make a video call, the app needs your microphone (for your voice) '
                'and camera (for your video). Audio and video are streamed directly '
                'via WebRTC and are not recorded or saved.'
            : 'To make a voice call, the app needs your microphone so the other '
                'person can hear you. Audio is streamed via WebRTC and is not '
                'recorded or saved.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Not now'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Allow'),
        ),
      ],
    ),
  );

  if (agreed != true) return false;

  final permissions = <Permission>[
    Permission.microphone,
    if (needCamera) Permission.camera,
  ];
  final results = await permissions.request();

  final allGranted = results.values.every((status) => status.isGranted);
  if (allGranted) return true;

  final permanentlyDenied = results.values.any((s) => s.isPermanentlyDenied);
  if (permanentlyDenied && context.mounted) {
    final openSettings = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Permission disabled'),
        content: const Text(
          'Microphone or camera permission was permanently denied. '
          'Open app settings to enable it for calls.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Open Settings'),
          ),
        ],
      ),
    );
    if (openSettings == true) {
      await openAppSettings();
    }
  } else if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Call cancelled because required permissions were not granted.'),
      ),
    );
  }

  return false;
}
