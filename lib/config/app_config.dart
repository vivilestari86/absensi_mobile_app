import 'package:shared_preferences/shared_preferences.dart';

class AppConfig {
  static const String baseUrl = 'http://192.168.1.5:8000/api/mobile';
  static const String imageBaseUrl = 'http://192.168.1.5:8000/storage';
  static const List<String> fallbackBaseUrls = [
    'http://10.0.2.2:8000/api/mobile',
    'http://127.0.0.1:8000/api/mobile',
  ];
  static const String googleWebClientId =
      '734913151150-8jhm3lceumi99mdbm50nlr7hp22pphs4.apps.googleusercontent.com';

  static String token = '';

  static String imageBaseUrlForApiBaseUrl(String? apiBaseUrl) {
    if (apiBaseUrl == null || apiBaseUrl.trim().isEmpty) {
      return imageBaseUrl;
    }

    final uri = Uri.tryParse(apiBaseUrl.trim());
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      return imageBaseUrl;
    }

    return Uri(
      scheme: uri.scheme,
      host: uri.host,
      port: uri.hasPort ? uri.port : null,
      path: 'storage',
    ).toString().replaceFirst(RegExp(r'/$'), '');
  }

  static String resolveImageUrl(String? value, {String? apiBaseUrl}) {
    final photo = value?.trim() ?? '';
    if (photo.isEmpty) return '';

    final isWindowsPath = RegExp(r'^[a-zA-Z]:[\\/]').hasMatch(photo);
    if (isWindowsPath || photo.startsWith('file://')) return photo;

    final uri = Uri.tryParse(photo);
    if (uri != null && uri.hasScheme) return photo;

    final imageBase = imageBaseUrlForApiBaseUrl(apiBaseUrl);
    final origin = imageBase.replaceFirst(RegExp(r'/storage/?$'), '');

    if (photo.startsWith('/storage/') &&
        !photo.startsWith('/storage/emulated/')) {
      return '$origin$photo';
    }

    if (photo.startsWith('storage/')) {
      return '$origin/$photo';
    }

    if (photo.startsWith('/')) return photo;

    return '$imageBase/${photo.replaceFirst(RegExp(r'^/+'), '')}';
  }

  static Future<void> loadToken() async {
    final prefs = await SharedPreferences.getInstance();
    token = prefs.getString('token') ?? '';
  }

  static Future<void> saveToken(String newToken) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('token', newToken);
    token = newToken;
  }

  static Future<void> clearToken() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('token');
    token = '';
  }
}
