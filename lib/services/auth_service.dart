import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:absensi_mobile/config/app_config.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AuthService {
  AuthService({
    required String baseUrl,
    List<String> fallbackBaseUrls = const [],
    HttpClient? client,
    Duration timeout = const Duration(seconds: 20),
  }) : _baseUrl = baseUrl.replaceFirst(RegExp(r'/+$'), ''),
       _fallbackBaseUrls = fallbackBaseUrls
           .map((url) => url.replaceFirst(RegExp(r'/+$'), ''))
           .toList(),
       _client = client ?? HttpClient(),
       _timeout = timeout;

  final String _baseUrl;
  final List<String> _fallbackBaseUrls;
  final HttpClient _client;
  final Duration _timeout;

  Future<LoginResponse> login({
    required String email,
    required String password,
  }) async {
    AuthException? lastConnectionError;

    for (final baseUrl in [_baseUrl, ..._fallbackBaseUrls]) {
      try {
        return await _loginWithBaseUrl(
          baseUrl: baseUrl,
          email: email,
          password: password,
        );
      } on AuthException catch (e) {
        if (!e.isConnectionError) rethrow;
        lastConnectionError = e;
      }
    }

    throw lastConnectionError ??
        AuthException(
          message: 'Tidak bisa terhubung ke server: $_baseUrl/login',
        );
  }

  Future<LoginResponse> loginWithGoogle({required String idToken}) async {
    AuthException? lastConnectionError;

    for (final baseUrl in [_baseUrl, ..._fallbackBaseUrls]) {
      try {
        return await _googleLoginWithBaseUrl(
          baseUrl: baseUrl,
          idToken: idToken,
        );
      } on AuthException catch (e) {
        if (!e.isConnectionError) rethrow;
        lastConnectionError = e;
      }
    }

    throw lastConnectionError ??
        AuthException(
          message: 'Tidak bisa terhubung ke server: $_baseUrl/google-login',
        );
  }

  Future<LoginResponse> _loginWithBaseUrl({
    required String baseUrl,
    required String email,
    required String password,
  }) async {
    try {
      final uri = Uri.parse('$baseUrl/login');
      final request = await _client.postUrl(uri).timeout(_timeout);

      request.headers.contentType = ContentType.json;
      request.headers.set(HttpHeaders.acceptHeader, ContentType.json.mimeType);
      request.write(jsonEncode({'email': email, 'password': password}));

      final response = await request.close().timeout(_timeout);
      final responseBody = await response.transform(utf8.decoder).join();
      final json = _decodeJson(responseBody);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw AuthException(
          message: _readErrorMessage(json) ?? 'Login gagal.',
          statusCode: response.statusCode,
        );
      }

      final loginResponse = LoginResponse.fromJson(json, apiBaseUrl: baseUrl);
      if (loginResponse.token.isEmpty) {
        throw const AuthException(message: 'Token login tidak ditemukan.');
      }

      await saveSession(loginResponse, apiBaseUrl: baseUrl);

      return loginResponse;
    } on AuthException {
      rethrow;
    } on TimeoutException {
      throw AuthException(
        message: 'Koneksi login timeout: $baseUrl/login',
        isConnectionError: true,
      );
    } on SocketException {
      throw AuthException(
        message: 'Tidak bisa terhubung ke server: $baseUrl/login',
        isConnectionError: true,
      );
    } on FormatException {
      throw const AuthException(message: 'Response login tidak valid.');
    }
  }

  Future<LoginResponse> _googleLoginWithBaseUrl({
    required String baseUrl,
    required String idToken,
  }) async {
    try {
      final uri = Uri.parse('$baseUrl/google-login');
      final request = await _client.postUrl(uri).timeout(_timeout);

      request.headers.contentType = ContentType.json;
      request.headers.set(HttpHeaders.acceptHeader, ContentType.json.mimeType);
      request.write(jsonEncode({'id_token': idToken}));

      final response = await request.close().timeout(_timeout);
      final responseBody = await response.transform(utf8.decoder).join();
      final json = _decodeJson(responseBody);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw AuthException(
          message: _readErrorMessage(json) ?? 'Login Google gagal.',
          statusCode: response.statusCode,
        );
      }

      final loginResponse = LoginResponse.fromJson(json, apiBaseUrl: baseUrl);
      if (loginResponse.token.isEmpty) {
        throw const AuthException(message: 'Token login tidak ditemukan.');
      }

      await saveSession(loginResponse, apiBaseUrl: baseUrl);

      return loginResponse;
    } on AuthException {
      rethrow;
    } on TimeoutException {
      throw AuthException(
        message: 'Koneksi login Google timeout: $baseUrl/google-login',
        isConnectionError: true,
      );
    } on SocketException {
      throw AuthException(
        message: 'Tidak bisa terhubung ke server: $baseUrl/google-login',
        isConnectionError: true,
      );
    } on FormatException {
      throw const AuthException(message: 'Response login Google tidak valid.');
    }
  }

  Future<void> saveSession(LoginResponse response, {String? apiBaseUrl}) async {
    final prefs = await SharedPreferences.getInstance();

    if (apiBaseUrl != null && apiBaseUrl.isNotEmpty) {
      await prefs.setString('api_base_url', apiBaseUrl);
      await prefs.setString(
        'image_base_url',
        AppConfig.imageBaseUrlForApiBaseUrl(apiBaseUrl),
      );
    }

    await AppConfig.saveToken(response.token);
    await prefs.setString('auth_token', response.token);
    await _saveUser(response.user, prefs, apiBaseUrl: apiBaseUrl);
  }

  Future<void> refreshSession() async {
    final token = await getToken();
    if (token == null || token.isEmpty) return;

    final prefs = await SharedPreferences.getInstance();
    final savedBaseUrl = prefs.getString('api_base_url');
    final baseUrls = <String>[
      if (savedBaseUrl != null && savedBaseUrl.isNotEmpty) savedBaseUrl,
      _baseUrl,
      ..._fallbackBaseUrls,
    ].map((url) => url.replaceFirst(RegExp(r'/+$'), '')).toSet();

    AuthException? lastConnectionError;

    for (final baseUrl in baseUrls) {
      try {
        final user = await _fetchCurrentUser(baseUrl: baseUrl, token: token);
        await prefs.setString('api_base_url', baseUrl);
        await prefs.setString(
          'image_base_url',
          AppConfig.imageBaseUrlForApiBaseUrl(baseUrl),
        );
        await _saveUser(user, prefs, apiBaseUrl: baseUrl);
        return;
      } on AuthException catch (e) {
        if (!e.isConnectionError) return;
        lastConnectionError = e;
      }
    }

    if (lastConnectionError != null) return;
  }

  Future<void> updateProfile({
    required String name,
    required String studentId,
    required String studyProgram,
    required String major,
    required String institutionName,
    required String gender,
    String? avatarPath,
  }) async {
    final fields = {
      'name': name,
      'student_id': studentId,
      'study_program': studyProgram,
      'major': major,
      'institution_name': institutionName,
      'gender': gender,
    };

    final json = avatarPath == null || avatarPath.isEmpty
        ? await _requestWithFallback(
            method: 'PUT',
            endpoint: 'profile',
            jsonBody: fields,
          )
        : await _requestWithFallback(
            method: 'POST',
            endpoint: 'profile',
            fields: {...fields, '_method': 'PUT'},
            fileField: _MultipartFileField(name: 'avatar', path: avatarPath),
          );

    final prefs = await SharedPreferences.getInstance();
    final apiBaseUrl = prefs.getString('api_base_url');
    final userMap = _readUserMap(json);

    if (userMap != null) {
      final user = AuthUser.fromJson(userMap, apiBaseUrl: apiBaseUrl);
      await _saveUser(user, prefs, apiBaseUrl: apiBaseUrl);
      await prefs.remove('photo_local_${user.email}');
      return;
    }

    await refreshSession();
  }

  Future<void> updatePassword({
    required String currentPassword,
    required String password,
    required String passwordConfirmation,
  }) async {
    await _requestWithFallback(
      method: 'PUT',
      endpoint: 'profile/password',
      jsonBody: {
        'current_password': currentPassword,
        'password': password,
        'password_confirmation': passwordConfirmation,
      },
    );
  }

  Future<AuthUser> _fetchCurrentUser({
    required String baseUrl,
    required String token,
  }) async {
    try {
      final uri = Uri.parse('$baseUrl/me');
      final request = await _client.getUrl(uri).timeout(_timeout);

      request.headers.set(HttpHeaders.acceptHeader, ContentType.json.mimeType);
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');

      final response = await request.close().timeout(_timeout);
      final responseBody = await response.transform(utf8.decoder).join();
      final json = _decodeJson(responseBody);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw AuthException(
          message: _readErrorMessage(json) ?? 'Gagal memuat profil.',
          statusCode: response.statusCode,
        );
      }

      return AuthUser.fromJson(
        json['user'] as Map<String, dynamic>? ?? {},
        apiBaseUrl: baseUrl,
      );
    } on AuthException {
      rethrow;
    } on TimeoutException {
      throw AuthException(
        message: 'Koneksi profil timeout: $baseUrl/me',
        isConnectionError: true,
      );
    } on SocketException {
      throw AuthException(
        message: 'Tidak bisa terhubung ke server: $baseUrl/me',
        isConnectionError: true,
      );
    } on FormatException {
      throw const AuthException(message: 'Response profil tidak valid.');
    }
  }

  Future<Map<String, dynamic>> _requestWithFallback({
    required String method,
    required String endpoint,
    Map<String, dynamic>? jsonBody,
    Map<String, String>? fields,
    _MultipartFileField? fileField,
  }) async {
    final token = await getToken();
    if (token == null || token.isEmpty) {
      throw const AuthException(message: 'Token login tidak ditemukan.');
    }

    final prefs = await SharedPreferences.getInstance();
    final savedBaseUrl = prefs.getString('api_base_url');
    final baseUrls = <String>[
      if (savedBaseUrl != null && savedBaseUrl.isNotEmpty) savedBaseUrl,
      _baseUrl,
      ..._fallbackBaseUrls,
    ].map((url) => url.replaceFirst(RegExp(r'/+$'), '')).toSet();

    AuthException? lastConnectionError;

    for (final baseUrl in baseUrls) {
      try {
        final json = await _request(
          method: method,
          baseUrl: baseUrl,
          endpoint: endpoint,
          token: token,
          jsonBody: jsonBody,
          fields: fields,
          fileField: fileField,
        );

        await prefs.setString('api_base_url', baseUrl);
        await prefs.setString(
          'image_base_url',
          AppConfig.imageBaseUrlForApiBaseUrl(baseUrl),
        );

        return json;
      } on AuthException catch (e) {
        if (!e.isConnectionError) rethrow;
        lastConnectionError = e;
      }
    }

    throw lastConnectionError ??
        const AuthException(message: 'Tidak bisa terhubung ke server.');
  }

  Future<Map<String, dynamic>> _request({
    required String method,
    required String baseUrl,
    required String endpoint,
    required String token,
    Map<String, dynamic>? jsonBody,
    Map<String, String>? fields,
    _MultipartFileField? fileField,
  }) async {
    try {
      final uri = Uri.parse('$baseUrl/$endpoint');
      final request = switch (method) {
        'POST' => await _client.postUrl(uri).timeout(_timeout),
        'PUT' => await _client.putUrl(uri).timeout(_timeout),
        _ => await _client.getUrl(uri).timeout(_timeout),
      };

      request.headers.set(HttpHeaders.acceptHeader, ContentType.json.mimeType);
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');

      if (fileField != null) {
        await _writeMultipart(request, fields ?? {}, fileField);
      } else if (fields != null) {
        request.headers.contentType = ContentType(
          'application',
          'x-www-form-urlencoded',
          charset: 'utf-8',
        );
        request.write(Uri(queryParameters: fields).query);
      } else if (jsonBody != null) {
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode(jsonBody));
      }

      final response = await request.close().timeout(_timeout);
      final responseBody = await response.transform(utf8.decoder).join();
      final json = _decodeJson(responseBody);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw AuthException(
          message: _readErrorMessage(json) ?? 'Request gagal.',
          statusCode: response.statusCode,
        );
      }

      return json;
    } on AuthException {
      rethrow;
    } on TimeoutException {
      throw AuthException(
        message: 'Koneksi timeout: $baseUrl/$endpoint',
        isConnectionError: true,
      );
    } on SocketException {
      throw AuthException(
        message: 'Tidak bisa terhubung ke server: $baseUrl/$endpoint',
        isConnectionError: true,
      );
    } on FormatException {
      throw const AuthException(message: 'Response server tidak valid.');
    }
  }

  Future<void> _writeMultipart(
    HttpClientRequest request,
    Map<String, String> fields,
    _MultipartFileField fileField,
  ) async {
    final boundary =
        '----absensi-mobile-${DateTime.now().microsecondsSinceEpoch}';
    request.headers.contentType = ContentType(
      'multipart',
      'form-data',
      parameters: {'boundary': boundary},
    );

    for (final entry in fields.entries) {
      request.write('--$boundary\r\n');
      request.write(
        'Content-Disposition: form-data; name="${entry.key}"\r\n\r\n',
      );
      request.write('${entry.value}\r\n');
    }

    final file = File(fileField.path);
    final fileName = file.uri.pathSegments.isNotEmpty
        ? file.uri.pathSegments.last
        : 'avatar';

    request.write('--$boundary\r\n');
    request.write(
      'Content-Disposition: form-data; name="${fileField.name}"; filename="$fileName"\r\n',
    );
    request.write('Content-Type: ${_contentTypeForPath(file.path)}\r\n\r\n');
    await request.addStream(file.openRead());
    request.write('\r\n--$boundary--\r\n');
  }

  Future<void> _saveUser(
    AuthUser user,
    SharedPreferences prefs, {
    String? apiBaseUrl,
  }) async {
    final profile = user.profile;
    final email = user.email;

    await prefs.setInt('user_id', user.id);
    await prefs.setString('name', user.name);
    await prefs.setString('email', email);
    await prefs.setString('initial', user.initial);
    await prefs.setString('role', user.role);
    await prefs.setBool('is_active', user.isActive);

    if (user.phone != null) {
      await prefs.setString('phone', user.phone!);
    }

    if (user.username != null) {
      await prefs.setString('username', user.username!);
    }

    final avatarUrl = AppConfig.resolveImageUrl(
      user.avatarUrl,
      apiBaseUrl: apiBaseUrl,
    );
    if (avatarUrl.isNotEmpty) {
      await prefs.setString('photo', avatarUrl);
      await prefs.setString('photo_url_$email', avatarUrl);
    } else {
      await prefs.remove('photo');
      await prefs.remove('photo_url_$email');
    }

    await prefs.setString('nim_$email', profile.studentId);
    await prefs.setString('campus_$email', profile.institutionName);
    await prefs.setString('industry_$email', profile.industryName);
    await prefs.setString('company_$email', profile.industryName);
    await prefs.setString('major_$email', profile.major);
    await prefs.setString('prodi_$email', profile.studyProgram);
    await prefs.setString('gender_$email', profile.gender);
    await prefs.setString('division_$email', profile.division);
    await prefs.setString('supervisor_name_$email', profile.supervisorName);
    await prefs.setString(
      'supervisor_position_$email',
      profile.supervisorPosition,
    );
    await prefs.setString('internship_start_$email', profile.internshipStart);
    await prefs.setString('internship_end_$email', profile.internshipEnd);
    await prefs.setString('status_$email', profile.status);
  }

  Future<String?> getToken() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token') ?? prefs.getString('auth_token');
    AppConfig.token = token ?? '';
    return token;
  }

  Future<bool> isLoggedIn() async {
    final token = await getToken();
    return token != null && token.isNotEmpty;
  }

  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();

    await AppConfig.clearToken();
    await prefs.remove('auth_token');
    await prefs.remove('user_id');
    await prefs.remove('name');
    await prefs.remove('email');
    await prefs.remove('initial');
    await prefs.remove('role');
    await prefs.remove('is_active');
    await prefs.remove('phone');
    await prefs.remove('username');
    await prefs.remove('photo');
  }

  void dispose() {
    _client.close(force: true);
  }

  Map<String, dynamic> _decodeJson(String responseBody) {
    if (responseBody.isEmpty) return <String, dynamic>{};

    final decoded = jsonDecode(responseBody);
    if (decoded is Map<String, dynamic>) return decoded;

    throw const FormatException('Response login tidak valid.');
  }

  String? _readErrorMessage(Map<String, dynamic> json) {
    final message = json['message'];
    if (message is String && message.isNotEmpty) return message;

    final errors = json['errors'];
    if (errors is Map && errors.isNotEmpty) {
      final firstError = errors.values.first;
      if (firstError is List && firstError.isNotEmpty) {
        return firstError.first.toString();
      }

      return firstError.toString();
    }

    return null;
  }

  Map<String, dynamic>? _readUserMap(Map<String, dynamic> json) {
    final user = json['user'];
    if (user is Map) return Map<String, dynamic>.from(user);

    final data = json['data'];
    if (data is Map) {
      final nestedUser = data['user'];
      if (nestedUser is Map) return Map<String, dynamic>.from(nestedUser);
      return Map<String, dynamic>.from(data);
    }

    return null;
  }

  String _contentTypeForPath(String path) {
    final extension = path.split('.').last.toLowerCase();

    return switch (extension) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'gif' => 'image/gif',
      'webp' => 'image/webp',
      _ => 'application/octet-stream',
    };
  }
}

class _MultipartFileField {
  const _MultipartFileField({required this.name, required this.path});

  final String name;
  final String path;
}

class LoginResponse {
  const LoginResponse({
    required this.message,
    required this.token,
    required this.user,
  });

  final String message;
  final String token;
  final AuthUser user;

  factory LoginResponse.fromJson(
    Map<String, dynamic> json, {
    String? apiBaseUrl,
  }) {
    return LoginResponse(
      message: json['message'] as String? ?? '',
      token: json['token'] as String? ?? '',
      user: AuthUser.fromJson(
        json['user'] as Map<String, dynamic>? ?? {},
        apiBaseUrl: apiBaseUrl,
      ),
    );
  }

  Map<String, dynamic> toJson() {
    return {'message': message, 'token': token, 'user': user.toJson()};
  }
}

class AuthUser {
  const AuthUser({
    required this.id,
    required this.name,
    required this.initial,
    required this.email,
    required this.role,
    required this.isActive,
    required this.profile,
    this.username,
    this.phone,
    this.avatarUrl,
  });

  final int id;
  final String name;
  final String initial;
  final String email;
  final String? username;
  final String? phone;
  final String role;
  final bool isActive;
  final String? avatarUrl;
  final InternProfile profile;

  factory AuthUser.fromJson(Map<String, dynamic> json, {String? apiBaseUrl}) {
    final avatarUrl = _firstString(json, [
      'avatar_url',
      'photo_url',
      'image_url',
      'avatar_path',
      'photo',
      'image',
    ]);

    return AuthUser(
      id: json['id'] as int? ?? 0,
      name: json['name'] as String? ?? '',
      initial: json['initial'] as String? ?? '',
      email: json['email'] as String? ?? '',
      username: json['username'] as String?,
      phone: json['phone'] as String?,
      role: json['role'] as String? ?? '',
      isActive: json['is_active'] as bool? ?? false,
      avatarUrl: AppConfig.resolveImageUrl(avatarUrl, apiBaseUrl: apiBaseUrl),
      profile: InternProfile.fromJson(
        json['profile'] as Map<String, dynamic>? ?? {},
      ),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'initial': initial,
      'email': email,
      'username': username,
      'phone': phone,
      'role': role,
      'is_active': isActive,
      'avatar_url': avatarUrl,
      'profile': profile.toJson(),
    };
  }
}

String? _firstString(Map<String, dynamic> json, List<String> keys) {
  for (final key in keys) {
    final value = json[key];
    if (value is String && value.trim().isNotEmpty) {
      return value;
    }
  }

  return null;
}

class InternProfile {
  const InternProfile({
    required this.studentId,
    required this.institutionName,
    required this.industryName,
    required this.major,
    required this.studyProgram,
    required this.division,
    required this.supervisorName,
    required this.supervisorPosition,
    required this.gender,
    required this.internshipStart,
    required this.internshipEnd,
    required this.status,
  });

  final String studentId;
  final String institutionName;
  final String industryName;
  final String major;
  final String studyProgram;
  final String division;
  final String supervisorName;
  final String supervisorPosition;
  final String gender;
  final String internshipStart;
  final String internshipEnd;
  final String status;

  factory InternProfile.fromJson(Map<String, dynamic> json) {
    return InternProfile(
      studentId: json['student_id'] as String? ?? '',
      institutionName: json['institution_name'] as String? ?? '',
      industryName:
          _firstString(json, [
            'industry_name',
            'company_name',
            'industry',
            'company',
            'nama_industri',
            'tempat_magang',
          ]) ??
          '',
      major: json['major'] as String? ?? '',
      studyProgram: json['study_program'] as String? ?? '',
      division: json['division'] as String? ?? '',
      supervisorName: json['supervisor_name'] as String? ?? '',
      supervisorPosition:
          _firstString(json, [
            'supervisor_position',
            'mentor_position',
            'industry_supervisor_position',
            'jabatan',
            'position',
          ]) ??
          '',
      gender: json['gender'] as String? ?? '',
      internshipStart: json['internship_start'] as String? ?? '',
      internshipEnd: json['internship_end'] as String? ?? '',
      status: json['status'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'student_id': studentId,
      'institution_name': institutionName,
      'industry_name': industryName,
      'major': major,
      'study_program': studyProgram,
      'division': division,
      'supervisor_name': supervisorName,
      'supervisor_position': supervisorPosition,
      'gender': gender,
      'internship_start': internshipStart,
      'internship_end': internshipEnd,
      'status': status,
    };
  }
}

class AuthException implements Exception {
  const AuthException({
    required this.message,
    this.statusCode,
    this.isConnectionError = false,
  });

  final String message;
  final int? statusCode;
  final bool isConnectionError;

  @override
  String toString() {
    if (statusCode == null) return message;
    return '$message ($statusCode)';
  }
}
