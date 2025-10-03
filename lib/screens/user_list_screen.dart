import 'package:doannhom12/call_signaling.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:async';
import 'package:shared_preferences/shared_preferences.dart';
import 'video_call_screen.dart';
import 'login_screen.dart';
import 'config.dart';

class UserListScreen extends StatefulWidget {
  final String currentUsername;
  const UserListScreen({Key? key, required this.currentUsername}) : super(key: key);

  @override
  State<UserListScreen> createState() => _UserListScreenState();
}

class _UserListScreenState extends State<UserListScreen> {
  List<String> onlineUsers = [];
  bool _isLoading = true;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _loadOnlineUsers();
    _refreshTimer = Timer.periodic(const Duration(seconds: 1), (_) => _loadOnlineUsers());
    InAppSignaling().onInvite = (data) {
      final from = data['from'];
      final roomId = data['roomId'];
      
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => AlertDialog(
          title: Text('Cuộc gọi đến'),
          content: Text('$from đang gọi cho bạn từ $roomId'),
          actions: [
            TextButton(
              child: Text('Từ chối'),
              onPressed: () {
                InAppSignaling().declineInvite(from, roomId);
                Navigator.pop(context);
              },
            ),
            ElevatedButton(
              child: Text('Trả lời'),
              onPressed: () async{
                Navigator.pop(context);
                InAppSignaling().acceptInvite(from, roomId);
                await Future.delayed(Duration(milliseconds: 500));
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => VideoCallScreen(
                      currentUser: widget.currentUsername,
                      participants: [from, widget.currentUsername],
                      roomId: roomId,
                      isInitiator: false,
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      );
    };
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadOnlineUsers() async {
    try {
      final response = await http.get(
        Uri.parse('${Config.apiUrl}/api/users/online?currentUser=${Uri.encodeComponent(widget.currentUsername)}'),
        headers: {'Content-Type': 'application/json'},
      );
      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        setState(() {
          onlineUsers = data.map((e) => e['username'].toString()).toList();
          _isLoading = false;
        });
      } else {
        _showSnack('Không thể tải danh sách người dùng');
      }
    } catch (e) {
      _showSnack('Lỗi kết nối server');
    }
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _logout() async {
    try {
      final response = await http.post(
        Uri.parse('${Config.apiUrl}/api/logout'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'username': widget.currentUsername}),
      );
      if (response.statusCode == 200) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove('username');
        if (!mounted) return;
        Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => LoginScreen()), (r) => false);
      } else {
        _showSnack('Đăng xuất thất bại');
      }
    } catch (e) {
      _showSnack('Lỗi kết nối server');
    }
  }

  void _startCall(String target) async {
    // Gửi lời mời trước khi tạo VideoCallScreen
    final roomId = 'room_${DateTime.now().millisecondsSinceEpoch}';
    InAppSignaling().sendInvite([target], roomId);

    Navigator.push(
      context, 
      MaterialPageRoute(
        builder: (_) => VideoCallScreen(
          currentUser: widget.currentUsername,
          participants: [widget.currentUsername, target],
          roomId: roomId,
          isInitiator: true,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Người dùng trực tuyến'),
        actions: [IconButton(icon: const Icon(Icons.logout), onPressed: _logout, tooltip: 'Đăng xuất')],
      ),
      body: _isLoading ? const Center(child: CircularProgressIndicator()) : onlineUsers.isEmpty
          ? const Center(child: Text('Không có người dùng trực tuyến'))
          : ListView.builder(
              itemCount: onlineUsers.length,
              itemBuilder: (context, index) {
                final u = onlineUsers[index];
                return ListTile(
                  leading: const Icon(Icons.person, color: Colors.green),
                  title: Text(u),
                  trailing: IconButton(icon: const Icon(Icons.video_call), onPressed: () => _startCall(u)),
                );
              },
            ),
    );
  }
}