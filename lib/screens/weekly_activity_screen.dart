import 'package:absensi_mobile/config/app_config.dart';
import 'package:absensi_mobile/data/activity_data.dart';
import 'package:absensi_mobile/services/auth_service.dart';
import 'package:absensi_mobile/services/mobile_sync_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'add_activity_screen.dart';
import 'package:absensi_mobile/models/activity_model.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:shared_preferences/shared_preferences.dart';

class WeeklyActivityPage extends StatefulWidget {
  const WeeklyActivityPage({super.key});

  @override
  State<WeeklyActivityPage> createState() => _WeeklyActivityPageState();
}

class _WeeklyActivityPageState extends State<WeeklyActivityPage>
    with SingleTickerProviderStateMixin {
  DateTime currentDate = DateTime.now();
  late final MobileSyncService _syncService;
  late final AuthService _authService;
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  bool isExporting = false;

  static const MethodChannel _downloadsChannel = MethodChannel(
    'absensi_mobile/downloads',
  );

  pw.Widget tableCell(
    dynamic text, {
    bool isHeader = false,
    pw.Alignment alignment = pw.Alignment.centerLeft,
    pw.EdgeInsets padding = const pw.EdgeInsets.all(5),
  }) {
    return pw.Container(
      alignment: alignment,
      padding: padding,
      child: pw.Text(
        text?.toString() ?? '',
        textAlign: alignment == pw.Alignment.center
            ? pw.TextAlign.center
            : pw.TextAlign.left,
        style: pw.TextStyle(
          fontSize: 8.5,
          fontWeight: isHeader ? pw.FontWeight.bold : pw.FontWeight.normal,
          lineSpacing: 1.5,
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _syncService = MobileSyncService(
      baseUrl: AppConfig.baseUrl,
      fallbackBaseUrls: AppConfig.fallbackBaseUrls,
    );
    _authService = AuthService(
      baseUrl: AppConfig.baseUrl,
      fallbackBaseUrls: AppConfig.fallbackBaseUrls,
    );
    loadData(allowAutoSelectLatestWeek: true);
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
    _syncService.dispose();
    _authService.dispose();
    super.dispose();
  }

  Future<void> exportToPdf() async {
    if (isExporting) return;

    setState(() => isExporting = true);
    try {
      try {
        await _authService.refreshSession();
      } catch (_) {
        // Export tetap memakai payload endpoint weekly jika refresh profil gagal.
      }

      final prefs = await SharedPreferences.getInstance();
      try {
        final syncedActivities = await _syncService.fetchActivities();
        _upsertSyncedActivities(syncedActivities);
        await ActivityData.saveActivities();
      } catch (_) {
        // Data export mingguan tetap cukup walau sinkronisasi daftar penuh gagal.
      }

      final exportData = await _syncService.fetchWeeklyExport(currentDate);
      final profile = _buildWeeklyExportProfile(exportData, prefs);
      final period = _firstMapFromMaps(exportData, const ['period', 'periode']);
      final periodStart =
          _firstDateFromMaps(
            [period, exportData],
            const [
              'start_date',
              'start',
              'from',
              'period_start',
              'tanggal_mulai',
            ],
          ) ??
          _startOfWorkWeek(currentDate);
      final periodEnd =
          _firstDateFromMaps(
            [period, exportData],
            const ['end_date', 'end', 'to', 'period_end', 'tanggal_selesai'],
          ) ??
          periodStart.add(const Duration(days: 4));
      final weekNumber =
          _firstIntFromMaps(
            [period, exportData],
            const [
              'week',
              'week_number',
              'week_no',
              'minggu',
              'minggu_ke',
              'number',
            ],
          ) ??
          _calculateInternshipWeek(profile.internshipStart, periodStart);
      final weekNumberLabel = weekNumber.toString().padLeft(2, '0');
      final reportRows = _buildWeeklyReportRows(exportData);

      final pdf = pw.Document();

      pdf.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.fromLTRB(52, 58, 52, 44),
          build: (context) => [
            pw.Center(
              child: pw.Column(
                children: [
                  pw.Text(
                    "POLITEKNIK NEGERI INDRAMAYU",
                    style: pw.TextStyle(
                      fontSize: 10.5,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.Text(
                    "LAPORAN KEGIATAN - PROGRAM MAGANG INDUSTRI",
                    style: pw.TextStyle(
                      fontSize: 9.5,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.Text(
                    "TAHUN AKADEMIK 2025/2026",
                    style: pw.TextStyle(
                      fontSize: 9.5,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 18),
            _infoRow("NIM / Nama", "${profile.nim} / ${profile.name}"),
            _infoRow(
              "Jurusan / Program Studi",
              "${profile.department} / ${profile.studyProgram}",
            ),
            _infoRow("Industri", profile.industryName),
            _infoRow(
              "Minggu ke",
              "$weekNumberLabel, tanggal ${_formatIndonesianDateRange(periodStart, periodEnd)}",
            ),
            pw.SizedBox(height: 14),
            _weeklyReportTable(reportRows),
            pw.SizedBox(height: 10),
            pw.Text(
              "Keterangan :",
              style: pw.TextStyle(
                fontSize: 8.5,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.SizedBox(height: 4),
            _noteRow("Laporan diketik dan bisa lebih dari satu halaman"),
            _noteRow(
              "Laporan kegiatan selama satu bulan dikirim kepada dosen pembimbing (via email, wa, atau drive) pada minggu terakhir di setiap bulannya (bersamaan dengan salinan form daftar hadir mahasiswa)",
            ),
            pw.SizedBox(height: 20),
            pw.Align(
              alignment: pw.Alignment.centerRight,
              child: pw.Container(
                width: 190,
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      "Indramayu, ${_formatIndonesianDate(periodEnd)}",
                      style: const pw.TextStyle(fontSize: 8.5),
                    ),
                    pw.Text(
                      "Pembimbing Industri,",
                      style: const pw.TextStyle(fontSize: 8.5),
                    ),
                    pw.SizedBox(height: 58),
                    pw.Text(
                      profile.mentorName,
                      textAlign: pw.TextAlign.left,
                      style: pw.TextStyle(
                        fontSize: 8.5,
                        fontWeight: pw.FontWeight.bold,
                        decoration: profile.mentorName == '-'
                            ? null
                            : pw.TextDecoration.underline,
                      ),
                    ),
                    pw.Text(
                      profile.mentorPosition,
                      textAlign: pw.TextAlign.left,
                      style: const pw.TextStyle(fontSize: 8.5),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );

      final filename =
          _firstStringFromMaps([exportData], const ['filename', 'file_name']) ??
          'laporan-kegiatan-minggu-$weekNumberLabel.pdf';
      final safeFilename = _ensurePdfFilename(filename);
      final savedPath = await _downloadsChannel.invokeMethod<String>(
        'saveAndOpenPdf',
        {'filename': safeFilename, 'bytes': await pdf.save()},
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            savedPath == null || savedPath.isEmpty
                ? "PDF berhasil diunduh: $safeFilename"
                : "PDF berhasil diunduh: $savedPath",
          ),
        ),
      );
    } on PlatformException catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message ?? "PDF gagal disimpan.")),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("Gagal export PDF: $e")));
    } finally {
      if (mounted) setState(() => isExporting = false);
    }
  }

  _WeeklyExportProfile _buildWeeklyExportProfile(
    Map<String, dynamic> exportData,
    SharedPreferences prefs,
  ) {
    final email = _cleanText(prefs.getString('email'));
    final student = _firstMapFromMaps(exportData, const [
      'student',
      'mahasiswa',
      'intern',
      'peserta',
    ]);
    final user = _firstMapFromMaps(exportData, const ['user', 'account']);
    final rootProfile = _firstMapFromMaps(exportData, const [
      'profile',
      'student_profile',
      'intern_profile',
      'internship_profile',
    ]);
    final studentProfile = _firstMapFromMaps(
      [student, user],
      const [
        'profile',
        'student_profile',
        'intern_profile',
        'internship_profile',
      ],
    );
    final industry = _firstMapFromMaps(
      [exportData, studentProfile, rootProfile],
      const [
        'industry',
        'industri',
        'company',
        'partner',
        'institution',
        'industry_partner',
        'internship_industry',
      ],
    );
    final mentor = _firstMapFromMaps(
      [exportData, industry, studentProfile, rootProfile],
      const [
        'mentor',
        'supervisor',
        'industry_supervisor',
        'pembimbing',
        'pembimbing_industri',
        'advisor',
      ],
    );

    final profileMaps = [
      studentProfile,
      rootProfile,
      student,
      user,
      exportData,
    ];
    final industryMaps = [industry, studentProfile, rootProfile, exportData];
    final mentorMaps = [
      mentor,
      industry,
      studentProfile,
      rootProfile,
      exportData,
    ];

    String? profilePref(String key) => _profilePref(prefs, email, key);

    return _WeeklyExportProfile(
      nim:
          _firstStringFromMaps(profileMaps, const [
            'nim',
            'student_id',
            'student_number',
            'identity_number',
            'nomor_induk',
          ]) ??
          profilePref('nim') ??
          '-',
      name:
          _firstStringFromMaps(profileMaps, const [
            'name',
            'nama',
            'student_name',
            'full_name',
            'nama_mahasiswa',
          ]) ??
          _cleanText(prefs.getString('name')) ??
          '-',
      department:
          _firstStringFromMaps(profileMaps, const [
            'department',
            'department_name',
            'jurusan',
            'major',
            'major_name',
          ]) ??
          profilePref('major') ??
          '-',
      studyProgram:
          _firstStringFromMaps(profileMaps, const [
            'study_program',
            'study_program_name',
            'program_studi',
            'prodi',
            'program',
          ]) ??
          profilePref('prodi') ??
          '-',
      industryName:
          _firstStringFromMaps(industryMaps, const [
            'name',
            'nama',
            'industry_name',
            'nama_industri',
            'company_name',
            'industry',
            'industri',
            'company',
            'institution_name',
            'tempat_magang',
          ]) ??
          profilePref('industry') ??
          profilePref('company') ??
          profilePref('campus') ??
          '-',
      mentorName:
          _firstStringFromMaps(mentorMaps, const [
            'name',
            'nama',
            'mentor_name',
            'supervisor_name',
            'industry_supervisor_name',
            'nama_pembimbing',
            'pembimbing_industri',
          ]) ??
          profilePref('supervisor_name') ??
          '-',
      mentorPosition:
          _firstStringFromMaps(mentorMaps, const [
            'position',
            'position_name',
            'jabatan',
            'job_title',
            'mentor_position',
            'supervisor_position',
            'industry_supervisor_position',
          ]) ??
          profilePref('supervisor_position') ??
          profilePref('mentor_position') ??
          '-',
      internshipStart:
          _firstStringFromMaps(
            [studentProfile, rootProfile, exportData],
            const [
              'internship_start',
              'internship_start_date',
              'magang_mulai',
              'start_internship',
            ],
          ) ??
          profilePref('internship_start'),
    );
  }

  pw.Widget _infoRow(String label, String value) {
    final style = pw.TextStyle(fontSize: 8.8, fontWeight: pw.FontWeight.bold);

    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 3),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(width: 118, child: pw.Text(label, style: style)),
          pw.Text(": ", style: style),
          pw.Expanded(child: pw.Text(value, style: style)),
        ],
      ),
    );
  }

  pw.Widget _weeklyReportTable(List<_WeeklyReportRow> rows) {
    return pw.Table(
      border: pw.TableBorder.all(width: 0.6),
      defaultVerticalAlignment: pw.TableCellVerticalAlignment.full,
      columnWidths: const {
        0: pw.FixedColumnWidth(56),
        1: pw.FlexColumnWidth(),
        2: pw.FixedColumnWidth(112),
      },
      children: [
        pw.TableRow(
          children: [
            _tableHeaderCell("Hari"),
            _tableHeaderCell("Kegiatan / Pekerjaan"),
            _timeHeaderCell(),
          ],
        ),
        ...rows.map(
          (row) => pw.TableRow(
            verticalAlignment: pw.TableCellVerticalAlignment.full,
            children: [
              _tableBodyCell(
                row.dayName,
                alignment: pw.Alignment.center,
                isBold: true,
                minHeight: 52,
              ),
              _tableBodyCell(row.activity, minHeight: 52),
              _timeBodyCell(row.startTime, row.endTime, minHeight: 52),
            ],
          ),
        ),
      ],
    );
  }

  pw.Widget _tableHeaderCell(String text) {
    return tableCell(
      text,
      isHeader: true,
      alignment: pw.Alignment.center,
      padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 7),
    );
  }

  pw.Widget _tableBodyCell(
    String text, {
    pw.Alignment alignment = pw.Alignment.centerLeft,
    bool isBold = false,
    double minHeight = 0,
  }) {
    return pw.Container(
      constraints: pw.BoxConstraints(minHeight: minHeight),
      alignment: alignment,
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      child: pw.Text(
        text,
        textAlign: alignment == pw.Alignment.center
            ? pw.TextAlign.center
            : pw.TextAlign.left,
        style: pw.TextStyle(
          fontSize: 8.2,
          fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
          lineSpacing: 1.5,
        ),
      ),
    );
  }

  pw.Widget _timeHeaderCell() {
    final headerStyle = pw.TextStyle(
      fontSize: 8.2,
      fontWeight: pw.FontWeight.bold,
    );

    return pw.Column(
      mainAxisSize: pw.MainAxisSize.min,
      children: [
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 2),
          child: pw.Text("Waktu", style: headerStyle),
        ),
        pw.Container(height: 0.6, color: PdfColors.black),
        pw.Row(
          children: [
            pw.Expanded(
              child: pw.Container(
                alignment: pw.Alignment.center,
                padding: const pw.EdgeInsets.symmetric(vertical: 3),
                decoration: const pw.BoxDecoration(
                  border: pw.Border(right: pw.BorderSide(width: 0.6)),
                ),
                child: pw.Text("Mulai", style: headerStyle),
              ),
            ),
            pw.Expanded(
              child: pw.Container(
                alignment: pw.Alignment.center,
                padding: const pw.EdgeInsets.symmetric(vertical: 3),
                child: pw.Text("Selesai", style: headerStyle),
              ),
            ),
          ],
        ),
      ],
    );
  }

  pw.Widget _timeBodyCell(
    String startTime,
    String endTime, {
    double minHeight = 0,
  }) {
    final textStyle = const pw.TextStyle(fontSize: 8.2);

    return pw.Container(
      constraints: pw.BoxConstraints(minHeight: minHeight),
      child: pw.Row(
        children: [
          pw.Expanded(
            child: pw.Container(
              alignment: pw.Alignment.topCenter,
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 4,
                vertical: 6,
              ),
              decoration: const pw.BoxDecoration(
                border: pw.Border(right: pw.BorderSide(width: 0.6)),
              ),
              child: pw.Text(
                startTime,
                textAlign: pw.TextAlign.center,
                style: textStyle,
              ),
            ),
          ),
          pw.Expanded(
            child: pw.Container(
              alignment: pw.Alignment.topCenter,
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 4,
                vertical: 6,
              ),
              child: pw.Text(
                endTime,
                textAlign: pw.TextAlign.center,
                style: textStyle,
              ),
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _noteRow(String text) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(left: 12, bottom: 3),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text("- ", style: const pw.TextStyle(fontSize: 7.8)),
          pw.Expanded(
            child: pw.Text(text, style: const pw.TextStyle(fontSize: 7.8)),
          ),
        ],
      ),
    );
  }

  List<_WeeklyReportRow> _buildWeeklyReportRows(
    Map<String, dynamic> exportData,
  ) {
    final exportItems = _readExportItems(exportData);
    final sourceItems = exportItems.isNotEmpty
        ? exportItems
        : activities
              .map(
                (activity) => {
                  'title': activity.title,
                  'activity_date': activity.date,
                  'start_time': activity.startTime,
                  'end_time': activity.endTime,
                },
              )
              .toList();
    final groupedItems = <int, List<Map<String, dynamic>>>{};

    for (final item in sourceItems) {
      final weekday = _weekdayFromItem(item);
      if (weekday == null) continue;

      groupedItems.putIfAbsent(weekday, () => []).add(item);
    }

    final weekdayOrder = <int>[1, 2, 3, 4, 5];
    final extraWeekdays =
        groupedItems.keys.where((day) => !weekdayOrder.contains(day)).toList()
          ..sort();

    return [...weekdayOrder, ...extraWeekdays].map((weekday) {
      final items = groupedItems[weekday] ?? const <Map<String, dynamic>>[];
      final activities = items
          .map(
            (item) => _firstStringFromMaps(
              [item],
              const [
                'title',
                'activity',
                'activity_title',
                'description',
                'kegiatan',
                'pekerjaan',
              ],
            ),
          )
          .whereType<String>()
          .map((text) => "- $text")
          .toList();
      final startTimes = _uniqueTexts(
        items
            .map(
              (item) => _formatReportTime(
                _firstStringFromMaps(
                  [item],
                  const ['start_time', 'started_at', 'mulai'],
                ),
              ),
            )
            .whereType<String>()
            .toList(),
      );
      final endTimes = _uniqueTexts(
        items
            .map(
              (item) => _formatReportTime(
                _firstStringFromMaps(
                  [item],
                  const ['end_time', 'finished_at', 'selesai'],
                ),
              ),
            )
            .whereType<String>()
            .toList(),
      );

      return _WeeklyReportRow(
        weekday: weekday,
        activity: activities.join('\n'),
        startTime: startTimes.join('\n'),
        endTime: endTimes.join('\n'),
      );
    }).toList();
  }

  List<Map<String, dynamic>> _readExportItems(Map<String, dynamic> exportData) {
    final rawItems = _valueForKey(exportData, const [
      'items',
      'activities',
      'data',
      'details',
      'rows',
    ]);

    if (rawItems is! List) return [];

    return rawItems
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  int? _weekdayFromItem(Map<String, dynamic> item) {
    final activityDate = _firstDateFromMaps(
      [item],
      const ['activity_date', 'date', 'tanggal'],
    );
    if (activityDate != null) return activityDate.weekday;

    final dayName = _firstStringFromMaps(
      [item],
      const ['activity_day', 'day', 'weekday', 'hari'],
    );

    if (dayName == null) return null;
    return _weekdayNumber(dayName);
  }

  List<String> _uniqueTexts(List<String> values) {
    final uniqueValues = <String>[];

    for (final value in values) {
      if (!uniqueValues.contains(value)) {
        uniqueValues.add(value);
      }
    }

    return uniqueValues;
  }

  DateTime? _firstDateFromMaps(dynamic maps, List<String> keys) {
    final value = _firstStringFromMaps(_asMapList(maps), keys);
    return _parseReportDate(value);
  }

  int? _firstIntFromMaps(dynamic maps, List<String> keys) {
    for (final map in _asMapList(maps)) {
      final value = _valueForKey(map, keys);
      if (value is int) return value > 0 ? value : null;
      if (value is num) return value > 0 ? value.toInt() : null;

      final parsed = int.tryParse(value?.toString() ?? '');
      if (parsed != null && parsed > 0) return parsed;
    }

    return null;
  }

  Map<String, dynamic>? _firstMapFromMaps(dynamic maps, List<String> keys) {
    for (final map in _asMapList(maps)) {
      final value = _valueForKey(map, keys);
      if (value is Map) return Map<String, dynamic>.from(value);
    }

    return null;
  }

  String? _firstStringFromMaps(dynamic maps, List<String> keys) {
    for (final map in _asMapList(maps)) {
      final value = _valueForKey(map, keys);
      final text = _cleanText(value);
      if (text != null) return text;
    }

    return null;
  }

  List<Map<String, dynamic>> _asMapList(dynamic maps) {
    if (maps == null) return [];

    if (maps is Map) {
      return [Map<String, dynamic>.from(maps)];
    }

    if (maps is Iterable) {
      return maps
          .whereType<Map>()
          .map((map) => Map<String, dynamic>.from(map))
          .toList();
    }

    return [];
  }

  dynamic _valueForKey(Map<String, dynamic> map, List<String> keys) {
    for (final key in keys) {
      if (map.containsKey(key)) return map[key];

      final lowerKey = key.toLowerCase();
      for (final entry in map.entries) {
        if (entry.key.toString().toLowerCase() == lowerKey) {
          return entry.value;
        }
      }
    }

    return null;
  }

  String? _cleanText(dynamic value) {
    if (value is Map || value is Iterable) return null;

    final text = value?.toString().trim();
    if (text == null || text.isEmpty || text == '-') return null;

    return text;
  }

  String? _profilePref(SharedPreferences prefs, String? email, String key) {
    if (email == null || email.isEmpty) return null;
    return _cleanText(prefs.getString('${key}_$email'));
  }

  DateTime? _parseReportDate(dynamic value) {
    final text = _cleanText(value);
    if (text == null) return null;

    final isoDate = RegExp(r'^\d{4}-\d{1,2}-\d{1,2}').firstMatch(text);
    if (isoDate != null) {
      return DateTime.tryParse(isoDate.group(0)!);
    }

    final ymdSlash = RegExp(r'^(\d{4})/(\d{1,2})/(\d{1,2})').firstMatch(text);
    if (ymdSlash != null) {
      return DateTime(
        int.parse(ymdSlash.group(1)!),
        int.parse(ymdSlash.group(2)!),
        int.parse(ymdSlash.group(3)!),
      );
    }

    final dmy = RegExp(r'^(\d{1,2})[-/](\d{1,2})[-/](\d{4})').firstMatch(text);
    if (dmy != null) {
      return DateTime(
        int.parse(dmy.group(3)!),
        int.parse(dmy.group(2)!),
        int.parse(dmy.group(1)!),
      );
    }

    return DateTime.tryParse(text);
  }

  int _calculateInternshipWeek(String? internshipStart, DateTime periodStart) {
    final startDate =
        _parseReportDate(internshipStart) ?? _earliestActivityDate();
    if (startDate == null) return 1;

    final firstWeekStart = _startOfWorkWeek(startDate);
    final reportWeekStart = _startOfWorkWeek(periodStart);
    if (reportWeekStart.isBefore(firstWeekStart)) return 1;

    return (reportWeekStart.difference(firstWeekStart).inDays ~/ 7) + 1;
  }

  DateTime? _earliestActivityDate() {
    DateTime? earliestDate;

    for (final activity in ActivityData.activities) {
      final activityDate = ActivityData.parseActivityDate(activity.date);
      if (activityDate == null) continue;

      if (earliestDate == null || activityDate.isBefore(earliestDate)) {
        earliestDate = activityDate;
      }
    }

    return earliestDate;
  }

  String? _formatReportTime(String? value) {
    final text = _cleanText(value);
    if (text == null) return null;

    final match = RegExp(r'^(\d{1,2})[:.](\d{2})').firstMatch(text);
    if (match == null) return text;

    return '${match.group(1)!.padLeft(2, '0')}.${match.group(2)!}';
  }

  String _formatIndonesianDate(DateTime date) {
    return '${date.day} ${_indonesianMonthName(date.month)} ${date.year}';
  }

  String _formatIndonesianDateRange(DateTime startDate, DateTime endDate) {
    if (startDate.year == endDate.year && startDate.month == endDate.month) {
      return '${startDate.day} s/d ${endDate.day} '
          '${_indonesianMonthName(endDate.month)} ${endDate.year}';
    }

    if (startDate.year == endDate.year) {
      return '${startDate.day} ${_indonesianMonthName(startDate.month)} '
          's/d ${endDate.day} ${_indonesianMonthName(endDate.month)} '
          '${endDate.year}';
    }

    return '${_formatIndonesianDate(startDate)} s/d '
        '${_formatIndonesianDate(endDate)}';
  }

  String _indonesianMonthName(int month) {
    const months = [
      'Januari',
      'Februari',
      'Maret',
      'April',
      'Mei',
      'Juni',
      'Juli',
      'Agustus',
      'September',
      'Oktober',
      'November',
      'Desember',
    ];

    return months[month - 1];
  }

  String _ensurePdfFilename(String filename) {
    final cleanFilename = filename.trim().replaceAll(
      RegExp(r'[\\/:*?"<>|]'),
      '-',
    );
    if (cleanFilename.toLowerCase().endsWith('.pdf')) {
      return cleanFilename;
    }

    return '$cleanFilename.pdf';
  }

  Future<bool> loadData({bool allowAutoSelectLatestWeek = false}) async {
    var synced = false;

    await ActivityData.loadActivities();
    final changedToLatestCachedWeek =
        allowAutoSelectLatestWeek && _selectLatestWeekIfCurrentWeekEmpty();

    if (mounted) {
      setState(() {});
    }

    try {
      if (allowAutoSelectLatestWeek) {
        final syncedRecentActivities = await _syncService.fetchActivities();
        _upsertSyncedActivities(syncedRecentActivities);
        await ActivityData.saveActivities();

        if (!changedToLatestCachedWeek &&
            _selectLatestWeekIfCurrentWeekEmpty() &&
            mounted) {
          setState(() {});
        } else if (mounted) {
          setState(() {});
        }
      }

      final syncedActivities = await _syncService.fetchWeeklyActivities(
        currentDate,
      );
      _upsertSyncedActivities(syncedActivities);
      await ActivityData.saveActivities();
      synced = true;
    } on MobileSyncException {
      // Data lokal tetap dipakai saat server kosong/tidak bisa dijangkau.
    }

    if (allowAutoSelectLatestWeek && activities.isEmpty) {
      final latestActivityDate = _latestActivityDate();
      if (latestActivityDate != null &&
          !_isSameWorkWeek(latestActivityDate, currentDate)) {
        currentDate = latestActivityDate;
        if (mounted) {
          setState(() {});
        }

        try {
          final syncedActivities = await _syncService.fetchWeeklyActivities(
            currentDate,
          );
          _upsertSyncedActivities(syncedActivities);
          await ActivityData.saveActivities();
          synced = true;
        } on MobileSyncException {
          // Data lokal dari dashboard tetap cukup untuk membuka minggu terbaru.
        }
      }
    }

    if (mounted) {
      setState(() {});
    }

    return synced;
  }

  List<Activity> get activities => ActivityData.activitiesForWeek(currentDate);

  bool _selectLatestWeekIfCurrentWeekEmpty() {
    if (activities.isNotEmpty) return false;

    final latestActivityDate = _latestActivityDate();
    if (latestActivityDate == null ||
        _isSameWorkWeek(latestActivityDate, currentDate)) {
      return false;
    }

    currentDate = latestActivityDate;
    return true;
  }

  void _upsertSyncedActivities(List<SyncedActivity> syncedActivities) {
    ActivityData.upsertActivities(
      syncedActivities
          .map(
            (activity) => Activity(
              id: activity.id,
              title: activity.title,
              date: _normalizedActivityDate(activity.date),
              startTime: activity.startTime,
              endTime: activity.endTime,
            ),
          )
          .toList(),
    );
  }

  String _normalizedActivityDate(String value) {
    final parsedDate = ActivityData.parseActivityDate(value);
    if (parsedDate != null) {
      return ActivityData.formatStorageDate(parsedDate);
    }

    final weekday = _weekdayNumber(value);
    if (weekday == null) return value;

    final startOfWeek = currentDate.subtract(
      Duration(days: currentDate.weekday - 1),
    );
    return ActivityData.formatStorageDate(
      startOfWeek.add(Duration(days: weekday - 1)),
    );
  }

  DateTime? _latestActivityDate() {
    DateTime? latestDate;

    for (final activity in ActivityData.activities) {
      final activityDate = ActivityData.parseActivityDate(activity.date);
      if (activityDate == null) continue;

      if (latestDate == null || activityDate.isAfter(latestDate)) {
        latestDate = activityDate;
      }
    }

    return latestDate;
  }

  bool _isSameWorkWeek(DateTime first, DateTime second) {
    final firstWeekStart = _startOfWorkWeek(first);
    final secondWeekStart = _startOfWorkWeek(second);

    return firstWeekStart.year == secondWeekStart.year &&
        firstWeekStart.month == secondWeekStart.month &&
        firstWeekStart.day == secondWeekStart.day;
  }

  DateTime _startOfWorkWeek(DateTime date) {
    final normalizedDate = DateTime(date.year, date.month, date.day);
    return normalizedDate.subtract(Duration(days: normalizedDate.weekday - 1));
  }

  int? _weekdayNumber(String value) {
    const weekdays = {
      'monday': 1,
      'senin': 1,
      'tuesday': 2,
      'selasa': 2,
      'wednesday': 3,
      'rabu': 3,
      'thursday': 4,
      'kamis': 4,
      'friday': 5,
      'jumat': 5,
      'jum\'at': 5,
      'saturday': 6,
      'sabtu': 6,
      'sunday': 7,
      'minggu': 7,
    };

    return weekdays[value.trim().toLowerCase()];
  }

  ///DATE RANGE
  String getWeekRange() {
    DateTime startOfWeek = currentDate.subtract(
      Duration(days: currentDate.weekday - 1),
    );
    DateTime endOfWeek = startOfWeek.add(const Duration(days: 4));

    return "${_monthName(startOfWeek.month)} ${startOfWeek.day}, ${startOfWeek.year} - "
        "${_monthName(endOfWeek.month)} ${endOfWeek.day}, ${endOfWeek.year}";
  }

  String _monthName(int month) {
    const months = [
      "January",
      "February",
      "March",
      "April",
      "May",
      "June",
      "July",
      "August",
      "September",
      "October",
      "November",
      "December",
    ];
    return months[month - 1];
  }

  void nextWeek() {
    setState(() {
      currentDate = currentDate.add(const Duration(days: 7));
    });
    loadData();
  }

  void prevWeek() {
    setState(() {
      currentDate = currentDate.subtract(const Duration(days: 7));
    });
    loadData();
  }

  DateTime _defaultActivityDateForCurrentWeek() {
    final normalizedDate = DateTime(
      currentDate.year,
      currentDate.month,
      currentDate.day,
    );

    if (normalizedDate.weekday <= DateTime.friday) {
      return normalizedDate;
    }

    return _startOfWorkWeek(normalizedDate);
  }

  Future<void> _refreshAfterActivitySaved(dynamic result) async {
    if (result == null || result == false) return;

    final savedDate = result is String
        ? ActivityData.parseActivityDate(result)
        : null;
    if (savedDate != null && !_isSameWorkWeek(savedDate, currentDate)) {
      setState(() {
        currentDate = savedDate;
      });
    }

    await loadData();
  }

  ///ADD
  Future<void> goToAddScreen() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => AddActivityScreen(
          initialDate: ActivityData.formatStorageDate(
            _defaultActivityDateForCurrentWeek(),
          ),
        ),
      ),
    );

    await _refreshAfterActivitySaved(result);
  }

  ///DELETE
  Future<int?> _serverActivityIdAt(int index) async {
    final currentId = activities[index].id;
    if (currentId != null) return currentId;

    final synced = await loadData();
    if (!synced || index >= activities.length) return null;

    return activities[index].id;
  }

  void _showSyncError(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red.shade400,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  ///DELETE
  void deleteActivity(int index) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Container(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.warning_amber_rounded,
                  color: Colors.red,
                  size: 40,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                "Delete Activity",
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
              ),
              const SizedBox(height: 8),
              const Text(
                "Are you sure you want to delete this activity?",
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () => Navigator.pop(context),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text("Cancel"),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () async {
                        Navigator.pop(context);

                        try {
                          final activityId = await _serverActivityIdAt(index);
                          if (activityId == null) {
                            _showSyncError(
                              'Data activity belum sinkron. Tarik ulang data lalu coba hapus lagi.',
                            );
                            return;
                          }

                          await _syncService.deleteActivity(activityId);
                          ActivityData.removeActivityById(activityId);
                          await ActivityData.saveActivities();
                          await loadData();
                        } on MobileSyncException catch (e) {
                          _showSyncError(e.message);
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text("Delete"),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  ///EDIT
  Future<void> editActivity(int index) async {
    final activityId = await _serverActivityIdAt(index);
    if (activityId == null) {
      _showSyncError(
        'Data activity belum sinkron. Tarik ulang data lalu coba edit lagi.',
      );
      return;
    }

    if (!mounted || index >= activities.length) return;

    final activity = activities[index];
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => AddActivityScreen(
          activityId: activityId,
          initialTitle: activity.title,
          initialDate: activity.date,
          initialStartTime: activity.startTime,
          initialEndTime: activity.endTime,
          index: index,
        ),
      ),
    );

    await _refreshAfterActivitySaved(result);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF0F2F8),
      body: FadeTransition(
        opacity: _fadeAnimation,
        child: Column(
          children: [
            const SizedBox(height: 40),

            ///HEADER CARD
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFF0E0561),
                    Color(0xFF1A0F7A),
                    Color(0xFF261A8E),
                  ],
                ),
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF0E0561).withOpacity(0.2),
                    blurRadius: 15,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: Column(
                children: [
                  /// Icon Header
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.15),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.calendar_month,
                      color: Colors.white,
                      size: 28,
                    ),
                  ),
                  const SizedBox(height: 12),

                  /// Title
                  const Text(
                    "Weekly Activity",
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),

                  /// DATE RANGE
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.calendar_today,
                          size: 14,
                          color: Colors.white70,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          getWeekRange(),
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  /// Navigation Arrow
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _buildNavButton(
                        icon: Icons.chevron_left,
                        onTap: prevWeek,
                      ),
                      const SizedBox(width: 20),
                      _buildNavButton(
                        icon: Icons.chevron_right,
                        onTap: nextWeek,
                      ),
                    ],
                  ),

                  const SizedBox(height: 20),

                  /// ADD BUTTON
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton.icon(
                      onPressed: goToAddScreen,
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text(
                        "Add New Activity",
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: const Color(0xFF0E0561),
                        elevation: 2,
                        shadowColor: Colors.white.withOpacity(0.3),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  /// EXPORT PDF
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: OutlinedButton.icon(
                      onPressed: isExporting ? null : exportToPdf,
                      icon: const Icon(Icons.picture_as_pdf, size: 18),
                      label: Text(
                        isExporting ? "Downloading..." : "Export to PDF",
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        foregroundColor: Colors.white,
                        side: BorderSide(color: Colors.white.withOpacity(0.5)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            ///SECTION TITLE
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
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
                          Icons.list_alt,
                          size: 16,
                          color: Color(0xFF0E0561),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        "My Weekly Activities",
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: Color(0xFF0E0561),
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade200,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      "${activities.length} items",
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.grey.shade600,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            ///LIST ACTIVITIES
            Expanded(
              child: activities.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: Colors.grey.shade100,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.inbox,
                              size: 50,
                              color: Colors.grey.shade400,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            "No activities yet",
                            style: TextStyle(
                              fontSize: 16,
                              color: Colors.grey.shade500,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            "Tap the button above to add your first activity",
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade400,
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: activities.length,
                      itemBuilder: (context, index) {
                        final item = activities[index];
                        return _ActivityItem(
                          title: item.title,
                          date: item.date,
                          time: _formatActivityTime(item),
                          onEdit: () => editActivity(index),
                          onDelete: () => deleteActivity(index),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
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
          color: Colors.white.withOpacity(0.2),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: Colors.white, size: 20),
      ),
    );
  }

  String _formatActivityTime(Activity activity) {
    if ((activity.startTime ?? '').isNotEmpty &&
        (activity.endTime ?? '').isNotEmpty) {
      return '${activity.startTime} - ${activity.endTime}';
    }

    if ((activity.startTime ?? '').isNotEmpty) {
      return '${activity.startTime} - Pending';
    }

    return '-';
  }
}

class _WeeklyExportProfile {
  const _WeeklyExportProfile({
    required this.nim,
    required this.name,
    required this.department,
    required this.studyProgram,
    required this.industryName,
    required this.mentorName,
    required this.mentorPosition,
    this.internshipStart,
  });

  final String nim;
  final String name;
  final String department;
  final String studyProgram;
  final String industryName;
  final String mentorName;
  final String mentorPosition;
  final String? internshipStart;
}

class _WeeklyReportRow {
  const _WeeklyReportRow({
    required this.weekday,
    required this.activity,
    required this.startTime,
    required this.endTime,
  });

  final int weekday;
  final String activity;
  final String startTime;
  final String endTime;

  String get dayName {
    const days = [
      'SENIN',
      'SELASA',
      'RABU',
      'KAMIS',
      "JUM'AT",
      'SABTU',
      'MINGGU',
    ];

    return days[weekday - 1];
  }
}

///ACTIVITY ITEM (MODERN)
class _ActivityItem extends StatelessWidget {
  final String title;
  final String date;
  final String time;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _ActivityItem({
    required this.title,
    required this.date,
    required this.time,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onEdit,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                /// ICON dengan gradient
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF0E0561), Color(0xFF1A0F7A)],
                    ),
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF0E0561).withOpacity(0.2),
                        blurRadius: 6,
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.assignment,
                    color: Colors.white,
                    size: 20,
                  ),
                ),

                const SizedBox(width: 14),

                /// TEXT
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                          color: Color(0xFF1A1A2E),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(
                            Icons.calendar_today,
                            size: 10,
                            color: Colors.grey.shade500,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            date,
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.grey.shade500,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Icon(
                            Icons.access_time,
                            size: 10,
                            color: Colors.grey.shade500,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            time,
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.grey.shade500,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                /// ACTION BUTTONS
                Row(
                  children: [
                    // Edit Button
                    GestureDetector(
                      onTap: onEdit,
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.blue.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.edit_outlined,
                          color: Colors.blue,
                          size: 18,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Delete Button
                    GestureDetector(
                      onTap: onDelete,
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.red.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.delete_outline,
                          color: Colors.red,
                          size: 18,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
