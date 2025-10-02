import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import '../call_signaling.dart';
import 'dart:async';
class VideoCallScreen extends StatefulWidget {
  final List<String> participants;
  final String currentUser;

  const VideoCallScreen({
    Key? key,
    required this.participants,
    required this.currentUser,
  }) : super(key: key);

  @override
  State<VideoCallScreen> createState() => _VideoCallScreenState();
}

class _VideoCallScreenState extends State<VideoCallScreen> {
  final RTCVideoRenderer _localRenderer = RTCVideoRenderer();
  final RTCVideoRenderer _remoteRenderer = RTCVideoRenderer();
  final Map<String, RTCVideoRenderer> _remoteRenderers = {};
  MediaStream? _localStream;
  bool _camOn = false;
  bool _micOn = true;
  bool _is1v1 = false;
  StreamSubscription? _remoteSub;

  @override
  void initState() {
    super.initState();
    _is1v1 = widget.participants.length == 2;
    _initCall();
  }

  Future<void> _initCall() async {
    await _localRenderer.initialize();
    await _remoteRenderer.initialize();

    // initialize signaling and local stream
    await InAppSignaling().init(widget.currentUser);
    await InAppSignaling().startLocalStream();
    _localStream = InAppSignaling().localStream;

    // fallback: if signaling didn't provide local stream, get from navigator
    if (_localStream == null) {
      final stream = await navigator.mediaDevices.getUserMedia({
        'audio': true,
        'video': {'facingMode': 'user'},
      });
      _localStream = stream;
    }

    // set local preview
    _localRenderer.srcObject = _localStream;
    setState(() {
      _camOn = true;
      _micOn = _localStream?.getAudioTracks().isNotEmpty ?? true;
    });

    // listen remote streams (both 1-1 and group)
    _remoteSub = InAppSignaling().onRemoteStream.listen((entry) async {
      final remoteName = entry.key;
      final remoteStream = entry.value;
      if (!mounted) return;

      if (_is1v1) {
        // single remote renderer
        _remoteRenderer.srcObject = remoteStream;
      } else {
        // group: keep renderers per remote user
        var renderer = _remoteRenderers[remoteName];
        if (renderer == null) {
          renderer = RTCVideoRenderer();
          await renderer.initialize();
          _remoteRenderers[remoteName] = renderer;
        }
        renderer.srcObject = remoteStream;
      }
      setState(() {});
    });

    // Determine caller role: if currentUser is first in participants, act as caller/initiator
    final isCaller = widget.participants.isNotEmpty && widget.participants.first == widget.currentUser;

    if (_is1v1) {
      final other = widget.participants.firstWhere((p) => p != widget.currentUser, orElse: () => '');
      if (isCaller && other.isNotEmpty) {
        // initiate call to other user
        await InAppSignaling().callUser(other);
      }
    } else {
      // group call: if caller, create a roomId and invite/join
      if (isCaller) {
        final roomId = '${widget.currentUser}-${DateTime.now().millisecondsSinceEpoch}';
        // start group call: signaling will join room and create peers to participants
        await InAppSignaling().startGroupCall(roomId, widget.participants);
      } else {
        // non-caller should join room when they accept invite (handled by signaling acceptInvite)
        // optionally we could auto-join if room info passed in participants map/args
      }
    }
  }

  void _toggleCamera() {
    if (_localStream == null) return;
    final videoTrack = _localStream!.getVideoTracks().isNotEmpty ? _localStream!.getVideoTracks().first : null;
    if (videoTrack != null) {
      final enabled = videoTrack.enabled;
      videoTrack.enabled = !enabled;
      setState(() {
        _camOn = videoTrack.enabled;
      });
    }
  }

  void _toggleMic() {
    if (_localStream == null) return;
    final audioTrack = _localStream!.getAudioTracks().isNotEmpty ? _localStream!.getAudioTracks().first : null;
    if (audioTrack != null) {
      final enabled = audioTrack.enabled;
      audioTrack.enabled = !enabled;
      setState(() {
        _micOn = audioTrack.enabled;
      });
    }
  }

  @override
  void dispose() {
    _remoteSub?.cancel();
    _localRenderer.dispose();
    _remoteRenderer.dispose();
    for (final r in _remoteRenderers.values) {
      r.dispose();
    }
    _remoteRenderers.clear();
    InAppSignaling().dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isGroupCall = widget.participants.length > 2;
    return Scaffold(
      appBar: AppBar(
        title: Text(isGroupCall ? 'Room Call' : '1-1 Call'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            alignment: Alignment.centerLeft,
            child: const Text('Thành viên tham gia:', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: widget.participants.length,
              itemBuilder: (context, index) {
                return ListTile(
                  leading: const Icon(Icons.person),
                  title: Text(widget.participants[index]),
                );
              },
            ),
          ),
          if (_is1v1) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                Container(
                  width: 150,
                  height: 200,
                  decoration: BoxDecoration(border: Border.all(color: Colors.blueAccent)),
                  child: _camOn
                      ? RTCVideoView(_localRenderer, mirror: true)
                      : const Center(child: CircularProgressIndicator()),
                ),
                Container(
                  width: 150,
                  height: 200,
                  decoration: BoxDecoration(border: Border.all(color: Colors.green)),
                  child: _remoteRenderer.srcObject != null
                      ? RTCVideoView(_remoteRenderer)
                      : const Center(child: Text('Đang chờ kết nối...')),
                ),
              ],
            ),
          ] else ...[
            // group: show local preview and grid of remote previews if available
            Container(
              height: 220,
              margin: const EdgeInsets.all(16),
              decoration: BoxDecoration(border: Border.all(color: Colors.blueAccent)),
              child: _camOn
                  ? RTCVideoView(_localRenderer, mirror: true)
                  : const Center(child: CircularProgressIndicator()),
            ),
            if (_remoteRenderers.isNotEmpty)
              SizedBox(
                height: 200,
                child: GridView.count(
                  crossAxisCount: 2,
                  children: _remoteRenderers.entries.map((e) {
                    return Container(
                      margin: const EdgeInsets.all(6),
                      decoration: BoxDecoration(border: Border.all(color: Colors.green)),
                      child: RTCVideoView(e.value),
                    );
                  }).toList(),
                ),
              ),
          ],
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  icon: Icon(_micOn ? Icons.mic : Icons.mic_off),
                  onPressed: _toggleMic,
                  tooltip: _micOn ? 'Tắt mic' : 'Bật mic',
                ),
                const SizedBox(width: 24),
                IconButton(
                  icon: Icon(_camOn ? Icons.videocam : Icons.videocam_off),
                  onPressed: _toggleCamera,
                  tooltip: _camOn ? 'Tắt camera' : 'Bật camera',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}