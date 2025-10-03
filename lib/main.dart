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
      theme: ThemeData(
        primarySwatch: Colors.blue,
        appBarTheme: AppBarTheme(
          elevation: 1,
          centerTitle: true,
        ),
      ),
      home: LoginScreen(),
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
            final participants = args?['participants'] as List<String>? ?? [];
            final currentUser = args?['currentUser'] as String? ?? '';
            final roomId = args?['roomId'] as String? ?? '';
            final isInitiator = args?['isInitiator'] as bool? ?? false;
            
            return MaterialPageRoute(
              builder: (_) => VideoCallScreen(
                currentUser: currentUser,
                participants: participants,
                roomId: roomId,
                isInitiator: isInitiator,
              ),
            );
            
          default:
            return null;
        }
      },
    );
  }
}