class Activity {
  int? id;
  String title;
  String date;
  String? startTime;
  String? endTime;

  Activity({
    this.id,
    required this.title,
    required this.date,
    this.startTime,
    this.endTime,
  });

  Map<String, dynamic> toJson() {
    return {
      "id": id,
      "title": title,
      "date": date,
      "startTime": startTime,
      "endTime": endTime,
    };
  }

  factory Activity.fromJson(Map<String, dynamic> json) {
    return Activity(
      id: _readInt(json["id"]),
      title: json["title"] as String? ?? "",
      date: json["date"] as String? ?? "",
      startTime: json["startTime"] as String?,
      endTime: json["endTime"] as String?,
    );
  }

  static int? _readInt(dynamic value) {
    if (value is int) return value;
    if (value is String) return int.tryParse(value);
    return null;
  }
}
