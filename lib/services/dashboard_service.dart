import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:absensi_mobile/config/app_config.dart';
import 'package:shared_preferences/shared_preferences.dart';

class DashboardService {
  DashboardService({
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

  Future<DashboardData> fetchDashboard() async {
    final json = await _requestWithFallback(
      method: 'GET',
      endpoint: 'dashboard',
    );

    return DashboardData.fromJson(json);
  }

  Future<MonthlyAttendanceData> fetchMonthlyAttendance({
    required int month,
    required int year,
  }) async {
    final json = await _requestWithFallback(
      method: 'GET',
      endpoint: 'attendances/monthly?month=$month&year=$year',
    );

    return MonthlyAttendanceData.fromJson(json);
  }

  Future<MonthlyExportData> fetchMonthlyExport({
    required int month,
    required int year,
  }) async {
    return _downloadWithFallback(
      endpoint: 'attendances/monthly/export?month=$month&year=$year',
      fallbackFilename:
          'daftar-hadir-${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}.pdf',
    );
  }

  Future<void> checkIn({double? latitude, double? longitude}) async {
    await _requestWithFallback(
      method: 'POST',
      endpoint: 'attendances/check-in',
      body: {
        if (latitude != null) 'latitude': latitude,
        if (longitude != null) 'longitude': longitude,
      },
    );
  }

  Future<void> checkOut({double? latitude, double? longitude}) async {
    await _requestWithFallback(
      method: 'POST',
      endpoint: 'attendances/check-out',
      body: {
        if (latitude != null) 'latitude': latitude,
        if (longitude != null) 'longitude': longitude,
      },
    );
  }

  Future<Map<String, dynamic>> _requestWithFallback({
    required String method,
    required String endpoint,
    Map<String, dynamic>? body,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token') ?? prefs.getString('auth_token');
    if (token == null || token.isEmpty) {
      throw const DashboardException(message: 'Token login tidak ditemukan.');
    }

    final savedBaseUrl = prefs.getString('api_base_url');
    final baseUrls = <String>[
      if (savedBaseUrl != null && savedBaseUrl.isNotEmpty) savedBaseUrl,
      _baseUrl,
      ..._fallbackBaseUrls,
    ].map((url) => url.replaceFirst(RegExp(r'/+$'), '')).toSet();

    DashboardException? lastConnectionError;

    for (final baseUrl in baseUrls) {
      try {
        final json = await _request(
          method: method,
          baseUrl: baseUrl,
          endpoint: endpoint,
          token: token,
          body: body,
        );

        await prefs.setString('api_base_url', baseUrl);
        await prefs.setString(
          'image_base_url',
          AppConfig.imageBaseUrlForApiBaseUrl(baseUrl),
        );

        return json;
      } on DashboardException catch (e) {
        if (!e.isConnectionError) rethrow;
        lastConnectionError = e;
      }
    }

    throw lastConnectionError ??
        DashboardException(message: 'Tidak bisa terhubung ke server.');
  }

  Future<MonthlyExportData> _downloadWithFallback({
    required String endpoint,
    required String fallbackFilename,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token') ?? prefs.getString('auth_token');
    if (token == null || token.isEmpty) {
      throw const DashboardException(message: 'Token login tidak ditemukan.');
    }

    final savedBaseUrl = prefs.getString('api_base_url');
    final baseUrls = <String>[
      if (savedBaseUrl != null && savedBaseUrl.isNotEmpty) savedBaseUrl,
      _baseUrl,
      ..._fallbackBaseUrls,
    ].map((url) => url.replaceFirst(RegExp(r'/+$'), '')).toSet();

    DashboardException? lastConnectionError;

    for (final baseUrl in baseUrls) {
      try {
        final export = await _download(
          baseUrl: baseUrl,
          endpoint: endpoint,
          token: token,
          fallbackFilename: fallbackFilename,
        );

        await prefs.setString('api_base_url', baseUrl);
        await prefs.setString(
          'image_base_url',
          AppConfig.imageBaseUrlForApiBaseUrl(baseUrl),
        );

        return export;
      } on DashboardException catch (e) {
        if (!e.isConnectionError) rethrow;
        lastConnectionError = e;
      }
    }

    throw lastConnectionError ??
        DashboardException(message: 'Tidak bisa terhubung ke server.');
  }

  Future<Map<String, dynamic>> _request({
    required String method,
    required String baseUrl,
    required String endpoint,
    required String token,
    Map<String, dynamic>? body,
  }) async {
    try {
      final uri = Uri.parse('$baseUrl/$endpoint');
      final request = method == 'POST'
          ? await _client.postUrl(uri).timeout(_timeout)
          : await _client.getUrl(uri).timeout(_timeout);

      request.headers.set(HttpHeaders.acceptHeader, ContentType.json.mimeType);
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');

      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode(body));
      }

      final response = await request.close().timeout(_timeout);
      final responseBody = await response.transform(utf8.decoder).join();
      final json = _decodeJson(responseBody);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw DashboardException(
          message: _readErrorMessage(json) ?? 'Request dashboard gagal.',
          statusCode: response.statusCode,
        );
      }

      return json;
    } on DashboardException {
      rethrow;
    } on TimeoutException {
      throw DashboardException(
        message: 'Koneksi dashboard timeout: $baseUrl/$endpoint',
        isConnectionError: true,
      );
    } on SocketException {
      throw DashboardException(
        message: 'Tidak bisa terhubung ke server: $baseUrl/$endpoint',
        isConnectionError: true,
      );
    } on FormatException {
      throw const DashboardException(
        message: 'Response dashboard tidak valid.',
      );
    }
  }

  Future<MonthlyExportData> _download({
    required String baseUrl,
    required String endpoint,
    required String token,
    required String fallbackFilename,
  }) async {
    try {
      final uri = Uri.parse('$baseUrl/$endpoint');
      final request = await _client.getUrl(uri).timeout(_timeout);

      request.headers.set(HttpHeaders.acceptHeader, 'application/pdf');
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');

      final response = await request.close().timeout(_timeout);
      final bytesBuilder = BytesBuilder();
      await for (final chunk in response) {
        bytesBuilder.add(chunk);
      }
      final bytes = bytesBuilder.takeBytes();

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw DashboardException(
          message:
              _readErrorMessage(_decodeJson(utf8.decode(bytes))) ??
              'Download PDF gagal.',
          statusCode: response.statusCode,
        );
      }

      final contentDisposition = response.headers.value('content-disposition');

      return MonthlyExportData(
        filename: _filenameFromDisposition(
          contentDisposition,
          fallbackFilename,
        ),
        bytes: bytes,
      );
    } on DashboardException {
      rethrow;
    } on TimeoutException {
      throw DashboardException(
        message: 'Koneksi download PDF timeout: $baseUrl/$endpoint',
        isConnectionError: true,
      );
    } on SocketException {
      throw DashboardException(
        message: 'Tidak bisa terhubung ke server: $baseUrl/$endpoint',
        isConnectionError: true,
      );
    } on FormatException {
      throw const DashboardException(message: 'Response PDF tidak valid.');
    }
  }

  Map<String, dynamic> _decodeJson(String responseBody) {
    if (responseBody.isEmpty) return <String, dynamic>{};

    final decoded = jsonDecode(responseBody);
    if (decoded is Map<String, dynamic>) return decoded;

    throw const FormatException('Response dashboard tidak valid.');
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

  String _filenameFromDisposition(String? disposition, String fallback) {
    if (disposition == null || disposition.isEmpty) return fallback;

    final encodedMatch = RegExp(
      r"filename\*=UTF-8''([^;]+)",
      caseSensitive: false,
    ).firstMatch(disposition);
    if (encodedMatch != null) {
      return Uri.decodeComponent(encodedMatch.group(1) ?? fallback);
    }

    final quotedMatch = RegExp(
      r'filename="?([^";]+)"?',
      caseSensitive: false,
    ).firstMatch(disposition);

    return quotedMatch?.group(1) ?? fallback;
  }

  void dispose() {
    _client.close(force: true);
  }
}

class DashboardData {
  const DashboardData({
    this.checkInTime,
    this.checkOutTime,
    required this.present,
    required this.permit,
    required this.absent,
    required this.workdays,
    required this.canCheckIn,
    required this.canCheckOut,
    required this.recentActivities,
  });

  final String? checkInTime;
  final String? checkOutTime;
  final int present;
  final int permit;
  final int absent;
  final int workdays;
  final bool canCheckIn;
  final bool canCheckOut;
  final List<DashboardRecentActivity> recentActivities;

  factory DashboardData.fromJson(Map<String, dynamic> json) {
    final attendance = json['attendance_today'] is Map
        ? Map<String, dynamic>.from(json['attendance_today'] as Map)
        : null;
    final statistics = json['monthly_statistics'] is Map
        ? Map<String, dynamic>.from(json['monthly_statistics'] as Map)
        : <String, dynamic>{};
    final actions = json['quick_actions'] is Map
        ? Map<String, dynamic>.from(json['quick_actions'] as Map)
        : <String, dynamic>{};
    final rawRecentActivities = json['recent_activities'] is List
        ? json['recent_activities'] as List
        : const [];

    return DashboardData(
      checkInTime: _stringValue(attendance?['check_in_time']),
      checkOutTime: _stringValue(attendance?['check_out_time']),
      present: _intValue(statistics['present']),
      permit: _intValue(statistics['permit']),
      absent: _intValue(statistics['absent']),
      workdays: _intValue(statistics['workdays'], fallback: 30),
      canCheckIn: actions['can_check_in'] is bool
          ? actions['can_check_in'] as bool
          : attendance?['check_in_time'] == null,
      canCheckOut: actions['can_check_out'] is bool
          ? actions['can_check_out'] as bool
          : attendance?['check_in_time'] != null &&
                attendance?['check_out_time'] == null,
      recentActivities: rawRecentActivities
          .whereType<Map>()
          .map(
            (activity) => DashboardRecentActivity.fromJson(
              Map<String, dynamic>.from(activity),
            ),
          )
          .toList(),
    );
  }
}

class DashboardRecentActivity {
  const DashboardRecentActivity({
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

  factory DashboardRecentActivity.fromJson(Map<String, dynamic> json) {
    return DashboardRecentActivity(
      id: _readNullableInt(json['id']),
      title: _stringValue(json['title']) ?? '',
      date:
          _stringValue(json['date']) ??
          _stringValue(json['activity_date']) ??
          '',
      startTime:
          _stringValue(json['start_time']) ?? _stringValue(json['startTime']),
      endTime:
          _stringValue(json['end_time']) ??
          _stringValue(json['endTime']) ??
          _stringValue(json['finish_time']) ??
          _stringValue(json['finishTime']),
    );
  }
}

class DashboardException implements Exception {
  const DashboardException({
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

class MonthlyAttendanceData {
  const MonthlyAttendanceData({
    required this.present,
    required this.permit,
    required this.absent,
    required this.workdays,
    required this.days,
    required this.canCheckIn,
    required this.canCheckOut,
    this.checkInTime,
    this.checkOutTime,
  });

  final int present;
  final int permit;
  final int absent;
  final int workdays;
  final List<MonthlyAttendanceDay> days;
  final bool canCheckIn;
  final bool canCheckOut;
  final String? checkInTime;
  final String? checkOutTime;

  factory MonthlyAttendanceData.fromJson(Map<String, dynamic> json) {
    final summary = json['summary'] is Map
        ? Map<String, dynamic>.from(json['summary'] as Map)
        : <String, dynamic>{};
    final calendar = json['calendar'] is Map
        ? Map<String, dynamic>.from(json['calendar'] as Map)
        : <String, dynamic>{};
    final actions = json['actions'] is Map
        ? Map<String, dynamic>.from(json['actions'] as Map)
        : <String, dynamic>{};
    final todayAttendance = json['today_attendance'] is Map
        ? Map<String, dynamic>.from(json['today_attendance'] as Map)
        : null;
    final rawDays = calendar['days'] is List
        ? calendar['days'] as List
        : const [];

    return MonthlyAttendanceData(
      present: _intValue(summary['present']),
      permit: _intValue(summary['permit']),
      absent: _intValue(summary['absent']),
      workdays: _intValue(summary['workdays']),
      days: rawDays
          .whereType<Map>()
          .map(
            (day) =>
                MonthlyAttendanceDay.fromJson(Map<String, dynamic>.from(day)),
          )
          .toList(),
      canCheckIn: actions['can_check_in'] is bool
          ? actions['can_check_in'] as bool
          : todayAttendance?['check_in_time'] == null,
      canCheckOut: actions['can_check_out'] is bool
          ? actions['can_check_out'] as bool
          : todayAttendance?['check_in_time'] != null &&
                todayAttendance?['check_out_time'] == null,
      checkInTime: _stringValue(todayAttendance?['check_in_time']),
      checkOutTime: _stringValue(todayAttendance?['check_out_time']),
    );
  }
}

class MonthlyAttendanceDay {
  const MonthlyAttendanceDay({
    required this.date,
    required this.day,
    this.status,
    this.permitMarker,
    this.isToday = false,
    this.isFuture = false,
    this.isWeekend = false,
    this.checkInTime,
    this.checkOutTime,
    this.permitType,
  });

  final String date;
  final int day;
  final String? status;
  final String? permitMarker;
  final bool isToday;
  final bool isFuture;
  final bool isWeekend;
  final String? checkInTime;
  final String? checkOutTime;
  final String? permitType;

  factory MonthlyAttendanceDay.fromJson(Map<String, dynamic> json) {
    return MonthlyAttendanceDay(
      date: _stringValue(json['date']) ?? '',
      day: _intValue(json['day']),
      status: _stringValue(json['status']),
      permitMarker: _stringValue(json['permit_marker']),
      isToday: json['is_today'] == true,
      isFuture: json['is_future'] == true,
      isWeekend: json['is_weekend'] == true,
      checkInTime: _stringValue(json['check_in_time']),
      checkOutTime: _stringValue(json['check_out_time']),
      permitType: _stringValue(json['permit_type']),
    );
  }
}

class MonthlyExportData {
  const MonthlyExportData({required this.filename, required this.bytes});

  final String filename;
  final Uint8List bytes;

  factory MonthlyExportData.fromJson(Map<String, dynamic> json) {
    final export = json['export'] is Map
        ? Map<String, dynamic>.from(json['export'] as Map)
        : <String, dynamic>{};

    return MonthlyExportData(
      filename: _stringValue(export['filename']) ?? 'monthly-absence.pdf',
      bytes: Uint8List(0),
    );
  }
}

String? _stringValue(dynamic value) {
  if (value == null) return null;

  final text = value.toString();
  return text.isEmpty ? null : text;
}

int _intValue(dynamic value, {int fallback = 0}) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? fallback;
}

int? _readNullableInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '');
}
