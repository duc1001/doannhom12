import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'dart:async';
import '../call_signaling.dart';

class VideoCallScreen extends StatefulWidget {
  final String currentUser;
  final List<String> participants;
  final String roomId;
  final bool isInitiator;

  const VideoCallScreen({
    required this.currentUser,
    required this.participants,
    required this.roomId,
    required this.isInitiator,
    Key? key,
  }) : super(key: key);

  @override
  State<VideoCallScreen> createState() => _VideoCallScreenState();
}

class _VideoCallScreenState extends State<VideoCallScreen> {
  final _localRenderer = RTCVideoRenderer();
  final Map<String, RTCVideoRenderer> _remoteRenderers = {};
  late List<String> _participants;
  StreamSubscription? _remoteSub;
  bool _micEnabled = true;
  bool _camEnabled = true;

  @override
  void initState() {
    super.initState();
    _participants = List<String>.from(widget.participants);

    _setupCall();

    // Listen for user join/leave events
    InAppSignaling().socket?.on('user_joined', _onUserJoined);
    InAppSignaling().socket?.on('user_left', _onUserLeft);
  }

  void _onUserJoined(dynamic data) {
    final participants = List<String>.from(data['participants'] ?? []);
    if (!participants.contains(widget.currentUser)) return;
    setState(() {
      _participants = participants;
    });
  }

  void _onUserLeft(dynamic data) {
    final username = data['username'];
    setState(() {
      _removeRemoteRenderer(username);
      _participants.remove(username);
    });
  }

  Future<void> _setupCall() async {
    try {
      await _localRenderer.initialize();
      await InAppSignaling().startLocalStream();
      _localRenderer.srcObject = InAppSignaling().localStream;

      setState(() => _camEnabled = InAppSignaling().localStream?.getVideoTracks().first.enabled ?? false);
      setState(() => _micEnabled = InAppSignaling().localStream?.getAudioTracks().first.enabled ?? false);

      _remoteSub = InAppSignaling().onRemoteStream.listen(_handleRemoteStream);

      if (widget.isInitiator) {
        final others = _participants.where((p) => p != widget.currentUser);
        for (final other in others) {
          await InAppSignaling().initiateCall(other, widget.roomId);
        }
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error setting up call: $e'))
      );
    }
  }

  void _handleRemoteStream(MapEntry<String, MediaStream> entry) async {
    if (!mounted) return;
    try {
      if (_remoteRenderers.containsKey(entry.key)) {
        _remoteRenderers[entry.key]?.srcObject = entry.value;
      } else {
        final renderer = RTCVideoRenderer();
        await renderer.initialize();
        renderer.srcObject = entry.value;
        setState(() => _remoteRenderers[entry.key] = renderer);
      }
    } catch (e) {
      print('❌ Error handling remote stream: $e');
    }
  }

  void _toggleMic() {
    final stream = InAppSignaling().localStream;
    final tracks = stream?.getAudioTracks();
    if (tracks?.isNotEmpty ?? false) {
      tracks!.first.enabled = !tracks.first.enabled;
      setState(() => _micEnabled = tracks.first.enabled);
    }
  }

  void _toggleCamera() {
    final stream = InAppSignaling().localStream;
    final tracks = stream?.getVideoTracks();
    if (tracks?.isNotEmpty ?? false) {
      tracks!.first.enabled = !tracks.first.enabled;
      setState(() => _camEnabled = tracks.first.enabled);
    }
  }

  void _endCall() {
    Navigator.of(context).pop();
  }

  void _removeRemoteRenderer(String username) {
    final renderer = _remoteRenderers.remove(username);
    renderer?.dispose();
  }

  @override
  void dispose() {
    _remoteSub?.cancel();
    _localRenderer.dispose();
    for (final renderer in _remoteRenderers.values) {
      renderer.dispose();
    }
    _remoteRenderers.clear();
    InAppSignaling().socket?.off('user_joined', _onUserJoined);
    InAppSignaling().socket?.off('user_left', _onUserLeft);
    InAppSignaling().leaveRoom(widget.roomId);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: () async {
        _endCall();
        return false;
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text('Video Call (${_participants.length} người)'),
          leading: IconButton(
            icon: Icon(Icons.call_end),
            color: Colors.red,
            onPressed: _endCall,
          ),
          actions: [
            IconButton(
              icon: Icon(_micEnabled ? Icons.mic : Icons.mic_off),
              onPressed: _toggleMic,
            ),
            IconButton(
              icon: Icon(_camEnabled ? Icons.videocam : Icons.videocam_off),
              onPressed: _toggleCamera,
            ),
          ],
        ),
        body: Column(
          children: [
            Expanded(
              child: GridView.count(
                crossAxisCount: 2,
                children: [
                  _buildVideoWidget(_localRenderer, isLocal: true, username: widget.currentUser),
                  ..._participants
                      .where((u) => u != widget.currentUser)
                      .map((u) => _buildVideoWidget(_remoteRenderers[u], username: u))
                      .toList(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVideoWidget(RTCVideoRenderer? renderer, {bool isLocal = false, String? username}) {
    if (renderer == null) {
      return Card(
        margin: EdgeInsets.all(8),
        child: Center(child: Text(username ?? '', style: TextStyle(color: Colors.grey))),
      );
    }
    return Card(
      margin: EdgeInsets.all(8),
      child: Stack(
        children: [
          RTCVideoView(
            renderer,
            mirror: isLocal,
            objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
          ),
          Positioned(
            bottom: 8,
            left: 8,
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              color: Colors.black54,
              child: Text(
                isLocal ? 'You' : (username ?? ''),
                style: TextStyle(color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }
}