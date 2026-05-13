import 'package:absensi_mobile/screens/main_screen.dart';
import 'package:absensi_mobile/config/app_config.dart';
import 'package:absensi_mobile/services/auth_service.dart';
import 'package:absensi_mobile/services/attendance_location_service.dart';
import 'package:absensi_mobile/services/dashboard_service.dart';
import 'package:absensi_mobile/widgets/profile_photo.dart';
import 'package:absensi_mobile/models/activity_model.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'permit_screen.dart';
import 'package:absensi_mobile/data/activity_data.dart';
import 'package:absensi_mobile/screens/attendance_popup.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  String? checkInTime;
  String? checkOutTime;
  String name = "";
  String major = "";
  String campus = "";
  String photoPath = "";
  late final AuthService _authService;
  late final DashboardService _dashboardService;

  int present = 0;
  int permit = 0;
  int absent = 0;
  int workdays = 30;
  bool canCheckIn = true;
  bool canCheckOut = false;
  bool isAttendanceLoading = false;
  List<Activity> recentActivities = [];

  late AnimationController _greetingController;
  late Animation<double> _fadeAnimation;

  Future<void> loadProfile() async {
    final prefs = await SharedPreferences.getInstance();
    final email = prefs.getString("email") ?? "";
    final apiBaseUrl = prefs.getString("api_base_url");
    final webPhoto = prefs.getString("photo_url_$email");

    if (!mounted) return;
    setState(() {
      name = prefs.getString("name") ?? "No Name";
      major = prefs.getString("major_$email") ?? "Complete Your Profile";
      campus = prefs.getString("campus_$email") ?? "-";
      photoPath = AppConfig.resolveImageUrl(webPhoto, apiBaseUrl: apiBaseUrl);
    });
  }

  Future<void> syncProfileFromWeb() async {
    try {
      await _authService.refreshSession();
    } catch (_) {
      return;
    }
    if (!mounted) return;
    await loadProfile();
  }

  Future<void> saveData() async {
    final prefs = await SharedPreferences.getInstance();

    if (checkInTime == null || checkInTime!.isEmpty) {
      await prefs.remove("checkInTime");
    } else {
      await prefs.setString("checkInTime", checkInTime!);
    }

    if (checkOutTime == null || checkOutTime!.isEmpty) {
      await prefs.remove("checkOutTime");
    } else {
      await prefs.setString("checkOutTime", checkOutTime!);
    }
    await prefs.setInt("present", present);
    await prefs.setInt("permit", permit);
    await prefs.setInt("absent", absent);
    await prefs.setInt("workdays", workdays);
    await prefs.setBool("canCheckIn", canCheckIn);
    await prefs.setBool("canCheckOut", canCheckOut);

    await prefs.setString(
      "date",
      DateFormat('yyyy-MM-dd').format(DateTime.now()),
    );
  }

  Future<void> saveAttendanceStatus(String status) async {
    final prefs = await SharedPreferences.getInstance();

    String today = DateFormat('yyyy-MM-dd').format(DateTime.now());

    await prefs.setString("attendance_$today", status);
  }

  Future<void> loadActivities() async {
    ActivityData.clear();
    await ActivityData.loadActivities();
    if (!mounted) return;
    setState(() {
      recentActivities = List<Activity>.from(ActivityData.activities);
    });
  }

  Future<void> loadData() async {
    final prefs = await SharedPreferences.getInstance();

    String today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    String savedDate = prefs.getString("date") ?? "";
    String? lastCheckIn = prefs.getString("checkInTime");

    //kalau beda hari → reset
    if (savedDate != today) {
      if (lastCheckIn == null || lastCheckIn.isEmpty) {
        await prefs.setString("attendance_$savedDate", "absent");
      }

      await prefs.remove("checkInTime");
      await prefs.remove("checkOutTime");
    }

    final savedCheckInTime = prefs.getString("checkInTime");
    final savedCheckOutTime = prefs.getString("checkOutTime");

    setState(() {
      checkInTime = savedCheckInTime == null || savedCheckInTime.isEmpty
          ? null
          : savedCheckInTime;
      checkOutTime = savedCheckOutTime == null || savedCheckOutTime.isEmpty
          ? null
          : savedCheckOutTime;
      present = 0;
      permit = 0;
      absent = 0;
      workdays = 30;
      canCheckIn = checkInTime == null;
      canCheckOut = checkInTime != null && checkOutTime == null;
    });
  }

  Future<void> syncDashboardFromWeb({bool showError = false}) async {
    try {
      final dashboard = await _dashboardService.fetchDashboard();
      if (!mounted) return;

      setState(() {
        checkInTime = dashboard.checkInTime;
        checkOutTime = dashboard.checkOutTime;
        present = dashboard.present;
        permit = dashboard.permit;
        absent = dashboard.absent;
        workdays = dashboard.workdays <= 0 ? 30 : dashboard.workdays;
        canCheckIn = dashboard.canCheckIn;
        canCheckOut = dashboard.canCheckOut;
        recentActivities = dashboard.recentActivities
            .map(
              (activity) => Activity(
                id: activity.id,
                title: activity.title,
                date: activity.date,
                startTime: activity.startTime,
                endTime: activity.endTime,
              ),
            )
            .toList();
      });

      if (recentActivities.isNotEmpty) {
        ActivityData.upsertActivities(recentActivities);
        await ActivityData.saveActivities();
      }

      await saveData();
    } on DashboardException catch (e) {
      if (!showError || !mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: Colors.red.shade400,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  void initState() {
    super.initState();
    _authService = AuthService(
      baseUrl: AppConfig.baseUrl,
      fallbackBaseUrls: AppConfig.fallbackBaseUrls,
    );
    _dashboardService = DashboardService(
      baseUrl: AppConfig.baseUrl,
      fallbackBaseUrls: AppConfig.fallbackBaseUrls,
    );

    loadData();
    loadProfile();
    syncProfileFromWeb();
    syncDashboardFromWeb();
    super.didChangeDependencies();
    loadData();
    loadProfile();
    loadActivities();

    _greetingController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    )..forward();
    _fadeAnimation = CurvedAnimation(
      parent: _greetingController,
      curve: Curves.easeOut,
    );
  }

  @override
  void dispose() {
    _greetingController.dispose();
    _authService.dispose();
    _dashboardService.dispose();
    super.dispose();
  }

  String getCurrentDate() {
    return DateFormat('EEEE, MMMM d, y').format(DateTime.now());
  }

  String getGreeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return "Good Morning";
    if (hour < 17) return "Good Afternoon";
    return "Good Evening";
  }

  int get statisticTotalDays => workdays <= 0 ? 30 : workdays;

  ///GET LOCATION
  Future<Map<String, String>> getCurrentLocation() async {
    return AttendanceLocationService.getCurrentLocation();
  }

  Future<Map<String, String>?> tryGetCurrentLocation() async {
    try {
      return await getCurrentLocation();
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, String>?> tryGetQuickLocation() async {
    return AttendanceLocationService.tryGetQuickLocation();
  }

  ///CHECK-IN
  void showCheckInSuccess(BuildContext context) async {
    if (!canCheckIn || isAttendanceLoading) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            "Check-in tidak tersedia. Hari ini sudah ada attendance atau permit.",
          ),
          backgroundColor: Colors.orange.shade400,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() {
      isAttendanceLoading = true;
    });

    final location = await tryGetQuickLocation();

    try {
      await _dashboardService.checkIn(
        latitude: double.tryParse(location?["lat"] ?? ""),
        longitude: double.tryParse(location?["lng"] ?? ""),
      );

      if (!mounted) return;
      final time = DateFormat('HH:mm').format(DateTime.now());
      setState(() {
        checkInTime = time;
        checkOutTime = null;
        canCheckIn = false;
        canCheckOut = true;
        isAttendanceLoading = false;
      });

      await saveAttendanceStatus("present");
      await saveData();

      if (!mounted || !context.mounted) return;
      AttendancePopup.show(
        context,
        text: "You have Checked-In at $time",
        color: Colors.green,
        icon: Icons.check,
        location: location,
      );

      await syncDashboardFromWeb();
    } on DashboardException catch (e) {
      if (!mounted || !context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: Colors.red.shade400,
          behavior: SnackBarBehavior.floating,
        ),
      );
      await syncDashboardFromWeb();
    } finally {
      if (mounted) {
        setState(() {
          isAttendanceLoading = false;
        });
      }
    }
  }

  ///CHECK-OUT
  void showCheckOutSuccess(BuildContext context) async {
    if (!canCheckOut || isAttendanceLoading) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text("Check-out bisa dilakukan setelah check-in."),
          backgroundColor: Colors.orange.shade400,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() {
      isAttendanceLoading = true;
    });

    final location = await tryGetQuickLocation();

    try {
      await _dashboardService.checkOut(
        latitude: double.tryParse(location?["lat"] ?? ""),
        longitude: double.tryParse(location?["lng"] ?? ""),
      );

      if (!mounted) return;
      final time = DateFormat('HH:mm').format(DateTime.now());
      setState(() {
        checkOutTime = time;
        canCheckIn = false;
        canCheckOut = false;
        isAttendanceLoading = false;
      });
      await saveData();

      if (!mounted || !context.mounted) return;
      AttendancePopup.show(
        context,
        text: "You have Checked-Out at $time",
        color: Colors.green,
        icon: Icons.check,
        location: location,
      );

      await syncDashboardFromWeb();
    } on DashboardException catch (e) {
      if (!mounted || !context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: Colors.red.shade400,
          behavior: SnackBarBehavior.floating,
        ),
      );
      await syncDashboardFromWeb();
    } finally {
      if (mounted) {
        setState(() {
          isAttendanceLoading = false;
        });
      }
    }
  }

  ///POPUP

  @override
  Widget build(BuildContext context) {
    final activities = recentActivities;

    return Scaffold(
      backgroundColor: const Color(0xFFF0F2F8),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              /// HEADER
              FadeTransition(
                opacity: _fadeAnimation,
                child: SlideTransition(
                  position:
                      Tween<Offset>(
                        begin: const Offset(0, -0.2),
                        end: Offset.zero,
                      ).animate(
                        CurvedAnimation(
                          parent: _greetingController,
                          curve: Curves.easeOut,
                        ),
                      ),
                  child: Row(
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: [
                              const Color(0xFF0E0561),
                              const Color(0xFF4A3BA6),
                            ],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF0E0561).withOpacity(0.2),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(2),
                          child: ProfilePhoto(
                            radius: 28,
                            photoPath: photoPath,
                            initial: name,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  "${getGreeting()} 👋",
                                  style: TextStyle(
                                    color: Colors.grey.shade600,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.green.withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 6,
                                        height: 6,
                                        decoration: const BoxDecoration(
                                          color: Colors.green,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        "Active",
                                        style: TextStyle(
                                          fontSize: 9,
                                          color: Colors.green.shade700,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              name,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 18,
                                color: Color(0xFF0E0561),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Row(
                              children: [
                                Icon(
                                  Icons.school,
                                  size: 12,
                                  color: Colors.grey.shade500,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  major,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: Colors.grey.shade600,
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              campus,
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.grey.shade500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 20),

              /// 📅 DATE CARD
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [Colors.white, const Color(0xFFF8F9FF)],
                  ),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.04),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0E0561).withOpacity(0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.calendar_today,
                        size: 14,
                        color: const Color(0xFF0E0561),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      getCurrentDate(),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: Colors.grey.shade700,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 24),

              /// 🟢 TODAY'S ATTENDANCE - DESIGN BERBEDA (TIMELINE STYLE)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.04),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0E0561).withOpacity(0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          "Today's Attendance",
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                            color: Color(0xFF0E0561),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        /// CHECK-IN
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: checkInTime != null
                                  ? Colors.green.withOpacity(0.1)
                                  : Colors.grey.withOpacity(0.05),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: checkInTime != null
                                    ? Colors.green.withOpacity(0.3)
                                    : Colors.grey.withOpacity(0.2),
                              ),
                            ),
                            child: Column(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: checkInTime != null
                                        ? Colors.green
                                        : Colors.grey,
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(
                                        color:
                                            (checkInTime != null
                                                    ? Colors.green
                                                    : Colors.grey)
                                                .withOpacity(0.3),
                                        blurRadius: 8,
                                      ),
                                    ],
                                  ),
                                  child: Icon(
                                    Icons.login,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  "CHECK-IN",
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    color: checkInTime != null
                                        ? Colors.green
                                        : Colors.grey.shade500,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                if (checkInTime != null)
                                  Text(
                                    checkInTime!,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.green.shade700,
                                    ),
                                  )
                                else
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.grey.shade200,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      "Not yet",
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: Colors.grey.shade600,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),

                        /// CHECK-OUT
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              gradient: checkOutTime != null
                                  ? LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [
                                        Colors.red.withOpacity(0.1),
                                        Colors.red.withOpacity(0.05),
                                      ],
                                    )
                                  : null,
                              color: checkOutTime == null
                                  ? Colors.grey.withOpacity(0.05)
                                  : null,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: checkOutTime != null
                                    ? Colors.red.withOpacity(0.3)
                                    : Colors.grey.withOpacity(0.2),
                              ),
                            ),
                            child: Column(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: checkOutTime != null
                                        ? Colors.red
                                        : Colors.grey,
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(
                                        color:
                                            (checkOutTime != null
                                                    ? Colors.red
                                                    : Colors.grey)
                                                .withOpacity(0.3),
                                        blurRadius: 8,
                                      ),
                                    ],
                                  ),
                                  child: Icon(
                                    Icons.logout,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  "CHECK-OUT",
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    color: checkOutTime != null
                                        ? Colors.red
                                        : Colors.grey.shade500,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                if (checkOutTime != null)
                                  Text(
                                    checkOutTime!,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.red.shade700,
                                    ),
                                  )
                                else
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.grey.shade200,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      "Not yet",
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: Colors.grey.shade600,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),

                    /// TIMELINE CONNECTOR
                    if (checkInTime != null && checkOutTime != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Container(
                          height: 4,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Colors.green, Colors.red],
                            ),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              /// 📊 MONTHLY STATISTICS - PROGRESS RING STYLE
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [const Color(0xFF0E0561), const Color(0xFF1A0F7A)],
                  ),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF0E0561).withOpacity(0.2),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.bar_chart,
                          size: 16,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          "Monthly Statistics",
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        /// PRESENT
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Column(
                              children: [
                                SizedBox(
                                  width: 50,
                                  height: 50,
                                  child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      CircularProgressIndicator(
                                        value: present > 0
                                            ? (present / statisticTotalDays)
                                                  .clamp(0.0, 1.0)
                                            : 0.0,
                                        backgroundColor: Colors.white
                                            .withOpacity(0.2),
                                        valueColor:
                                            const AlwaysStoppedAnimation<Color>(
                                              Colors.green,
                                            ),
                                        strokeWidth: 4,
                                      ),
                                      Text(
                                        present.toString(),
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 8),
                                const Text(
                                  "Present",
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),

                        /// PERMIT
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Column(
                              children: [
                                SizedBox(
                                  width: 50,
                                  height: 50,
                                  child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      CircularProgressIndicator(
                                        value: permit > 0
                                            ? (permit / statisticTotalDays)
                                                  .clamp(0.0, 1.0)
                                            : 0.0,
                                        backgroundColor: Colors.white
                                            .withOpacity(0.2),
                                        valueColor:
                                            const AlwaysStoppedAnimation<Color>(
                                              Colors.orange,
                                            ),
                                        strokeWidth: 4,
                                      ),
                                      Text(
                                        permit.toString(),
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 8),
                                const Text(
                                  "Permit",
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),

                        /// ABSENT
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Column(
                              children: [
                                SizedBox(
                                  width: 50,
                                  height: 50,
                                  child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      CircularProgressIndicator(
                                        value: absent > 0
                                            ? (absent / statisticTotalDays)
                                                  .clamp(0.0, 1.0)
                                            : 0.0,
                                        backgroundColor: Colors.white
                                            .withOpacity(0.2),
                                        valueColor:
                                            const AlwaysStoppedAnimation<Color>(
                                              Colors.red,
                                            ),
                                        strokeWidth: 4,
                                      ),
                                      Text(
                                        absent.toString(),
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 8),
                                const Text(
                                  "Absent",
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    /// LEGEND
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _buildLegend(Colors.green, "Present"),
                        const SizedBox(width: 12),
                        _buildLegend(Colors.orange, "Permit"),
                        const SizedBox(width: 12),
                        _buildLegend(Colors.red, "Absent"),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              ///QUICK ACTION - FLOATING BUTTON STYLE
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.04),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0E0561).withOpacity(0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.flash_on,
                            size: 16,
                            color: Color(0xFF0E0561),
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          "Quick Actions",
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                            color: Color(0xFF0E0561),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        /// CHECK-IN BUTTON (PILL STYLE)
                        Expanded(
                          child: GestureDetector(
                            onTap: () => showCheckInSuccess(context),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [
                                    Color(0xFF4FACFE),
                                    Color(0xFF00F2FE),
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(30),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(
                                      0xFF4FACFE,
                                    ).withOpacity(0.4),
                                    blurRadius: 8,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(
                                    Icons.login,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  const Text(
                                    "Check-In",
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),

                        /// CHECK-OUT BUTTON (PILL STYLE)
                        Expanded(
                          child: GestureDetector(
                            onTap: () => showCheckOutSuccess(context),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [
                                    Color(0xFFFF5F6D),
                                    Color(0xFFFFC371),
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(30),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(
                                      0xFFFF5F6D,
                                    ).withOpacity(0.4),
                                    blurRadius: 8,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(
                                    Icons.logout,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  const Text(
                                    "Check-Out",
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        /// PERMIT BUTTON (CARD STYLE)
                        Expanded(
                          child: GestureDetector(
                            onTap: () async {
                              final result = await Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const PermitScreen(),
                                ),
                              );
                              if (result == true) {
                                await saveAttendanceStatus("permit");
                                await syncDashboardFromWeb(showError: true);
                              }
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [
                                    Color(0xFFF7971E),
                                    Color(0xFFFFD200),
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(16),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(
                                      0xFFF7971E,
                                    ).withOpacity(0.4),
                                    blurRadius: 8,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(
                                    Icons.description,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  const Text(
                                    "Permit",
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),

                        /// ACTIVITY BUTTON (CARD STYLE)
                        Expanded(
                          child: GestureDetector(
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      const MainScreen(initialIndex: 2),
                                ),
                              ).then((_) async {
                                await loadActivities();
                                await syncDashboardFromWeb();
                                loadProfile();
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [
                                    Color(0xFF43E97B),
                                    Color(0xFF38F9D7),
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(16),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(
                                      0xFF43E97B,
                                    ).withOpacity(0.4),
                                    blurRadius: 8,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(
                                    Icons.add,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  const Text(
                                    "Activity",
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              /// 📝 RECENT ACTIVITIES
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.04),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0E0561).withOpacity(0.1),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.history,
                                size: 16,
                                color: Color(0xFF0E0561),
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Text(
                              "Recent Activities",
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                                color: Color(0xFF0E0561),
                              ),
                            ),
                          ],
                        ),
                        GestureDetector(
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    const MainScreen(initialIndex: 2),
                              ),
                            ).then((_) async {
                              await loadActivities(); // 🔥 INI PENTING
                            });
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0E0561).withOpacity(0.08),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                Text(
                                  "See All",
                                  style: TextStyle(
                                    color: const Color(0xFF0E0561),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(width: 2),
                                Icon(
                                  Icons.arrow_forward,
                                  size: 12,
                                  color: const Color(0xFF0E0561),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    activities.isEmpty
                        ? const Padding(
                            padding: EdgeInsets.symmetric(vertical: 30),
                            child: Center(
                              child: Column(
                                children: [
                                  Icon(
                                    Icons.inbox,
                                    size: 40,
                                    color: Colors.grey,
                                  ),
                                  SizedBox(height: 8),
                                  Text(
                                    "No activities yet",
                                    style: TextStyle(
                                      color: Colors.grey,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : Column(
                            children: activities.take(3).map((item) {
                              return _ActivityItem(
                                title: item.title,
                                date: item.date,
                              );
                            }).toList(),
                          ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLegend(Color color, String label) {
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(color: Colors.white.withOpacity(0.7), fontSize: 9),
        ),
      ],
    );
  }
}

/// 🔹 ACTIVITY ITEM
class _ActivityItem extends StatelessWidget {
  final String title;
  final String date;

  const _ActivityItem({required this.title, required this.date});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F9FF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE8ECF5)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF0E0561), Color(0xFF1A0F7A)],
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.description, color: Colors.white, size: 16),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    color: Color(0xFF1A1A2E),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(
                      Icons.access_time,
                      size: 10,
                      color: Colors.grey.shade500,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      date,
                      style: TextStyle(
                        fontSize: 10,
                        color: Colors.grey.shade500,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: const Color(0xFF0E0561).withOpacity(0.3),
              shape: BoxShape.circle,
            ),
          ),
        ],
      ),
    );
  }
}
