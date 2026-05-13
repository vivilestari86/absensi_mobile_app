import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:absensi_mobile/config/app_config.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MobileSyncService {
  MobileSyncService({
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

  Future<void> submitPermit({
    required String type,
    required DateTime date,
    required String reason,
    String? attachmentPath,
  }) async {
    await _requestWithFallback(
      method: 'POST',
      endpoint: 'permits',
      fields: {
        'type': type,
        'permit_date': _formatDate(date),
        'reason': reason,
      },
      fileField: attachmentPath == null || attachmentPath.isEmpty
          ? null
          : MultipartFileField(name: 'attachment', path: attachmentPath),
    );
  }

  Future<SyncedActivity> submitActivity({
    required DateTime date,
    required String title,
    required String description,
    required String startTime,
    required String endTime,
  }) async {
    final json = await _requestWithFallback(
      method: 'POST',
      endpoint: 'activities',
      jsonBody: {
        'activity_date': _formatDate(date),
        'start_time': startTime,
        'end_time': endTime,
        'title': title,
        'description': description,
        'status': 'submitted',
      },
    );

    return SyncedActivity.fromJson(
      Map<String, dynamic>.from(json['data'] as Map? ?? {}),
    );
  }

  Future<SyncedActivity> updateActivity({
    required int id,
    required DateTime date,
    required String title,
    required String description,
    required String startTime,
    required String endTime,
  }) async {
    final json = await _requestWithFallback(
      method: 'PUT',
      endpoint: 'activities/$id',
      jsonBody: {
        'activity_date': _formatDate(date),
        'start_time': startTime,
        'end_time': endTime,
        'title': title,
        'description': description,
        'status': 'submitted',
      },
    );

    return SyncedActivity.fromJson(
      Map<String, dynamic>.from(json['data'] as Map? ?? {}),
    );
  }

  Future<void> deleteActivity(int id) async {
    await _requestWithFallback(method: 'DELETE', endpoint: 'activities/$id');
  }

  Future<List<SyncedActivity>> fetchWeeklyActivities(DateTime date) async {
    final json = await _requestWithFallback(
      method: 'GET',
      endpoint: 'activities/weekly?date=${_formatDate(date)}',
    );

    final items = json['items'];
    if (items is! List) return [];

    return items
        .whereType<Map>()
        .map((item) => SyncedActivity.fromJson(Map<String, dynamic>.from(item)))
        .toList();
  }

  Future<List<SyncedActivity>> fetchActivities() async {
    final json = await _requestWithFallback(
      method: 'GET',
      endpoint: 'activities',
    );

    final items = json['data'] is List
        ? json['data'] as List
        : (json['items'] is List ? json['items'] as List : const []);

    return items
        .whereType<Map>()
        .map((item) => SyncedActivity.fromJson(Map<String, dynamic>.from(item)))
        .toList();
  }

  Future<Map<String, dynamic>> fetchWeeklyExport(DateTime date) async {
    final json = await _requestWithFallback(
      method: 'GET',
      endpoint: 'activities/weekly/export?date=${_formatDate(date)}',
    );

    final export = json['export'];
    if (export is Map) {
      return Map<String, dynamic>.from(export);
    }

    final data = json['data'];
    if (data is Map) {
      final nestedExport = data['export'];
      if (nestedExport is Map) {
        return Map<String, dynamic>.from(nestedExport);
      }

      return Map<String, dynamic>.from(data);
    }

    return json;
  }

  Future<Map<String, dynamic>> _requestWithFallback({
    required String method,
    required String endpoint,
    Map<String, dynamic>? jsonBody,
    Map<String, String>? fields,
    MultipartFileField? fileField,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token') ?? prefs.getString('auth_token');
    if (token == null || token.isEmpty) {
      throw const MobileSyncException(message: 'Token login tidak ditemukan.');
    }

    final savedBaseUrl = prefs.getString('api_base_url');
    final baseUrls = <String>[
      if (savedBaseUrl != null && savedBaseUrl.isNotEmpty) savedBaseUrl,
      _baseUrl,
      ..._fallbackBaseUrls,
    ].map((url) => url.replaceFirst(RegExp(r'/+$'), '')).toSet();

    MobileSyncException? lastConnectionError;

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
      } on MobileSyncException catch (e) {
        if (!e.isConnectionError) rethrow;
        lastConnectionError = e;
      }
    }

    throw lastConnectionError ??
        const MobileSyncException(message: 'Tidak bisa terhubung ke server.');
  }

  Future<Map<String, dynamic>> _request({
    required String method,
    required String baseUrl,
    required String endpoint,
    required String token,
    Map<String, dynamic>? jsonBody,
    Map<String, String>? fields,
    MultipartFileField? fileField,
  }) async {
    try {
      final uri = Uri.parse('$baseUrl/$endpoint');
      final request = switch (method) {
        'POST' => await _client.postUrl(uri).timeout(_timeout),
        'PUT' => await _client.putUrl(uri).timeout(_timeout),
        'DELETE' => await _client.deleteUrl(uri).timeout(_timeout),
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
        throw MobileSyncException(
          message: _readErrorMessage(json) ?? 'Sinkronisasi gagal.',
          statusCode: response.statusCode,
        );
      }

      return json;
    } on MobileSyncException {
      rethrow;
    } on TimeoutException {
      throw MobileSyncException(
        message: 'Koneksi timeout: $baseUrl/$endpoint',
        isConnectionError: true,
      );
    } on SocketException {
      throw MobileSyncException(
        message: 'Tidak bisa terhubung ke server: $baseUrl/$endpoint',
        isConnectionError: true,
      );
    } on FormatException {
      throw const MobileSyncException(message: 'Response server tidak valid.');
    }
  }

  Future<void> _writeMultipart(
    HttpClientRequest request,
    Map<String, String> fields,
    MultipartFileField fileField,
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
        : 'attachment';

    request.write('--$boundary\r\n');
    request.write(
      'Content-Disposition: form-data; name="${fileField.name}"; filename="$fileName"\r\n',
    );
    request.write('Content-Type: application/octet-stream\r\n\r\n');
    await request.addStream(file.openRead());
    request.write('\r\n--$boundary--\r\n');
  }

  Map<String, dynamic> _decodeJson(String responseBody) {
    if (responseBody.isEmpty) return <String, dynamic>{};

    final decoded = jsonDecode(responseBody);
    if (decoded is Map<String, dynamic>) return decoded;

    throw const FormatException('Response server tidak valid.');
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

  String _formatDate(DateTime date) {
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '${date.year}-$month-$day';
  }

  void dispose() {
    _client.close(force: true);
  }
}

class MultipartFileField {
  const MultipartFileField({required this.name, required this.path});

  final String name;
  final String path;
}

class SyncedActivity {
  const SyncedActivity({
    required this.id,
    required this.title,
    required this.date,
    this.startTime,
    this.endTime,
  });

  final int? id;
  final String title;
  final String date;
  final String? startTime;
  final String? endTime;

  factory SyncedActivity.fromJson(Map<String, dynamic> json) {
    return SyncedActivity(
      id: _readInt(json['id']),
      title: json['title'] as String? ?? '',
      date:
          json['activity_date'] as String? ??
          json['activity_day'] as String? ??
          '',
      startTime: json['start_time'] as String?,
      endTime: json['end_time'] as String?,
    );
  }

  static int? _readInt(dynamic value) {
    if (value is int) return value;
    if (value is String) return int.tryParse(value);
    return null;
  }
}

class MobileSyncException implements Exception {
  const MobileSyncException({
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
