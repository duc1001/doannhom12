class Config {
  static const String apiUrl = 'http://192.168.1.129:3000'; 
  static String get wsUrl => apiUrl.replaceFirst('http', 'ws');
}