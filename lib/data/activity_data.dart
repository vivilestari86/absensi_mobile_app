import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/activity_model.dart';

class ActivityData {
  static List<Activity> activities = [];

  /// SAVE KE STORAGE
  static Future<void> saveActivities() async {
    final prefs = await SharedPreferences.getInstance();

    List<String> data =
        activities.map((e) => jsonEncode(e.toJson())).toList();

    await prefs.setStringList('activities', data);
  }

  ///LOAD DARI STORAGE
  static Future<void> loadActivities() async {
    final prefs = await SharedPreferences.getInstance();

    List<String>? data = prefs.getStringList('activities');

    if (data != null) {
      activities =
          data.map((e) => Activity.fromJson(jsonDecode(e))).toList();
    }
  }
}