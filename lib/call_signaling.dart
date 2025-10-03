import 'dart:async';
import 'dart:developer' as console;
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
  Function(Map<String, dynamic>)? onInvite;
  final Map<String, RTCPeerConnection> _peers = {};
  final _remoteStreams = StreamController<MapEntry<String, MediaStream>>.broadcast();
  Stream<MapEntry<String, MediaStream>> get onRemoteStream => _remoteStreams.stream;

  Future<void> init(String user) async {
    username = user;
    socket = IO.io(Config.apiUrl, {
      'transports': ['websocket'],
      'autoConnect': true,
      'forceNew': true
    });
    _setupSocketListeners();
  }

  void _setupSocketListeners() {
    socket?.on('connect', (_) {
      console.log('🔌 Socket connected');
      socket?.emit('register_socket', username);
    });

    socket?.on('disconnect', (_) {
      console.log('🔌 Socket disconnected');
    });

    socket?.on('incoming_invite', (data) {
      console.log('📱 Received invite: $data');
      onInvite?.call(data as Map<String, dynamic>);
    });

    socket?.on('invite_response', (data) {
      console.log('✉️ Invite response: $data');
    });

    socket?.on('offer', (data) {
      console.log('📥 Received offer from: ${data['from']}');
      _handleOffer(data);
    });

    socket?.on('answer', (data) {
      console.log('📥 Received answer from: ${data['from']}');
      _handleAnswer(data);
    });

    socket?.on('ice', (data) {
      console.log('❄️ Received ICE from: ${data['from']}');
      _handleIce(data);
    });

    socket?.on('user_joined', (data) {
      console.log('👥 User ${data['username']} joined room');
    });

    socket?.on('user_left', (data) {
      console.log('👋 User ${data['username']} left room');
      _handleUserLeft(data['username']);
    });

    socket?.onError((error) => console.log('❌ Socket error: $error'));
    socket?.onConnectError((error) => console.log('❌ Connect error: $error'));
  }

  void _handleUserLeft(String username) {
    final pc = _peers[username];
    if (pc != null) {
      pc.close();
      _peers.remove(username);
    }
  }

  Future<void> startLocalStream() async {
    try {
      localStream = await navigator.mediaDevices.getUserMedia({
        'audio': true,
        'video': {'facingMode': 'user'}
      });
      console.log('📹 Local stream started');
    } catch (e) {
      console.log('❌ Error getting user media: $e');
      rethrow;
    }
  }

  void sendInvite(List<String> targets, String roomId) {
    console.log('📤 Sending invite to ${targets.join(", ")} for room $roomId');
    socket?.emit('invite', {
      'from': username,
      'to': targets,
      'roomId': roomId
    });
  }

  void acceptInvite(String from, String roomId) {
    console.log('✅ Accepting invite from $from for room $roomId');
    socket?.emit('invite_response', {
      'from': username,
      'to': from,
      'accept': true,
      'roomId': roomId
    });
    socket?.emit('join_room', {
      'username': username,
      'roomId': roomId
    });
  }

  void declineInvite(String from, String roomId) {
    console.log('❌ Declining invite from $from for room $roomId');
    socket?.emit('invite_response', {
      'from': username,
      'to': from,
      'accept': false,
      'roomId': roomId
    });
  }

  Future<void> initiateCall(String target, String roomId) async {
    console.log('📞 Initiating call to $target in room $roomId');
    socket?.emit('join_room', {
      'username': username,
      'roomId': roomId
    });

    try {
      final pc = await _createPeer(target);
      final offer = await pc.createOffer();
      await pc.setLocalDescription(offer);
      socket?.emit('offer', {
        'from': username,
        'to': target,
        'roomId': roomId, // <-- Sửa lại thành 'roomId'
        'data': {'sdp': offer.sdp, 'type': offer.type}
      });
    } catch (e) {
      console.log('❌ Error initiating call: $e');
      rethrow;
    }
  }

  void leaveRoom(String roomId) {
    if (username == null || socket == null) return;
    
    try {
      socket?.emit('leave_room', {
        'username': username,
        'roomId': roomId
      });

      // Close all peer connections
      _peers.forEach((_, pc) async {
        await pc.close();
      });
      _peers.clear();

      // Stop local stream tracks
      localStream?.getTracks().forEach((track) => track.stop());
      localStream?.dispose();
      localStream = null;
      
      console.log('👋 Left room $roomId');
    } catch (e) {
      console.log('❌ Error leaving room: $e');
    }
  }

  Future<void> dispose() async {
    for (var pc in _peers.values) {
      await pc.close();
    }
    _peers.clear();
    localStream?.dispose();
    socket?.disconnect();
    await _remoteStreams.close();
    console.log('🔥 Disposed signaling');
  }

  // Private helper methods
  Future<RTCPeerConnection> _createPeer(String remote) async {
    final config = {'iceServers': [{'urls': 'stun:stun.l.google.com:19302'}]};
    final pc = await createPeerConnection(config);
    
    localStream?.getTracks().forEach((track) => pc.addTrack(track, localStream!));
    
    pc.onIceCandidate = (ice) {
      socket?.emit('ice', {
        'from': username,
        'to': remote,
        'data': ice.toMap()
      });
    };

    pc.onTrack = (event) {
      if (event.streams.isNotEmpty) {
        _remoteStreams.add(MapEntry(remote, event.streams[0]));
      }
    };

    _peers[remote] = pc;
    return pc;
  }

  Future<void> _handleOffer(dynamic data) async {
    final from = data['from'];
    final sdp = data['data'];
    try {
      final pc = await _createPeer(from);
      await pc.setRemoteDescription(RTCSessionDescription(sdp['sdp'], sdp['type']));
      final answer = await pc.createAnswer();
      await pc.setLocalDescription(answer);
      socket?.emit('answer', {
        'from': username,
        'to': from,
        'data': {'sdp': answer.sdp, 'type': answer.type}
      });
    } catch (e) {
      console.log('❌ Error handling offer: $e');
    }
  }

  Future<void> _handleAnswer(dynamic data) async {
    final from = data['from'];
    final sdp = data['data'];
    try {
      final pc = _peers[from];
      if (pc != null) {
        await pc.setRemoteDescription(RTCSessionDescription(sdp['sdp'], sdp['type']));
      }
    } catch (e) {
      console.log('❌ Error handling answer: $e');
    }
  }

  Future<void> _handleIce(dynamic data) async {
    final from = data['from'];
    final ice = data['data'];
    try {
      final pc = _peers[from];
      if (pc != null) {
        await pc.addCandidate(RTCIceCandidate(
          ice['candidate'],
          ice['sdpMid'],
          ice['sdpMLineIndex'],
        ));
      }
    } catch (e) {
      console.log('❌ Error handling ICE: $e');
    }
  }
}