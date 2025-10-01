import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'register_screen.dart';

class LoginScreen extends StatefulWidget {
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  String username = '';
  String password = '';
  final _formKey = GlobalKey<FormState>();

  Future<void> _login() async {
    if (_formKey.currentState!.validate()) {
  final url = Uri.parse('http://192.168.10.1:3000/api/login');
      try {
        final res = await http.post(
          url,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'username': username, 'password': password}),
        );
        final data = jsonDecode(res.body);
        if (res.statusCode == 200) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Đăng nhập thành công!')),
          );
          Navigator.pushReplacementNamed(context, '/users');
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(data['message'] ?? 'Lỗi đăng nhập')),
          );
        }
      } catch (e) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Lỗi kết nối server!')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Đăng nhập hoặc Tham gia'),
        leading: Navigator.canPop(context)
            ? IconButton(
                icon: Icon(Icons.arrow_back),
                onPressed: () => Navigator.pop(context),
              )
            : null,
      ),
      body: Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Form(
                key: _formKey,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 8),
                      child: TextFormField(
                        decoration: InputDecoration(labelText: 'Tên đăng nhập'),
                        onChanged: (val) => username = val,
                        validator: (val) => val == null || val.isEmpty ? 'Nhập tên đăng nhập' : null,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 8),
                      child: TextFormField(
                        decoration: InputDecoration(labelText: 'Mật khẩu'),
                        obscureText: true,
                        onChanged: (val) => password = val,
                        validator: (val) => val == null || val.isEmpty ? 'Nhập mật khẩu' : null,
                      ),
                    ),
                    SizedBox(height: 12),
                    ElevatedButton(
                      child: Text('Đăng nhập'),
                      onPressed: _login,
                    ),
                  ],
                ),
              ),
              SizedBox(height: 20),
              ElevatedButton(
                child: Text('Tham gia như khách'),
                onPressed: () {
                  Navigator.pushReplacementNamed(context, '/users');
                },
              ),
              SizedBox(height: 20),
              TextButton(
                child: Text('Chưa có tài khoản? Đăng ký'),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => RegisterScreen()),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
