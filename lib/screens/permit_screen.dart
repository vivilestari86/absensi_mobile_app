import 'package:absensi_mobile/config/app_config.dart';
import 'package:absensi_mobile/services/mobile_sync_service.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:file_picker/file_picker.dart';

class PermitScreen extends StatefulWidget {
  const PermitScreen({super.key});

  @override
  State<PermitScreen> createState() => _PermitScreenState();
}

class _PermitScreenState extends State<PermitScreen>
    with SingleTickerProviderStateMixin {
  DateTime? selectedSingleDate;
  DateTimeRange? selectedDateRange;
  String? selectedType;
  String? fileName;
  String? filePath;
  bool isSubmitting = false;

  late final TextEditingController reasonController;
  late final MobileSyncService _syncService;
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    reasonController = TextEditingController();
    _syncService = MobileSyncService(
      baseUrl: AppConfig.baseUrl,
      fallbackBaseUrls: AppConfig.fallbackBaseUrls,
    );
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 600),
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
    reasonController.dispose();
    _syncService.dispose();
    super.dispose();
  }

  // 🔹 PICK FILE
  Future<void> pickFile() async {
    FilePickerResult? result = await FilePicker.platform.pickFiles();

    if (result != null) {
      setState(() {
        fileName = result.files.single.name;
        filePath = result.files.single.path;
      });
    }
  }

  //FORMAT DATE
  String getDateText() {
    if (selectedSingleDate != null) {
      return DateFormat('MMMM d, y').format(selectedSingleDate!);
    } else if (selectedDateRange != null) {
      return "${DateFormat('MMMM d, y').format(selectedDateRange!.start)} - "
          "${DateFormat('MMMM d, y').format(selectedDateRange!.end)}";
    } else {
      return "Select permit date";
    }
  }

  //PICK DATE
  Future<void> pickDate() async {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) {
        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(25),
              topRight: Radius.circular(25),
            ),
          ),
          child: SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 12),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 20),
                _buildBottomSheetItem(
                  icon: Icons.calendar_today,
                  title: "Select Single Date",
                  color: const Color(0xFF0E0561),
                  onTap: () async {
                    Navigator.pop(context);
                    DateTime? picked = await showDatePicker(
                      context: context,
                      initialDate: DateTime.now(),
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2030),
                      builder: (context, child) {
                        return Theme(
                          data: Theme.of(context).copyWith(
                            colorScheme: const ColorScheme.light(
                              primary: Color(0xFF0E0561),
                            ),
                          ),
                          child: child!,
                        );
                      },
                    );
                    if (picked != null) {
                      setState(() {
                        selectedSingleDate = picked;
                        selectedDateRange = null;
                      });
                    }
                  },
                ),
                _buildBottomSheetItem(
                  icon: Icons.date_range,
                  title: "Select Date Range",
                  color: const Color(0xFF0E0561),
                  onTap: () async {
                    Navigator.pop(context);
                    DateTimeRange? picked = await showDateRangePicker(
                      context: context,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2030),
                      builder: (context, child) {
                        return Theme(
                          data: Theme.of(context).copyWith(
                            colorScheme: const ColorScheme.light(
                              primary: Color(0xFF0E0561),
                            ),
                          ),
                          child: child!,
                        );
                      },
                    );
                    if (picked != null) {
                      setState(() {
                        selectedDateRange = picked;
                        selectedSingleDate = null;
                      });
                    }
                  },
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildBottomSheetItem({
    required IconData icon,
    required String title,
    required Color color,
    required VoidCallback onTap,
  }) {
    return ListTile(
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: color),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w500)),
      trailing: Icon(Icons.chevron_right, color: Colors.grey.shade400),
      onTap: onTap,
    );
  }

  //SUBMIT VALIDATION
  Future<void> submitPermit() async {
    if (selectedSingleDate == null && selectedDateRange == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.red.shade400,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          content: const Text(
            "Please select permit date",
            style: TextStyle(color: Colors.white),
          ),
        ),
      );
      return;
    }

    if (selectedType == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.red.shade400,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          content: const Text(
            "Please select permit type",
            style: TextStyle(color: Colors.white),
          ),
        ),
      );
      return;
    }

    if (reasonController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.red.shade400,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          content: const Text(
            "Please fill in your reason",
            style: TextStyle(color: Colors.white),
          ),
        ),
      );
      return;
    }

    setState(() {
      isSubmitting = true;
    });

    try {
      for (final date in _selectedPermitDates()) {
        await _syncService.submitPermit(
          type: selectedType!,
          date: date,
          reason: reasonController.text.trim(),
          attachmentPath: filePath,
        );
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.green.shade400,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          content: const Row(
            children: [
              Icon(Icons.check_circle, color: Colors.white, size: 20),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  "Your request will be reviewed by Admin.",
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ],
          ),
          duration: Duration(seconds: 3),
        ),
      );

      Navigator.pop(context, true);
    } on MobileSyncException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: Colors.red.shade400,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          isSubmitting = false;
        });
      }
    }
  }

  List<DateTime> _selectedPermitDates() {
    if (selectedSingleDate != null) return [selectedSingleDate!];

    final range = selectedDateRange!;
    final dates = <DateTime>[];
    var cursor = DateTime(range.start.year, range.start.month, range.start.day);
    final end = DateTime(range.end.year, range.end.month, range.end.day);

    while (!cursor.isAfter(end)) {
      dates.add(cursor);
      cursor = cursor.add(const Duration(days: 1));
    }

    return dates;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FF),
      appBar: AppBar(
        title: const Text(
          "Permit Application",
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: Color(0xFF0E0561),
          ),
        ),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF0E0561),
        elevation: 0,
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
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              // Header ilustrasi
              Container(
                margin: const EdgeInsets.only(bottom: 20),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF0E0561), Color(0xFF1A0F7A)],
                        ),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF0E0561).withOpacity(0.2),
                            blurRadius: 10,
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.description_outlined,
                        color: Colors.white,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 15),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            "Permit Request",
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                              color: Color(0xFF0E0561),
                            ),
                          ),
                          Text(
                            "Fill in the form below to submit your permit",
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // 🔹 FORM CARD
              Container(
                padding: const EdgeInsets.all(20),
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
                    //DATE
                    _buildFormField(
                      label: "Permit Date",
                      icon: Icons.calendar_today,
                      required: true,
                      child: GestureDetector(
                        onTap: pickDate,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.centerLeft,
                              end: Alignment.centerRight,
                              colors: [
                                const Color(0xFF0E0561).withOpacity(0.05),
                                Colors.white,
                              ],
                            ),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color:
                                  (selectedSingleDate != null ||
                                      selectedDateRange != null)
                                  ? Colors.green.withOpacity(0.3)
                                  : Colors.grey.shade200,
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    Icons.calendar_today,
                                    size: 18,
                                    color:
                                        (selectedSingleDate != null ||
                                            selectedDateRange != null)
                                        ? Colors.green
                                        : Colors.grey.shade500,
                                  ),
                                  const SizedBox(width: 12),
                                  Text(
                                    getDateText(),
                                    style: TextStyle(
                                      color:
                                          (selectedSingleDate != null ||
                                              selectedDateRange != null)
                                          ? Colors.black87
                                          : Colors.grey.shade500,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                              if (selectedSingleDate != null ||
                                  selectedDateRange != null)
                                Container(
                                  padding: const EdgeInsets.all(4),
                                  decoration: BoxDecoration(
                                    color: Colors.green.withOpacity(0.1),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.check,
                                    size: 14,
                                    color: Colors.green,
                                  ),
                                )
                              else
                                Icon(
                                  Icons.arrow_forward_ios,
                                  size: 14,
                                  color: Colors.grey.shade400,
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 20),

                    //TYPE
                    _buildFormField(
                      label: "Permit Type",
                      icon: Icons.category,
                      required: true,
                      child: DropdownButtonFormField<String>(
                        value: selectedType,
                        hint: Text(
                          "Select permit type",
                          style: TextStyle(color: Colors.grey.shade500),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: "Sakit",
                            child: Row(
                              children: [
                                Icon(
                                  Icons.sick,
                                  size: 18,
                                  color: Colors.orange,
                                ),
                                SizedBox(width: 10),
                                Text("Sakit"),
                              ],
                            ),
                          ),
                          DropdownMenuItem(
                            value: "Izin",
                            child: Row(
                              children: [
                                Icon(
                                  Icons.family_restroom,
                                  size: 18,
                                  color: Colors.purple,
                                ),
                                SizedBox(width: 10),
                                Text("Izin"),
                              ],
                            ),
                          ),
                          DropdownMenuItem(
                            value: "Keperluan Kampus",
                            child: Row(
                              children: [
                                Icon(
                                  Icons.school,
                                  size: 18,
                                  color: Colors.green,
                                ),
                                SizedBox(width: 10),
                                Text("Keperluan Kampus"),
                              ],
                            ),
                          ),
                          DropdownMenuItem(
                            value: "Acara Keluarga",
                            child: Row(
                              children: [
                                Icon(
                                  Icons.groups,
                                  size: 18,
                                  color: Colors.pink,
                                ),
                                SizedBox(width: 10),
                                Text("Acara Keluarga"),
                              ],
                            ),
                          ),
                          DropdownMenuItem(
                            value: "Lainnya",
                            child: Row(
                              children: [
                                Icon(
                                  Icons.more_horiz,
                                  size: 18,
                                  color: Colors.blue,
                                ),
                                SizedBox(width: 10),
                                Text("Lainnya"),
                              ],
                            ),
                          ),
                        ],
                        onChanged: (value) {
                          setState(() {
                            selectedType = value;
                          });
                        },
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: const Color(0xFFF8F9FF),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none,
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(color: Colors.grey.shade200),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: const BorderSide(
                              color: Color(0xFF0E0561),
                            ),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                        ),
                        dropdownColor: Colors.white,
                        icon: Icon(
                          Icons.keyboard_arrow_down,
                          color: Colors.grey.shade600,
                        ),
                        style: const TextStyle(color: Colors.black87),
                      ),
                    ),

                    const SizedBox(height: 20),

                    //REASON
                    _buildFormField(
                      label: "Reason",
                      icon: Icons.edit_note,
                      required: true,
                      child: TextField(
                        controller: reasonController,
                        maxLines: 4,
                        decoration: InputDecoration(
                          hintText: "Please explain your reason for permit...",
                          hintStyle: TextStyle(color: Colors.grey.shade400),
                          filled: true,
                          fillColor: const Color(0xFFF8F9FF),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none,
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(color: Colors.grey.shade200),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: const BorderSide(
                              color: Color(0xFF0E0561),
                              width: 1.5,
                            ),
                          ),
                          contentPadding: const EdgeInsets.all(16),
                        ),
                      ),
                    ),

                    const SizedBox(height: 20),

                    //FILE
                    _buildFormField(
                      label: "Attachment",
                      icon: Icons.attach_file,
                      required: false,
                      child: GestureDetector(
                        onTap: pickFile,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8F9FF),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: fileName != null
                                  ? Colors.green.withOpacity(0.3)
                                  : Colors.grey.shade200,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.attach_file,
                                size: 18,
                                color: fileName != null
                                    ? Colors.green
                                    : Colors.grey.shade500,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  fileName ?? "Upload file (optional)",
                                  style: TextStyle(
                                    color: fileName != null
                                        ? Colors.black87
                                        : Colors.grey.shade500,
                                    fontWeight: fileName != null
                                        ? FontWeight.w500
                                        : FontWeight.normal,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (fileName != null)
                                Container(
                                  padding: const EdgeInsets.all(4),
                                  decoration: BoxDecoration(
                                    color: Colors.green.withOpacity(0.1),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.check,
                                    size: 14,
                                    color: Colors.green,
                                  ),
                                )
                              else
                                Icon(
                                  Icons.cloud_upload,
                                  size: 18,
                                  color: Colors.grey.shade500,
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 30),

              //SUBMIT BUTTON
              SizedBox(
                width: double.infinity,
                height: 55,
                child: ElevatedButton(
                  onPressed: isSubmitting ? null : submitPermit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0E0561),
                    foregroundColor: Colors.white,
                    elevation: 3,
                    shadowColor: const Color(0xFF0E0561).withOpacity(0.3),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      isSubmitting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2,
                              ),
                            )
                          : const Icon(Icons.send, size: 18),
                      const SizedBox(width: 10),
                      Text(
                        isSubmitting
                            ? "Submitting..."
                            : "Submit Permit Request",
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 20),

              //Info text
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.blue.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.info_outline,
                      size: 16,
                      color: Colors.blue.shade700,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        "Your permit request will be reviewed by admin within 1x24 hours",
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.blue.shade700,
                        ),
                      ),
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

  Widget _buildFormField({
    required String label,
    required IconData icon,
    required bool required,
    required Widget child,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: const Color(0xFF0E0561).withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 14, color: const Color(0xFF0E0561)),
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13,
                color: Color(0xFF0E0561),
              ),
            ),
            if (required)
              Container(
                margin: const EdgeInsets.only(left: 4),
                child: Text(
                  "*",
                  style: TextStyle(color: Colors.red.shade400, fontSize: 12),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        child,
      ],
    );
  }
}
