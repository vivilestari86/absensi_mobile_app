import 'dart:convert';

import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/activity_model.dart';

class ActivityData {
  static List<Activity> activities = [];
  static const String _legacyStorageKey = 'activities';

  /// SAVE KE STORAGE
  static Future<void> saveActivities() async {
    final prefs = await SharedPreferences.getInstance();
    final storageKey = _storageKeyForCurrentUser(prefs);

    _sortActivities();
    List<String> data = activities.map((e) => jsonEncode(e.toJson())).toList();

    await prefs.setStringList(storageKey, data);
  }

  ///LOAD DARI STORAGE
  static Future<void> loadActivities() async {
    final prefs = await SharedPreferences.getInstance();
    final storageKey = _storageKeyForCurrentUser(prefs);

    List<String>? data = prefs.getStringList(storageKey);

    if (data != null) {
      activities = data.map(_decodeActivity).whereType<Activity>().toList();
      _sortActivities();
    } else {
      activities = [];
    }
  }

  static void clear() {
    activities = [];
  }

  static void upsertActivity(Activity activity) {
    upsertActivities([activity]);
  }

  static void upsertActivities(List<Activity> incomingActivities) {
    for (final incoming in incomingActivities) {
      final mergedIncoming = _mergeWithExisting(incoming);

      if (incoming.id != null) {
        activities.removeWhere(
          (existing) =>
              existing.id == incoming.id ||
              (existing.id == null &&
                  _contentKey(existing) == _contentKey(incoming)),
        );
      } else {
        activities.removeWhere(
          (existing) =>
              existing.id == null &&
              _contentKey(existing) == _contentKey(incoming),
        );
      }

      activities.add(mergedIncoming);
    }

    _sortActivities();
  }

  static void removeActivityById(int id) {
    activities.removeWhere((activity) => activity.id == id);
  }

  static List<Activity> activitiesForWeek(DateTime date) {
    final startOfWeek = _dateOnly(
      date.subtract(Duration(days: date.weekday - 1)),
    );
    final endOfWeek = startOfWeek.add(const Duration(days: 4));

    return activities.where((activity) {
      final activityDate = parseActivityDate(activity.date);
      if (activityDate == null) return false;

      final normalizedDate = _dateOnly(activityDate);
      return !normalizedDate.isBefore(startOfWeek) &&
          !normalizedDate.isAfter(endOfWeek);
    }).toList();
  }

  static String formatStorageDate(DateTime date) {
    return DateFormat('yyyy-MM-dd').format(date);
  }

  static DateTime? parseActivityDate(String value) {
    if (value.isEmpty) return null;

    final parsedDate = DateTime.tryParse(value);
    if (parsedDate != null) return parsedDate;

    final formats = [
      DateFormat('EEEE, MMMM d, y'),
      DateFormat('MMMM d, y'),
      DateFormat('dd/MM/yyyy'),
      DateFormat('MM/dd/yyyy'),
    ];

    for (final format in formats) {
      try {
        return format.parseStrict(value);
      } on FormatException {
        // Try the next supported display format.
      }
    }

    return null;
  }

  static Activity? _decodeActivity(String value) {
    try {
      return Activity.fromJson(
        Map<String, dynamic>.from(jsonDecode(value) as Map),
      );
    } catch (_) {
      return null;
    }
  }

  static Activity _mergeWithExisting(Activity incoming) {
    final existing = _matchingActivityById(incoming.id);
    if (existing == null) return incoming;

    return Activity(
      id: incoming.id ?? existing.id,
      title: incoming.title.isEmpty ? existing.title : incoming.title,
      date: incoming.date.isEmpty ? existing.date : incoming.date,
      startTime: _nonEmpty(incoming.startTime) ?? existing.startTime,
      endTime: _nonEmpty(incoming.endTime) ?? existing.endTime,
    );
  }

  static Activity? _matchingActivityById(int? id) {
    if (id == null) return null;

    for (final activity in activities) {
      if (activity.id == id) return activity;
    }

    return null;
  }

  static String? _nonEmpty(String? value) {
    final text = value?.trim();
    return text == null || text.isEmpty ? null : text;
  }

  static String _contentKey(Activity activity) {
    final date = parseActivityDate(activity.date);
    final normalizedDate = date == null
        ? activity.date
        : formatStorageDate(date);

    return [
      normalizedDate,
      activity.title.trim().toLowerCase(),
      activity.startTime ?? '',
      activity.endTime ?? '',
    ].join('|');
  }

  static DateTime _dateOnly(DateTime date) {
    return DateTime(date.year, date.month, date.day);
  }

  static String _storageKeyForCurrentUser(SharedPreferences prefs) {
    final userId = prefs.getInt('user_id');
    if (userId != null && userId > 0) {
      return 'activities_user_$userId';
    }

    final email = (prefs.getString('email') ?? '').trim().toLowerCase();
    if (email.isEmpty) return _legacyStorageKey;

    return 'activities_email_${base64Url.encode(utf8.encode(email))}';
  }

  static void _sortActivities() {
    activities.sort((a, b) {
      final aDate = parseActivityDate(a.date);
      final bDate = parseActivityDate(b.date);

      if (aDate != null && bDate != null) {
        final dateComparison = bDate.compareTo(aDate);
        if (dateComparison != 0) return dateComparison;
      } else if (aDate != null) {
        return -1;
      } else if (bDate != null) {
        return 1;
      }

      final aTime = a.startTime ?? '';
      final bTime = b.startTime ?? '';
      return bTime.compareTo(aTime);
    });
  }
}
