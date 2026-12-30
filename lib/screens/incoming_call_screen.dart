import 'dart:async';

import 'package:flutter/material.dart';

import '../models/call_session.dart';
import '../services/call_signaling_service.dart';

class IncomingCallScreen extends StatefulWidget {
  const IncomingCallScreen({
    super.key,
    required this.session,
    required this.onAccept,
    required this.onDecline,
  });

  final CallSession session;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  @override
  State<IncomingCallScreen> createState() => _IncomingCallScreenState();
}

class _IncomingCallScreenState extends State<IncomingCallScreen> {
  final _signaling = CallSignalingService();
  StreamSubscription<CallSession?>? _sub;
  bool _handled = false;

  @override
  void initState() {
    super.initState();
    // Auto-close if caller cancels before the callee answers.
    _sub = _signaling.watchCall(widget.session.callId).listen((updated) {
      if (!mounted || _handled) return;
      if (updated == null || updated.status != CallStatus.ringing) {
        _handled = true;
        Navigator.of(context).maybePop();
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isVideo = widget.session.isVideo;
    final caller = widget.session.callerName;

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: const Color(0xFF0F172A),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 48),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  children: [
                    Text(
                      isVideo ? 'Incoming video call' : 'Incoming voice call',
                      style: const TextStyle(color: Colors.white70, fontSize: 16),
                    ),
                    const SizedBox(height: 28),
                    Container(
                      width: 112,
                      height: 112,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.14),
                      ),
                      child: Icon(
                        isVideo ? Icons.videocam_rounded : Icons.call_rounded,
                        size: 50,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      caller,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 28,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _AnswerButton(
                      icon: Icons.call_end_rounded,
                      label: 'Decline',
                      color: Colors.redAccent,
                      onTap: () {
                        if (_handled) return;
                        _handled = true;
                        widget.onDecline();
                      },
                    ),
                    _AnswerButton(
                      icon: isVideo ? Icons.videocam_rounded : Icons.call_rounded,
                      label: 'Accept',
                      color: Colors.green,
                      onTap: () {
                        if (_handled) return;
                        _handled = true;
                        widget.onAccept();
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AnswerButton extends StatelessWidget {
  const _AnswerButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(38),
          child: Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(shape: BoxShape.circle, color: color),
            child: Icon(icon, color: Colors.white, size: 32),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          label,
          style: const TextStyle(color: Colors.white, fontSize: 14),
        ),
      ],
    );
  }
}
