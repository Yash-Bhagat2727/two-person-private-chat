import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../models/call_session.dart';
import 'local_prefs_service.dart';

enum CallUiState {
  idle,
  calling,
  connecting,
  connected,
  reconnecting,
  failed,
  declined,
  ended,
}

/// Manages short-lived Firestore signaling (`calls/{callId}`) and WebRTC media.
/// Never logs SDP offers, answers, ICE candidates, or TURN credentials.
/// Audio and video streams are NEVER stored or recorded.
class CallSignalingService {
  CallSignalingService({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _calls => _db.collection('calls');

  Stream<CallSession?> watchIncomingCall({
    required String myUid,
    required String roomId,
  }) {
    return _calls
        .where('calleeId', isEqualTo: myUid)
        .where('status', isEqualTo: CallStatus.ringing.code)
        .snapshots()
        .map((snap) {
      final now = DateTime.now();
      for (final doc in snap.docs) {
        final session = CallSession.fromMap(doc.id, doc.data());
        if (session.roomId == roomId && !session.isStale(now)) {
          return session;
        }
      }
      return null;
    });
  }

  Stream<CallSession?> watchCall(String callId) {
    return _calls.doc(callId).snapshots().map((snap) {
      if (!snap.exists || snap.data() == null) return null;
      return CallSession.fromMap(snap.id, snap.data()!);
    });
  }

  Future<void> declineCall(String callId) async {
    try {
      await _calls.doc(callId).update({
        'status': CallStatus.declined.code,
        'endedAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {
      // Call doc may already have been cancelled/deleted by caller.
    }
    await _cleanupCallDocs(callId);
  }

  Future<void> _cleanupCallDocs(String callId) async {
    final callRef = _calls.doc(callId);
    for (final subName in const ['callerCandidates', 'calleeCandidates']) {
      try {
        final snap = await callRef.collection(subName).limit(100).get();
        if (snap.docs.isNotEmpty) {
          final batch = _db.batch();
          for (final doc in snap.docs) {
            batch.delete(doc.reference);
          }
          await batch.commit();
        }
      } catch (_) {
        // Best-effort cleanup.
      }
    }
    try {
      await callRef.delete();
    } catch (_) {
      // Best-effort cleanup.
    }
  }
}

/// Active WebRTC call controller for one voice or video call.
class ActiveCallController extends ChangeNotifier {
  ActiveCallController({
    required this.isDemoMode,
    required this.isCaller,
    required this.callType,
    required this.roomId,
    required this.myUid,
    required this.partnerUid,
    required this.myDisplayName,
    CallSignalingService? signalingService,
    FirebaseFirestore? firestore,
  })  : _signaling = signalingService ?? CallSignalingService(firestore: firestore),
        _db = firestore ?? FirebaseFirestore.instance;

  final bool isDemoMode;
  final bool isCaller;
  final CallType callType;
  final String roomId;
  final String myUid;
  final String partnerUid;
  final String myDisplayName;

  final CallSignalingService _signaling;
  final FirebaseFirestore _db;
  final LocalPrefsService _prefs = LocalPrefsService();

  final RTCVideoRenderer localRenderer = RTCVideoRenderer();
  final RTCVideoRenderer remoteRenderer = RTCVideoRenderer();

  RTCPeerConnection? _peerConnection;
  MediaStream? _localStream;
  MediaStream? _remoteStream;

  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _callSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _remoteCandSub;
  Timer? _durationTimer;
  Timer? _ringTimeoutTimer;

  final List<RTCIceCandidate> _pendingRemoteCandidates = [];
  bool _remoteDescriptionSet = false;
  bool _cleanedUp = false;
  bool _initializedRenderers = false;

  String? _callId;
  CallUiState _state = CallUiState.idle;
  bool _muted = false;
  bool _speakerOn = false;
  bool _cameraEnabled = true;
  bool _showTurnHint = false;
  int _elapsedSeconds = 0;
  String? _errorMessage;

  CallUiState get state => _state;
  bool get muted => _muted;
  bool get speakerOn => _speakerOn;
  bool get cameraEnabled => _cameraEnabled;
  bool get showTurnHint => _showTurnHint;
  int get elapsedSeconds => _elapsedSeconds;
  String? get errorMessage => _errorMessage;
  bool get hasRemoteVideo =>
      callType == CallType.video &&
      remoteRenderer.srcObject != null &&
      remoteRenderer.srcObject!.getVideoTracks().isNotEmpty;

  String get formattedDuration {
    final mins = (_elapsedSeconds ~/ 60).toString().padLeft(2, '0');
    final secs = (_elapsedSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  Future<void> initialize({CallSession? incomingSession}) async {
    _cameraEnabled = callType == CallType.video;
    _speakerOn = callType == CallType.video;

    if (isDemoMode) {
      _setState(CallUiState.calling);
      _ringTimeoutTimer = Timer(const Duration(seconds: 2), () {
        if (!_cleanedUp) {
          _setState(CallUiState.connected);
          _startDurationTimer();
        }
      });
      return;
    }

    try {
      await localRenderer.initialize();
      await remoteRenderer.initialize();
      _initializedRenderers = true;

      await _setupMediaAndPeerConnection();

      if (isCaller) {
        await _createAndPublishOffer();
      } else if (incomingSession != null) {
        await _acceptAndPublishAnswer(incomingSession);
      } else {
        throw StateError('Incoming call details missing.');
      }
    } catch (e) {
      _errorMessage = 'Could not start call. Check network and permissions.';
      _setState(CallUiState.failed);
      await _disposeConnectionOnly();
    }
  }

  Future<Map<String, dynamic>> _buildIceConfiguration() async {
    final iceServers = <Map<String, dynamic>>[
      {
        'urls': [
          'stun:stun.l.google.com:19302',
          'stun:stun1.l.google.com:19302',
        ],
      },
    ];

    final turn = await _prefs.getTurnConfig();
    if (turn.isConfigured) {
      iceServers.add({
        'urls': turn.url,
        if (turn.username.isNotEmpty) 'username': turn.username,
        if (turn.credential.isNotEmpty) 'credential': turn.credential,
      });
    }

    return {
      'iceServers': iceServers,
      'sdpSemantics': 'unified-plan',
    };
  }

  Future<void> _setupMediaAndPeerConnection() async {
    final config = await _buildIceConfiguration();
    final pc = await createPeerConnection(config);
    _peerConnection = pc;

    final constraints = <String, dynamic>{
      'audio': {
        'echoCancellation': true,
        'noiseSuppression': true,
        'autoGainControl': true,
      },
      'video': callType == CallType.video
          ? {
              'facingMode': 'user',
              'width': {'ideal': 640},
              'height': {'ideal': 480},
              'frameRate': {'ideal': 24},
            }
          : false,
    };

    final stream = await navigator.mediaDevices.getUserMedia(constraints);
    _localStream = stream;
    localRenderer.srcObject = stream;

    for (final track in stream.getTracks()) {
      await pc.addTrack(track, stream);
    }

    try {
      await Helper.setSpeakerphoneOn(_speakerOn);
    } catch (_) {
      // Some devices/emulators ignore speakerphone routing calls.
    }

    pc.onTrack = (RTCTrackEvent event) {
      if (event.streams.isNotEmpty) {
        _remoteStream = event.streams.first;
        remoteRenderer.srcObject = _remoteStream;
        notifyListeners();
      }
    };

    pc.onConnectionState = (RTCPeerConnectionState connState) {
      if (_cleanedUp) return;
      switch (connState) {
        case RTCPeerConnectionState.RTCPeerConnectionStateConnected:
          _ringTimeoutTimer?.cancel();
          _showTurnHint = false;
          _setState(CallUiState.connected);
          _startDurationTimer();
          break;
        case RTCPeerConnectionState.RTCPeerConnectionStateDisconnected:
          _showTurnHint = true;
          _setState(CallUiState.reconnecting);
          break;
        case RTCPeerConnectionState.RTCPeerConnectionStateFailed:
          _showTurnHint = true;
          _errorMessage =
              'Could not connect directly across these networks. Try adding a TURN server in Settings.';
          _setState(CallUiState.failed);
          break;
        case RTCPeerConnectionState.RTCPeerConnectionStateClosed:
          if (_state != CallUiState.declined) {
            _setState(CallUiState.ended);
          }
          break;
        default:
          break;
      }
    };
  }

  Future<void> _createAndPublishOffer() async {
    _setState(CallUiState.calling);
    final callRef = _db.collection('calls').doc();
    _callId = callRef.id;

    final pc = _peerConnection!;
    final callerCandidatesRef = callRef.collection('callerCandidates');

    pc.onIceCandidate = (RTCIceCandidate candidate) {
      if (_cleanedUp || candidate.candidate == null) return;
      callerCandidatesRef.add({
        'candidate': candidate.candidate,
        'sdpMid': candidate.sdpMid,
        'sdpMLineIndex': candidate.sdpMLineIndex,
      });
    };

    final offer = await pc.createOffer();
    await pc.setLocalDescription(offer);

    await callRef.set({
      'roomId': roomId,
      'callerId': myUid,
      'calleeId': partnerUid,
      'callerName': myDisplayName,
      'callType': callType.code,
      'status': CallStatus.ringing.code,
      'offer': {
        'type': offer.type,
        'sdp': offer.sdp,
      },
      'answer': null,
      'createdAt': FieldValue.serverTimestamp(),
      'endedAt': null,
    });

    // Timeout unanswered calls after 60 seconds.
    _ringTimeoutTimer = Timer(const Duration(seconds: 60), () {
      if (!_cleanedUp && _state == CallUiState.calling) {
        _endCallInternal(newStatus: CallStatus.missed, uiState: CallUiState.ended);
      }
    });

    _callSub = callRef.snapshots().listen((snap) async {
      if (_cleanedUp || !snap.exists || snap.data() == null) return;
      final session = CallSession.fromMap(snap.id, snap.data()!);

      if (session.status == CallStatus.declined) {
        _ringTimeoutTimer?.cancel();
        _setState(CallUiState.declined);
        await _disposeConnectionOnly();
        return;
      }
      if (session.status == CallStatus.ended || session.status == CallStatus.missed) {
        _ringTimeoutTimer?.cancel();
        _setState(CallUiState.ended);
        await _disposeConnectionOnly();
        return;
      }

      if (session.answer != null && !_remoteDescriptionSet) {
        _ringTimeoutTimer?.cancel();
        _setState(CallUiState.connecting);
        final answerDesc = RTCSessionDescription(
          session.answer!['sdp'] as String?,
          session.answer!['type'] as String?,
        );
        await pc.setRemoteDescription(answerDesc);
        _remoteDescriptionSet = true;
        await _flushPendingCandidates();
      }
    });

    _remoteCandSub = callRef.collection('calleeCandidates').snapshots().listen((snap) {
      for (final change in snap.docChanges) {
        if (change.type == DocumentChangeType.added) {
          _handleRemoteCandidate(change.doc.data());
        }
      }
    });
  }

  Future<void> _acceptAndPublishAnswer(CallSession session) async {
    _setState(CallUiState.connecting);
    _callId = session.callId;
    final callRef = _db.collection('calls').doc(session.callId);
    final pc = _peerConnection!;

    final calleeCandidatesRef = callRef.collection('calleeCandidates');
    pc.onIceCandidate = (RTCIceCandidate candidate) {
      if (_cleanedUp || candidate.candidate == null) return;
      calleeCandidatesRef.add({
        'candidate': candidate.candidate,
        'sdpMid': candidate.sdpMid,
        'sdpMLineIndex': candidate.sdpMLineIndex,
      });
    };

    if (session.offer == null) {
      throw StateError('Missing offer SDP.');
    }
    final offerDesc = RTCSessionDescription(
      session.offer!['sdp'] as String?,
      session.offer!['type'] as String?,
    );
    await pc.setRemoteDescription(offerDesc);
    _remoteDescriptionSet = true;
    await _flushPendingCandidates();

    final answer = await pc.createAnswer();
    await pc.setLocalDescription(answer);

    await callRef.update({
      'status': CallStatus.accepted.code,
      'answer': {
        'type': answer.type,
        'sdp': answer.sdp,
      },
    });

    _callSub = callRef.snapshots().listen((snap) async {
      if (_cleanedUp) return;
      if (!snap.exists || snap.data() == null) {
        _setState(CallUiState.ended);
        await _disposeConnectionOnly();
        return;
      }
      final updated = CallSession.fromMap(snap.id, snap.data()!);
      if (updated.status == CallStatus.ended ||
          updated.status == CallStatus.declined ||
          updated.status == CallStatus.missed) {
        _setState(CallUiState.ended);
        await _disposeConnectionOnly();
      }
    });

    _remoteCandSub = callRef.collection('callerCandidates').snapshots().listen((snap) {
      for (final change in snap.docChanges) {
        if (change.type == DocumentChangeType.added) {
          _handleRemoteCandidate(change.doc.data());
        }
      }
    });
  }

  Future<void> _handleRemoteCandidate(Map<String, dynamic>? data) async {
    if (data == null || _cleanedUp) return;
    final candidateStr = data['candidate'] as String?;
    if (candidateStr == null) return;

    final candidate = RTCIceCandidate(
      candidateStr,
      data['sdpMid'] as String?,
      data['sdpMLineIndex'] is int ? data['sdpMLineIndex'] as int : null,
    );

    if (_remoteDescriptionSet && _peerConnection != null) {
      await _peerConnection!.addCandidate(candidate);
    } else {
      _pendingRemoteCandidates.add(candidate);
    }
  }

  Future<void> _flushPendingCandidates() async {
    if (_peerConnection == null) return;
    for (final c in _pendingRemoteCandidates) {
      await _peerConnection!.addCandidate(c);
    }
    _pendingRemoteCandidates.clear();
  }

  void _startDurationTimer() {
    if (_durationTimer != null) return;
    _durationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_cleanedUp) return;
      _elapsedSeconds += 1;
      notifyListeners();
    });
  }

  Future<void> toggleMute() async {
    _muted = !_muted;
    final tracks = _localStream?.getAudioTracks() ?? const [];
    for (final track in tracks) {
      track.enabled = !_muted;
    }
    notifyListeners();
  }

  Future<void> toggleSpeaker() async {
    _speakerOn = !_speakerOn;
    if (!isDemoMode) {
      try {
        await Helper.setSpeakerphoneOn(_speakerOn);
      } catch (_) {}
    }
    notifyListeners();
  }

  Future<void> toggleCamera() async {
    if (callType != CallType.video) return;
    _cameraEnabled = !_cameraEnabled;
    final tracks = _localStream?.getVideoTracks() ?? const [];
    for (final track in tracks) {
      track.enabled = _cameraEnabled;
    }
    notifyListeners();
  }

  Future<void> switchCamera() async {
    if (callType != CallType.video || isDemoMode) return;
    final tracks = _localStream?.getVideoTracks() ?? const [];
    if (tracks.isNotEmpty) {
      try {
        await Helper.switchCamera(tracks.first);
      } catch (_) {}
    }
  }

  Future<void> endCall() async {
    await _endCallInternal(newStatus: CallStatus.ended, uiState: CallUiState.ended);
  }

  Future<void> _endCallInternal({
    required CallStatus newStatus,
    required CallUiState uiState,
  }) async {
    if (_cleanedUp) return;
    final id = _callId;
    _setState(uiState);

    if (!isDemoMode && id != null) {
      try {
        await _db.collection('calls').doc(id).update({
          'status': newStatus.code,
          'endedAt': FieldValue.serverTimestamp(),
        });
      } catch (_) {
        // Call doc may already be gone.
      }
      await _signaling._cleanupCallDocs(id);
    }

    await _disposeConnectionOnly();
  }

  Future<void> _disposeConnectionOnly() async {
    if (_cleanedUp) return;
    _cleanedUp = true;

    _durationTimer?.cancel();
    _ringTimeoutTimer?.cancel();
    await _callSub?.cancel();
    await _remoteCandSub?.cancel();

    try {
      for (final track in _localStream?.getTracks() ?? const []) {
        await track.stop();
      }
      await _localStream?.dispose();
    } catch (_) {}
    try {
      await _remoteStream?.dispose();
    } catch (_) {}
    try {
      await _peerConnection?.close();
    } catch (_) {}

    _localStream = null;
    _remoteStream = null;
    _peerConnection = null;
  }

  void _setState(CallUiState newState) {
    _state = newState;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposeConnectionOnly();
    if (_initializedRenderers) {
      localRenderer.dispose();
      remoteRenderer.dispose();
    }
    super.dispose();
  }
}
