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
      // Use onGenerateRoute to pass arguments to screens that require parameters
      onGenerateRoute: (settings) {
        switch (settings.name) {
          case '/users':
            final args = settings.arguments as Map<String, dynamic>?;
            final currentUsername = args?['currentUsername'] as String? ?? '';
            return MaterialPageRoute(
              builder: (_) => UserListScreen(currentUsername: currentUsername),
            );
          case '/video':
            final args = settings.arguments as Map<String, dynamic>?;
            final participants = (args?['participants'] as List<dynamic>?)
                    ?.map((e) => e.toString())
                    .toList() ??
                <String>[];
            final currentUser = args?['currentUser'] as String? ?? '';
            return MaterialPageRoute(
              builder: (_) => VideoCallScreen(
                participants: participants,
                currentUser: currentUser,
              ),
            );
          default:
            return null;
        }
      },
    );
  }
}