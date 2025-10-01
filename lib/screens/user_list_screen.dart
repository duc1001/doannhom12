import 'package:flutter/material.dart';
import 'video_call_screen.dart';

class UserListScreen extends StatefulWidget {
  @override
  State<UserListScreen> createState() => _UserListScreenState();
}

class _UserListScreenState extends State<UserListScreen> {
  final List<String> users = [
    'Bạn',
    'Người dùng 1',
    'Người dùng 2',
    'Người dùng 3',
    'Người dùng 4',
  ];
  final Set<int> selectedIndexes = {};

  void _createRoom() {
    final participants = selectedIndexes.map((i) => users[i]).toList();
    if (participants.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Chọn ít nhất 2 người để tạo phòng!')),
      );
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => VideoCallScreen(participants: participants),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Danh sách người dùng'),
        leading: IconButton(
          icon: Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              itemCount: users.length,
              itemBuilder: (context, index) {
                return ListTile(
                  title: Text(users[index]),
                  trailing: Checkbox(
                    value: selectedIndexes.contains(index),
                    onChanged: (val) {
                      setState(() {
                        if (val == true) {
                          selectedIndexes.add(index);
                        } else {
                          selectedIndexes.remove(index);
                        }
                      });
                    },
                  ),
                );
              },
            ),
          ),
          Padding(
            padding: EdgeInsets.all(16),
            child: ElevatedButton.icon(
              icon: Icon(Icons.video_call),
              label: Text('Tạo phòng gọi'),
              onPressed: _createRoom,
            ),
          ),
        ],
      ),
    );
  }
}
