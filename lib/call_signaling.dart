import 'dart:async';
import 'package:flutter_webrtc/flutter_webrtc.dart';

/// Signaling nội bộ đơn giản cho demo P2P trong cùng app (không cần server)
class InAppSignaling {
  static final InAppSignaling _instance = InAppSignaling._internal();
  factory InAppSignaling() => _instance;
  InAppSignaling._internal();

  RTCPeerConnection? _peer1;
  RTCPeerConnection? _peer2;
  MediaStream? _localStream;
  MediaStream? _remoteStream;

  final _remoteStreamController = StreamController<MediaStream>.broadcast();
  Stream<MediaStream> get onRemoteStream => _remoteStreamController.stream;

  Future<void> startCall() async {
    final config = {'iceServers': []};
    _peer1 = await createPeerConnection(config);
    _peer2 = await createPeerConnection(config);

    _localStream = await navigator.mediaDevices.getUserMedia({'audio': true, 'video': true});
    _localStream!.getTracks().forEach((track) {
      _peer1!.addTrack(track, _localStream!);
    });

    _peer2!.onTrack = (event) {
      if (event.streams.isNotEmpty) {
        _remoteStream = event.streams[0];
        _remoteStreamController.add(_remoteStream!);
      }
    };

    _peer1!.onIceCandidate = (candidate) {
      _peer2!.addCandidate(candidate);
    };
    _peer2!.onIceCandidate = (candidate) {
      _peer1!.addCandidate(candidate);
    };

    final offer = await _peer1!.createOffer();
    await _peer1!.setLocalDescription(offer);
    await _peer2!.setRemoteDescription(offer);

    final answer = await _peer2!.createAnswer();
    await _peer2!.setLocalDescription(answer);
    await _peer1!.setRemoteDescription(answer);
  }

  MediaStream? get localStream => _localStream;
  MediaStream? get remoteStream => _remoteStream;

  Future<void> dispose() async {
    await _peer1?.close();
    await _peer2?.close();
    await _localStream?.dispose();
    await _remoteStream?.dispose();
    _peer1 = null;
    _peer2 = null;
    _localStream = null;
    _remoteStream = null;
  }
}
