import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'permit_screen.dart';
import 'package:absensi_mobile/screens/attendance_popup.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';

class MonthlyAbsenceScreen extends StatefulWidget {
  const MonthlyAbsenceScreen({super.key});

  @override
  State<MonthlyAbsenceScreen> createState() => _MonthlyAbsenceScreenState();
}

class _MonthlyAbsenceScreenState extends State<MonthlyAbsenceScreen> with SingleTickerProviderStateMixin {
  DateTime selectedDate = DateTime.now();
  String? checkInTime;
  String? checkOutTime;

  Map<String, dynamic> monthlyData = {};
  
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    loadMonthlyData();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    )..forward();
    _fadeAnimation = CurvedAnimation(parent: _animationController, curve: Curves.easeOut);
    _scaleAnimation = Tween<double>(begin: 0.9, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeOutBack),
    );
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  /// 🔥 LOAD DATA
  Future<void> loadMonthlyData() async {
    final prefs = await SharedPreferences.getInstance();
    final data = prefs.getString("monthly_data");

    if (data != null) {
      monthlyData = jsonDecode(data);
    }

    setState(() {});
  }

  /// 🔥 SIMPAN STATUS
  Future<void> saveMonthlyStatus(String status) async {
    final prefs = await SharedPreferences.getInstance();

    String today = DateFormat('yyyy-MM-dd').format(DateTime.now());

    monthlyData[today] = status;

    await prefs.setString("monthly_data", jsonEncode(monthlyData));
    setState(() {});
  }

  /// 🔥 AUTO ABSENT JAM 16:00
  Future<void> checkAutoAbsent() async {
    final now = DateTime.now();

    if (now.hour >= 16) {
      String today = DateFormat('yyyy-MM-dd').format(now);

      if (!monthlyData.containsKey(today)) {
        await saveMonthlyStatus("absent");
      }
    }
  }

  /// 📍 LOCATION
  Future<Map<String, String>> getCurrentLocation() async {
    LocationPermission permission = await Geolocator.requestPermission();

    Position position = await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high,
    );

    List<Placemark> placemarks = await placemarkFromCoordinates(
      position.latitude,
      position.longitude,
    );

    Placemark place = placemarks[0];

    return {
      "lat": position.latitude.toString(),
      "lng": position.longitude.toString(),
      "address":
          "${place.street}, ${place.locality}, ${place.administrativeArea}",
    };
  }

  /// 🔥 CHECK IN
  void showCheckInSuccess(BuildContext context) async {
    final time = DateFormat('hh:mm a').format(DateTime.now());
    
    setState(() {
      checkInTime = time;
    });

    await saveMonthlyStatus("present");


    AttendancePopup.show(
    context,
    text: "You have Checked-In at $time",
    color: Colors.green,
    icon: Icons.check,
    location: null,
  );

    final location = await getCurrentLocation();

    Navigator.pop(context);

    AttendancePopup.show(
      context,
      text: "You have Checked-In at $time",
      color: Colors.green,
      icon: Icons.check,
      location: location,
    );
  }

  /// 🔥 CHECK OUT
  void showCheckOutSuccess(BuildContext context) async {
    final time = DateFormat('hh:mm a').format(DateTime.now());

    setState(() {
      checkOutTime = time;
    });

    AttendancePopup.show(
    context,
    text: "You have Checked-Out at $time",
    color: Colors.green,
    icon: Icons.check,
    location: null,
  );

  final location = await getCurrentLocation();

  Navigator.pop(context);

  AttendancePopup.show(
    context,
    text: "You have Checked-Out at $time",
    color: Colors.green,
    icon: Icons.check,
    location: location,
  );
  }

  /// 🔄 PINDAH BULAN
  void changeMonth(int value) {
    setState(() {
      selectedDate = DateTime(selectedDate.year, selectedDate.month + value);
    });
  }

  String getMonthYear() {
    return DateFormat('MMMM yyyy').format(selectedDate);
  }

  int getDaysInMonth() {
    final firstDay = DateTime(selectedDate.year, selectedDate.month, 1);
    final nextMonth = DateTime(selectedDate.year, selectedDate.month + 1, 1);
    return nextMonth.difference(firstDay).inDays;
  }

  int getStartDay() {
    final firstDay = DateTime(selectedDate.year, selectedDate.month, 1);
    return firstDay.weekday % 7;
  }

  /// 🔥 WARNA STATUS
  Color? getStatusColor(String date) {
    final status = monthlyData[date];

    if (status == "present") return Colors.green;
    if (status == "permit") return Colors.orange;
    if (status == "absent") return Colors.red;

    return null;
  }

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();

    checkAutoAbsent();

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FF),
      appBar: AppBar(
        title: const Text(
          "Monthly Absence",
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 20,
            color: Color(0xFF0E0561),
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: const Color(0xFF0E0561),
        centerTitle: false,
        leading: IconButton(
          icon: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFF0E0561).withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.arrow_back, size: 20),
          ),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: FadeTransition(
        opacity: _fadeAnimation,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              /// Header Stats Card
              Container(
                margin: const EdgeInsets.only(bottom: 20),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFF0E0561),
                      Color(0xFF1A0F7A),
                      Color(0xFF3225A2),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF0E0561).withOpacity(0.3),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _buildStatItem(
                      "Present",
                      monthlyData.values.where((v) => v == 'present').length.toString(),
                      Colors.green,
                    ),
                    Container(
                      width: 1,
                      height: 40,
                      color: Colors.white.withOpacity(0.2),
                    ),
                    _buildStatItem(
                      "Permit",
                      monthlyData.values.where((v) => v == 'permit').length.toString(),
                      Colors.orange,
                    ),
                    Container(
                      width: 1,
                      height: 40,
                      color: Colors.white.withOpacity(0.2),
                    ),
                    _buildStatItem(
                      "Absent",
                      monthlyData.values.where((v) => v == 'absent').length.toString(),
                      Colors.red,
                    ),
                  ],
                ),
              ),

              /// 📅 CALENDAR CARD
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.04),
                      blurRadius: 15,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    /// Calendar Header
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: const BoxDecoration(
                        color: Color(0xFFF8F9FF),
                        borderRadius: BorderRadius.only(
                          topLeft: Radius.circular(24),
                          topRight: Radius.circular(24),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _buildNavButton(
                            icon: Icons.chevron_left,
                            onTap: () => changeMonth(-1),
                          ),
                          Column(
                            children: [
                              const Icon(
                                Icons.calendar_month,
                                size: 24,
                                color: Color(0xFF0E0561),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                getMonthYear(),
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 18,
                                  color: Color(0xFF0E0561),
                                ),
                              ),
                            ],
                          ),
                          _buildNavButton(
                            icon: Icons.chevron_right,
                            onTap: () => changeMonth(1),
                          ),
                        ],
                      ),
                    ),

                    /// Day Headers
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: ['S', 'M', 'T', 'W', 'T', 'F', 'S']
                                .map((day) => Expanded(
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(vertical: 8),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF0E0561).withOpacity(0.05),
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: Text(
                                          day,
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            color: const Color(0xFF0E0561),
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ),
                                    ))
                                .toList(),
                          ),
                          
                          const SizedBox(height: 16),
                          
                          /// Calendar Grid
                          GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: getDaysInMonth() + getStartDay(),
                            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 7,
                              crossAxisSpacing: 8,
                              mainAxisSpacing: 8,
                              childAspectRatio: 1.1,
                            ),
                            itemBuilder: (context, index) {
                              if (index < getStartDay()) {
                                return Container();
                              }

                              final day = index - getStartDay() + 1;
                              final date = DateFormat('yyyy-MM-dd').format(
                                DateTime(selectedDate.year, selectedDate.month, day),
                              );
                              final statusColor = getStatusColor(date);
                              final isToday = day == today.day &&
                                  selectedDate.month == today.month &&
                                  selectedDate.year == today.year;

                              return AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                decoration: BoxDecoration(
                                  gradient: statusColor != null
                                      ? LinearGradient(
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                          colors: [
                                            statusColor.withOpacity(0.15),
                                            statusColor.withOpacity(0.05),
                                          ],
                                        )
                                      : null,
                                  color: isToday
                                      ? const Color(0xFF0E0561).withOpacity(0.1)
                                      : Colors.grey.shade50,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: isToday
                                        ? const Color(0xFF0E0561)
                                        : (statusColor ?? Colors.grey.shade200),
                                    width: isToday ? 2 : 1,
                                  ),
                                ),
                                child: Stack(
                                  children: [
                                    Center(
                                      child: Text(
                                        "$day",
                                        style: TextStyle(
                                          color: isToday
                                              ? const Color(0xFF0E0561)
                                              : (statusColor ?? Colors.grey.shade700),
                                          fontWeight: isToday || statusColor != null
                                              ? FontWeight.bold
                                              : FontWeight.normal,
                                          fontSize: 14,
                                        ),
                                      ),
                                    ),
                                    if (statusColor != null)
                                      Positioned(
                                        bottom: 6,
                                        left: 0,
                                        right: 0,
                                        child: Center(
                                          child: Container(
                                            width: 6,
                                            height: 6,
                                            decoration: BoxDecoration(
                                              color: statusColor,
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              );
                            },
                          ),
                          
                          const SizedBox(height: 16),
                          
                          /// Legend
                          Container(
                            padding: const EdgeInsets.all(15),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8F9FF),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                _buildLegendItem(Colors.green, "Present"),
                                _buildLegendItem(Colors.orange, "Permit"),
                                _buildLegendItem(Colors.red, "Absent"),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              /// Action Buttons
              Row(
                children: [
                  Expanded(
                    child: _buildActionButton(
                      icon: Icons.login_rounded,
                      label: "Check In",
                      color: Colors.blue,
                      gradientColors: [Colors.blue.shade400, Colors.blue.shade600],
                      onPressed: () => showCheckInSuccess(context),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _buildActionButton(
                      icon: Icons.logout_rounded,
                      label: "Check Out",
                      color: Colors.red,
                      gradientColors: [Colors.red.shade400, Colors.red.shade600],
                      onPressed: () => showCheckOutSuccess(context),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 12),

              Row(
                children: [
                  Expanded(
                    child: _buildActionButton(
                      icon: Icons.description_rounded,
                      label: "Permit",
                      color: Colors.orange,
                      gradientColors: [Colors.orange.shade400, Colors.orange.shade600],
                      onPressed: () async {
                        final result = await Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const PermitScreen()),
                        );
                        if (result == true) {
                          await saveMonthlyStatus("permit");
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _buildActionButton(
                      icon: Icons.picture_as_pdf_rounded,
                      label: "Export PDF",
                      color: const Color(0xFF0E0561),
                      gradientColors: [const Color(0xFF0E0561), const Color(0xFF3225A2)],
                      onPressed: () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text("Export PDF clicked"),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatItem(String label, String value, Color color) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 20,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                color: Colors.white.withOpacity(0.8),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildNavButton({
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFF0E0561).withOpacity(0.1),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: const Color(0xFF0E0561), size: 20),
      ),
    );
  }

  Widget _buildLegendItem(Color color, String label) {
    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: Colors.grey.shade600,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required Color color,
    required List<Color> gradientColors,
    required VoidCallback onPressed,
  }) {
    return GestureDetector(
      onTap: onPressed,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: gradientColors),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: color.withOpacity(0.3),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: Colors.white, size: 20),
            const SizedBox(width: 8),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }
}