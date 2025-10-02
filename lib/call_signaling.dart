import 'dart:async';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;
import 'package:doannhom12/screens/config.dart';

class InAppSignaling {
  static final InAppSignaling _instance = InAppSignaling._internal();
  factory InAppSignaling() => _instance;
  InAppSignaling._internal();

  IO.Socket? socket;
  String? username;

  MediaStream? localStream;
  final Map<String, RTCPeerConnection> _peers = {}; // remoteUsername -> pc
  final Map<String, MediaStream> remoteStreams = {}; // remoteUsername -> stream

  final _onRemoteStreamController = StreamController<MapEntry<String, MediaStream>>.broadcast();
  Stream<MapEntry<String, MediaStream>> get onRemoteStream => _onRemoteStreamController.stream;

  Future<void> init(String user) async {
    username = user;
    // connect socket
    socket = IO.io(Config.apiUrl.replaceFirst('http', 'ws'), <String, dynamic>{
      'transports': ['websocket'],
      'autoConnect': true,
    });
    socket!.on('connect', (_) {
      socket!.emit('register_socket', username);
    });

    socket!.on('incoming_invite', (data) {
      // UI should listen to this event or you can provide callback
      print('Incoming invite: $data');
    });

    socket!.on('invite_response', (data) {
      print('Invite response: $data');
    });

    socket!.on('offer', (payload) async {
      final from = payload['from'] as String?;
      final sdp = payload['data'];
      if (from == null || sdp == null) return;
      await _handleRemoteOffer(from, sdp);
    });

    socket!.on('answer', (payload) async {
      final from = payload['from'] as String?;
      final sdp = payload['data'];
      if (from == null || sdp == null) return;
      final pc = _peers[from];
      if (pc != null) {
        await pc.setRemoteDescription(RTCSessionDescription(sdp['sdp'], sdp['type']));
      }
    });

    socket!.on('ice', (payload) async {
      final from = payload['from'] as String?;
      final candidate = payload['data'];
      if (from == null || candidate == null) return;
      final pc = _peers[from];
      if (pc != null) {
        await pc.addCandidate(RTCIceCandidate(candidate['candidate'], candidate['sdpMid'], candidate['sdpMLineIndex']));
      }
    });
  }

  Future<void> dispose() async {
    for (var pc in _peers.values) {
      await pc.close();
    }
    _peers.clear();
    remoteStreams.clear();
    await localStream?.dispose();
    localStream = null;
    socket?.disconnect();
    socket = null;
    username = null;
    await _onRemoteStreamController.close();
  }

  Future<void> startLocalStream({bool audio = true, bool video = true}) async {
    localStream = await navigator.mediaDevices.getUserMedia({'audio': audio, 'video': video});
  }

  Future<RTCPeerConnection> _createPeer(String remote) async {
    final config = <String, dynamic>{'iceServers': [{'urls': 'stun:stun.l.google.com:19302'}]};
    final pc = await createPeerConnection(config);

    // add local tracks
    if (localStream != null) {
      localStream!.getTracks().forEach((track) {
        pc.addTrack(track, localStream!);
      });
    }

    pc.onIceCandidate = (candidate) {
      if (candidate == null) return;
      socket?.emit('ice', {'from': username, 'to': remote, 'data': {
        'candidate': candidate.candidate,
        'sdpMid': candidate.sdpMid,
        'sdpMLineIndex': candidate.sdpMLineIndex
      }});
    };

    pc.onTrack = (event) {
      if (event.streams.isNotEmpty) {
        final s = event.streams[0];
        remoteStreams[remote] = s;
        _onRemoteStreamController.add(MapEntry(remote, s));
      }
    };

    _peers[remote] = pc;
    return pc;
  }

  Future<void> _handleRemoteOffer(String from, dynamic sdp) async {
    final pc = await _createPeer(from);
    await pc.setRemoteDescription(RTCSessionDescription(sdp['sdp'], sdp['type']));
    final answer = await pc.createAnswer();
    await pc.setLocalDescription(answer);
    socket?.emit('answer', {'from': username, 'to': from, 'data': {'sdp': answer.sdp, 'type': answer.type}});
  }

  // Start call to single user
  Future<void> callUser(String target) async {
    if (target == username) return;
    if (localStream == null) await startLocalStream();
    final pc = await _createPeer(target);
    final offer = await pc.createOffer();
    await pc.setLocalDescription(offer);
    socket?.emit('offer', {'from': username, 'to': target, 'data': {'sdp': offer.sdp, 'type': offer.type}});
  }

  // Start group call: create room id, join room on server, then create peer->each participant
  Future<void> startGroupCall(String roomId, List<String> participants) async {
    if (localStream == null) await startLocalStream();
    socket?.emit('join_room', {'username': username, 'room': roomId});
    // wait small delay for others to join, then create peer-to-peer to each participant
    for (final p in participants) {
      if (p == username) continue;
      await callUser(p);
    }
  }

  // Accept invite -> for 1-1 we can call back or join room for group
  Future<void> acceptInvite({required String from, String? room}) async {
    socket?.emit('invite_response', {'from': username, 'to': from, 'accept': true, 'room': room});
    if (room != null) {
      socket?.emit('join_room', {'username': username, 'room': room});
    } else {
      // start peer creation waiting for caller's offer (caller should send offer)
    }
  }
}