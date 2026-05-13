import 'package:absensi_mobile/config/app_config.dart';
import 'package:absensi_mobile/screens/attendance_popup.dart';
import 'package:absensi_mobile/services/attendance_location_service.dart';
import 'package:absensi_mobile/services/dashboard_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import 'permit_screen.dart';

class MonthlyAbsenceScreen extends StatefulWidget {
  const MonthlyAbsenceScreen({super.key});

  @override
  State<MonthlyAbsenceScreen> createState() => _MonthlyAbsenceScreenState();
}

class _MonthlyAbsenceScreenState extends State<MonthlyAbsenceScreen>
    with SingleTickerProviderStateMixin {
  DateTime selectedDate = DateTime.now();
  MonthlyAttendanceData? monthlyData;
  bool isLoading = true;
  bool isAttendanceLoading = false;
  bool isExporting = false;

  static const MethodChannel _downloadsChannel = MethodChannel(
    'absensi_mobile/downloads',
  );

  late final DashboardService _dashboardService;
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _dashboardService = DashboardService(
      baseUrl: AppConfig.baseUrl,
      fallbackBaseUrls: AppConfig.fallbackBaseUrls,
    );
    loadMonthlyData();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    )..forward();
    _fadeAnimation = CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeOut,
    );
  }

  @override
  void dispose() {
    _animationController.dispose();
    _dashboardService.dispose();
    super.dispose();
  }

  Future<void> loadMonthlyData({bool showError = false}) async {
    if (mounted) setState(() => isLoading = true);

    try {
      final data = await _dashboardService.fetchMonthlyAttendance(
        month: selectedDate.month,
        year: selectedDate.year,
      );

      if (!mounted) return;
      setState(() {
        monthlyData = data;
        isLoading = false;
      });
    } on DashboardException catch (e) {
      if (!mounted) return;
      setState(() => isLoading = false);
      if (showError) {
        _showError(e.message);
      }
    }
  }

  Future<void> changeMonth(int value) async {
    setState(() {
      selectedDate = DateTime(selectedDate.year, selectedDate.month + value);
    });
    await loadMonthlyData(showError: true);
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

  Map<int, MonthlyAttendanceDay> get calendarDaysByDay {
    return {
      for (final day in monthlyData?.days ?? <MonthlyAttendanceDay>[])
        day.day: day,
    };
  }

  Color? getStatusColor(String? status) {
    if (status == "present") return Colors.green;
    if (status == "permit") return Colors.orange;
    if (status == "absent") return Colors.red;

    return null;
  }

  Future<Map<String, String>> getCurrentLocation() async {
    return AttendanceLocationService.getCurrentLocation();
  }

  Future<Map<String, String>?> tryGetQuickLocation() async {
    return AttendanceLocationService.tryGetQuickLocation();
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red.shade400,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> showCheckInSuccess(BuildContext context) async {
    if (monthlyData?.canCheckIn != true || isAttendanceLoading) {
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

    setState(() => isAttendanceLoading = true);
    final location = await tryGetQuickLocation();

    try {
      await _dashboardService.checkIn(
        latitude: double.tryParse(location?["lat"] ?? ""),
        longitude: double.tryParse(location?["lng"] ?? ""),
      );

      if (!mounted || !context.mounted) return;
      final time = DateFormat('HH:mm').format(DateTime.now());
      setState(() => isAttendanceLoading = false);
      AttendancePopup.show(
        context,
        text: "You have Checked-In at $time",
        color: Colors.green,
        icon: Icons.check,
        location: location,
      );

      await loadMonthlyData();
    } on DashboardException catch (e) {
      _showError(e.message);
      await loadMonthlyData();
    } finally {
      if (mounted) setState(() => isAttendanceLoading = false);
    }
  }

  Future<void> showCheckOutSuccess(BuildContext context) async {
    if (monthlyData?.canCheckOut != true || isAttendanceLoading) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text("Check-out bisa dilakukan setelah check-in."),
          backgroundColor: Colors.orange.shade400,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => isAttendanceLoading = true);
    final location = await tryGetQuickLocation();

    try {
      await _dashboardService.checkOut(
        latitude: double.tryParse(location?["lat"] ?? ""),
        longitude: double.tryParse(location?["lng"] ?? ""),
      );

      if (!mounted || !context.mounted) return;
      final time = DateFormat('HH:mm').format(DateTime.now());
      setState(() => isAttendanceLoading = false);
      AttendancePopup.show(
        context,
        text: "You have Checked-Out at $time",
        color: Colors.green,
        icon: Icons.check,
        location: location,
      );

      await loadMonthlyData();
    } on DashboardException catch (e) {
      _showError(e.message);
      await loadMonthlyData();
    } finally {
      if (mounted) setState(() => isAttendanceLoading = false);
    }
  }

  Future<void> exportPdf() async {
    if (isExporting) return;

    setState(() => isExporting = true);
    try {
      final export = await _dashboardService.fetchMonthlyExport(
        month: selectedDate.month,
        year: selectedDate.year,
      );
      final savedPath = await _downloadsChannel.invokeMethod<String>(
        'saveAndOpenPdf',
        {'filename': export.filename, 'bytes': export.bytes},
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            savedPath == null || savedPath.isEmpty
                ? "PDF berhasil diunduh: ${export.filename}"
                : "PDF berhasil diunduh: $savedPath",
          ),
          backgroundColor: const Color(0xFF0E0561),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on DashboardException catch (e) {
      _showError(e.message);
    } on PlatformException catch (e) {
      _showError(e.message ?? "PDF gagal disimpan.");
    } catch (_) {
      _showError("PDF gagal disimpan.");
    } finally {
      if (mounted) setState(() => isExporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final daysByDay = calendarDaysByDay;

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
        child: RefreshIndicator(
          onRefresh: () => loadMonthlyData(showError: true),
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                /// Header Stats Card
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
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
                        (monthlyData?.present ?? 0).toString(),
                        Colors.green,
                      ),
                      Container(
                        width: 1,
                        height: 34,
                        color: Colors.white.withOpacity(0.2),
                      ),
                      _buildStatItem(
                        "Permit",
                        (monthlyData?.permit ?? 0).toString(),
                        Colors.orange,
                      ),
                      Container(
                        width: 1,
                        height: 34,
                        color: Colors.white.withOpacity(0.2),
                      ),
                      _buildStatItem(
                        "Absent",
                        (monthlyData?.absent ?? 0).toString(),
                        Colors.red,
                      ),
                    ],
                  ),
                ),

                ///CALENDAR CARD
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: const Color(0xFFE8ECF5)),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF0E0561).withOpacity(0.06),
                        blurRadius: 18,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      /// Calendar Header
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        decoration: const BoxDecoration(
                          color: Color(0xFFF8F9FF),
                          borderRadius: BorderRadius.only(
                            topLeft: Radius.circular(22),
                            topRight: Radius.circular(22),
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
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: const Color(
                                      0xFF0E0561,
                                    ).withOpacity(0.08),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Icon(
                                    Icons.calendar_month,
                                    size: 20,
                                    color: Color(0xFF0E0561),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  getMonthYear(),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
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
                        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceAround,
                              children: ['S', 'M', 'T', 'W', 'T', 'F', 'S']
                                  .map(
                                    (day) => Expanded(
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 6,
                                        ),
                                        margin: const EdgeInsets.symmetric(
                                          horizontal: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(
                                            0xFF0E0561,
                                          ).withOpacity(0.05),
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                        child: Text(
                                          day,
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                            color: Color(0xFF0E0561),
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),

                            const SizedBox(height: 10),

                            if (isLoading && monthlyData == null)
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 36),
                                child: CircularProgressIndicator(
                                  color: Color(0xFF0E0561),
                                ),
                              )
                            else
                              GridView.builder(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: getDaysInMonth() + getStartDay(),
                                gridDelegate:
                                    const SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: 7,
                                      crossAxisSpacing: 6,
                                      mainAxisSpacing: 7,
                                      childAspectRatio: 1.05,
                                    ),
                                itemBuilder: (context, index) {
                                  if (index < getStartDay()) {
                                    return const SizedBox.shrink();
                                  }

                                  final day = index - getStartDay() + 1;
                                  final calendarDay = daysByDay[day];
                                  final statusColor = getStatusColor(
                                    calendarDay?.permitMarker ??
                                        calendarDay?.status,
                                  );
                                  final isToday =
                                      calendarDay?.isToday ??
                                      (day == today.day &&
                                          selectedDate.month == today.month &&
                                          selectedDate.year == today.year);
                                  return AnimatedContainer(
                                    duration: const Duration(milliseconds: 200),
                                    decoration: BoxDecoration(
                                      color: isToday
                                          ? const Color(
                                              0xFF0E0561,
                                            ).withOpacity(0.1)
                                          : statusColor != null
                                          ? statusColor.withOpacity(0.06)
                                          : Colors.white,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: isToday
                                            ? const Color(0xFF0E0561)
                                            : statusColor != null
                                            ? statusColor.withOpacity(0.35)
                                            : Colors.grey.shade200,
                                        width: isToday ? 1.6 : 1,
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
                                                  : const Color(0xFF2F3443),
                                              fontWeight:
                                                  isToday || statusColor != null
                                                  ? FontWeight.bold
                                                  : FontWeight.normal,
                                              fontSize: 14,
                                            ),
                                          ),
                                        ),
                                        if (statusColor != null)
                                          Positioned(
                                            bottom: 4,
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

                            const SizedBox(height: 10),

                            /// Legend
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8F9FF),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceEvenly,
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

                const SizedBox(height: 12),

                Row(
                  children: [
                    Expanded(
                      child: _buildActionButton(
                        icon: Icons.login,
                        label: "Check-In",
                        color: const Color(0xFF4FACFE),
                        gradientColors: const [
                          Color(0xFF4FACFE),
                          Color(0xFF00F2FE),
                        ],
                        enabled: !isAttendanceLoading,
                        pill: true,
                        onPressed: () => showCheckInSuccess(context),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildActionButton(
                        icon: Icons.logout,
                        label: "Check-Out",
                        color: const Color(0xFFFF5F6D),
                        gradientColors: const [
                          Color(0xFFFF5F6D),
                          Color(0xFFFFC371),
                        ],
                        enabled: !isAttendanceLoading,
                        pill: true,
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
                        icon: Icons.description,
                        label: "Permit",
                        color: const Color(0xFFF7971E),
                        gradientColors: const [
                          Color(0xFFF7971E),
                          Color(0xFFFFD200),
                        ],
                        onPressed: () async {
                          final result = await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const PermitScreen(),
                            ),
                          );
                          if (result == true) {
                            await loadMonthlyData(showError: true);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildActionButton(
                        icon: Icons.picture_as_pdf_rounded,
                        label: isExporting ? "Exporting..." : "Export PDF",
                        color: const Color(0xFF0E0561),
                        gradientColors: const [
                          Color(0xFF0E0561),
                          Color(0xFF3225A2),
                        ],
                        enabled: !isExporting,
                        onPressed: exportPdf,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 20),
              ],
            ),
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
            fontSize: 19,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 3),
        Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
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
        padding: const EdgeInsets.all(8),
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
    bool enabled = true,
    bool pill = false,
  }) {
    return GestureDetector(
      onTap: enabled ? onPressed : null,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: gradientColors),
          borderRadius: BorderRadius.circular(pill ? 30 : 16),
          boxShadow: [
            BoxShadow(
              color: color.withOpacity(0.4),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: Colors.white, size: 18),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
