import 'package:flutter/material.dart';
import 'screens/login_screen.dart';
import 'screens/user_list_screen.dart';
import 'screens/video_call_screen.dart';

void main() {
  runApp(MyApp());
}

class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Video Call App',
      theme: ThemeData(primarySwatch: Colors.blue),
      home: LoginScreen(),
      routes: {
        '/users': (context) => UserListScreen(),
        '/video': (context) => VideoCallScreen(),
      },
    );
  }
}
