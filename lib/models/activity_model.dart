class Activity {
  String title;
  String date;

  Activity({
    required this.title,
    required this.date,
  });

   Map<String, dynamic> toJson() {
    return {
      "title": title,
      "date": date,
    };
  }

  factory Activity.fromJson(Map<String, dynamic> json) {
    return Activity(
      title: json["title"],
      date: json["date"],
    );
  }
}