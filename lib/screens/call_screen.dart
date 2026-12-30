import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../models/call_session.dart';
import '../services/call_signaling_service.dart';

class CallScreen extends StatefulWidget {
  const CallScreen({
    super.key,
    required this.isDemoMode,
    required this.isCaller,
    required this.callType,
    required this.roomId,
    required this.myUid,
    required this.partnerUid,
    required this.myDisplayName,
    required this.partnerName,
    this.incomingSession,
  });

  final bool isDemoMode;
  final bool isCaller;
  final CallType callType;
  final String roomId;
  final String myUid;
  final String partnerUid;
  final String myDisplayName;
  final String partnerName;
  final CallSession? incomingSession;

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  late final ActiveCallController _controller;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _controller = ActiveCallController(
      isDemoMode: widget.isDemoMode,
      isCaller: widget.isCaller,
      callType: widget.callType,
      roomId: widget.roomId,
      myUid: widget.myUid,
      partnerUid: widget.partnerUid,
      myDisplayName: widget.myDisplayName,
    );
    _controller.addListener(_onCallStateChanged);
    _controller.initialize(incomingSession: widget.incomingSession);
  }

  void _onCallStateChanged() {
    if (!mounted) return;
    final state = _controller.state;
    if ((state == CallUiState.declined || state == CallUiState.ended) && !_closing) {
      _closing = true;
      final text = state == CallUiState.declined ? 'Call declined.' : 'Call ended.';
      Timer(const Duration(milliseconds: 900), () {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(text)),
        );
        Navigator.of(context).maybePop();
      });
    }
    setState(() {});
  }

  Future<void> _handleHangup() async {
    if (_closing) return;
    _closing = true;
    await _controller.endCall();
    if (mounted) {
      Navigator.of(context).maybePop();
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onCallStateChanged);
    _controller.dispose();
    super.dispose();
  }

  String _statusLabel() {
    switch (_controller.state) {
      case CallUiState.idle:
      case CallUiState.calling:
        return widget.isDemoMode ? 'Calling (Preview)...' : 'Calling...';
      case CallUiState.connecting:
        return 'Connecting...';
      case CallUiState.connected:
        return widget.isDemoMode
            ? 'Connected (Preview) • ${_controller.formattedDuration}'
            : _controller.formattedDuration;
      case CallUiState.reconnecting:
        return 'Reconnecting...';
      case CallUiState.failed:
        return 'Connection failed';
      case CallUiState.declined:
        return 'Call declined';
      case CallUiState.ended:
        return 'Call ended';
    }
  }

  @override
  Widget build(BuildContext context) {
    final isVideo = widget.callType == CallType.video;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _handleHangup();
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF0F172A),
        body: SafeArea(
          child: Stack(
            children: [
              // Remote video background or voice call center UI
              if (isVideo && _controller.hasRemoteVideo && !widget.isDemoMode)
                Positioned.fill(
                  child: RTCVideoView(
                    _controller.remoteRenderer,
                    objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                  ),
                )
              else
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 112,
                        height: 112,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.12),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.28),
                            width: 2,
                          ),
                        ),
                        child: Text(
                          widget.partnerName.isNotEmpty
                              ? widget.partnerName[0].toUpperCase()
                              : '?',
                          style: const TextStyle(
                            fontSize: 44,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        widget.partnerName,
                        style: const TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _statusLabel(),
                        style: TextStyle(
                          fontSize: 15,
                          color: Colors.white.withValues(alpha: 0.8),
                        ),
                      ),
                    ],
                  ),
                ),

              // Top status bar for video call
              if (isVideo)
                Positioned(
                  top: 16,
                  left: 16,
                  right: 120,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.partnerName,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          shadows: [Shadow(blurRadius: 8, color: Colors.black54)],
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _statusLabel(),
                        style: const TextStyle(
                          fontSize: 13,
                          color: Colors.white70,
                          shadows: [Shadow(blurRadius: 8, color: Colors.black54)],
                        ),
                      ),
                    ],
                  ),
                ),

              // Local picture-in-picture video preview
              if (isVideo && _controller.cameraEnabled && !widget.isDemoMode)
                Positioned(
                  top: 16,
                  right: 16,
                  width: 96,
                  height: 132,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.black45,
                        border: Border.all(color: Colors.white30),
                      ),
                      child: RTCVideoView(
                        _controller.localRenderer,
                        mirror: true,
                        objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                      ),
                    ),
                  ),
                ),

              // Optional network / TURN hint banner
              if (_controller.errorMessage != null || _controller.showTurnHint)
                Positioned(
                  left: 20,
                  right: 20,
                  bottom: 128,
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.72),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.amberAccent.withValues(alpha: 0.5)),
                    ),
                    child: Text(
                      _controller.errorMessage ??
                          'Direct connection is slow. If it fails on mobile data, add a TURN server in Settings.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ),
                ),

              // Bottom call controls bar
              Positioned(
                left: 16,
                right: 16,
                bottom: 28,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.58),
                    borderRadius: BorderRadius.circular(28),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _ControlCircle(
                        icon: _controller.muted
                            ? Icons.mic_off_rounded
                            : Icons.mic_rounded,
                        label: _controller.muted ? 'Unmute' : 'Mute',
                        active: _controller.muted,
                        onTap: _controller.toggleMute,
                      ),
                      _ControlCircle(
                        icon: _controller.speakerOn
                            ? Icons.volume_up_rounded
                            : Icons.volume_down_rounded,
                        label: 'Speaker',
                        active: _controller.speakerOn,
                        onTap: _controller.toggleSpeaker,
                      ),
                      if (isVideo) ...[
                        _ControlCircle(
                          icon: _controller.cameraEnabled
                              ? Icons.videocam_rounded
                              : Icons.videocam_off_rounded,
                          label: _controller.cameraEnabled ? 'Camera' : 'Cam off',
                          active: !_controller.cameraEnabled,
                          onTap: _controller.toggleCamera,
                        ),
                        _ControlCircle(
                          icon: Icons.cameraswitch_rounded,
                          label: 'Flip',
                          onTap: _controller.switchCamera,
                        ),
                      ],
                      _ControlCircle(
                        icon: Icons.call_end_rounded,
                        label: 'End',
                        backgroundColor: Colors.redAccent,
                        onTap: _handleHangup,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ControlCircle extends StatelessWidget {
  const _ControlCircle({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
    this.backgroundColor,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final bg = backgroundColor ??
        (active ? Colors.white : Colors.white.withValues(alpha: 0.16));
    final fg = backgroundColor != null
        ? Colors.white
        : (active ? const Color(0xFF0F172A) : Colors.white);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(30),
          child: Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(shape: BoxShape.circle, color: bg),
            child: Icon(icon, color: fg, size: 24),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          style: const TextStyle(color: Colors.white70, fontSize: 11),
        ),
      ],
    );
  }
}
