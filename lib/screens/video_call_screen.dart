import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import '../call_signaling.dart';

class VideoCallScreen extends StatefulWidget {
  final List<String> participants;

  VideoCallScreen({Key? key, List<String>? participants})
      : participants = participants ?? ['Bạn', 'Người dùng 1'],
        super(key: key);

  @override
  State<VideoCallScreen> createState() => _VideoCallScreenState();
}

class _VideoCallScreenState extends State<VideoCallScreen> {
  final RTCVideoRenderer _localRenderer = RTCVideoRenderer();
  final RTCVideoRenderer _remoteRenderer = RTCVideoRenderer();
  MediaStream? _localStream;
  bool _camOn = false;
  bool _micOn = true;
  bool _is1v1 = false;

  @override
  void initState() {
    super.initState();
    _is1v1 = widget.participants.length == 2;
    _initCall();
  }

  Future<void> _initCall() async {
    await _localRenderer.initialize();
    await _remoteRenderer.initialize();
    if (_is1v1) {
      await InAppSignaling().startCall();
      _localStream = InAppSignaling().localStream;
      _localRenderer.srcObject = _localStream;
      InAppSignaling().onRemoteStream.listen((stream) {
        _remoteRenderer.srcObject = stream;
        setState(() {});
      });
      setState(() {
        _camOn = true;
      });
    } else {
      final stream = await navigator.mediaDevices.getUserMedia({
        'audio': true,
        'video': {'facingMode': 'user'},
      });
      _localStream = stream;
      _localRenderer.srcObject = stream;
      setState(() {
        _camOn = true;
      });
    }
  }

  void _toggleCamera() {
    if (_localStream == null) return;
    final videoTrack = _localStream!.getVideoTracks().firstOrNull;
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
    final audioTrack = _localStream!.getAudioTracks().firstOrNull;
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
    _localRenderer.dispose();
    _remoteRenderer.dispose();
    if (_is1v1) InAppSignaling().dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isGroupCall = widget.participants.length > 2;
    return Scaffold(
      appBar: AppBar(
        title: Text(isGroupCall ? 'Room Call' : '1-1 Call'),
        leading: IconButton(
          icon: Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Column(
        children: [
          Container(
            padding: EdgeInsets.all(16),
            alignment: Alignment.centerLeft,
            child: Text('Thành viên tham gia:', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: widget.participants.length,
              itemBuilder: (context, index) {
                return ListTile(
                  leading: Icon(Icons.person),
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
                      : Center(child: CircularProgressIndicator()),
                ),
                Container(
                  width: 150,
                  height: 200,
                  decoration: BoxDecoration(border: Border.all(color: Colors.green)),
                  child: _remoteRenderer.srcObject != null
                      ? RTCVideoView(_remoteRenderer)
                      : Center(child: Text('Đang chờ kết nối...')),
                ),
              ],
            ),
          ] else ...[
            Container(
              height: 220,
              margin: EdgeInsets.all(16),
              decoration: BoxDecoration(border: Border.all(color: Colors.blueAccent)),
              child: _camOn
                  ? RTCVideoView(_localRenderer, mirror: true)
                  : Center(child: CircularProgressIndicator()),
            ),
          ],
          Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  icon: Icon(_micOn ? Icons.mic : Icons.mic_off),
                  onPressed: _toggleMic,
                  tooltip: _micOn ? 'Tắt mic' : 'Bật mic',
                ),
                SizedBox(width: 24),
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
