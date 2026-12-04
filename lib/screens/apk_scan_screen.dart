import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:open_filex/open_filex.dart';
import '../services/apk_analyzer_service.dart' show ApkScanException;
import '../services/scanner_service.dart';
import '../services/report_generator_service.dart';
import '../data/repositories/scan_repository.dart';
import '../data/models/scan_record.dart';
import '../theme.dart';
import '../widgets/ui_kit.dart';

class ApkScanScreen extends StatefulWidget {
  const ApkScanScreen({
    super.key,
    this.initialReport,
    this.initialFileName,
    this.pickOnOpen = false,
  });

  /// Opens the file picker as soon as the screen shows, for entry points
  /// whose button already said "choose an app file".
  final bool pickOnOpen;

  /// Opens the screen on a finished report. Tests use it to draw a real
  /// server report: a widget test's fake clock stalls the file upload.
  @visibleForTesting
  final Map<String, dynamic>? initialReport;
  @visibleForTesting
  final String? initialFileName;

  @override
  State<ApkScanScreen> createState() => _ApkScanScreenState();
}

class _ApkScanScreenState extends State<ApkScanScreen> {
  bool _techOpen = false;

  final ScannerService _scannerService = ScannerService();
  bool _isScanning = false;
  String? _fileName;
  Map<String, dynamic>? _report;
  String? _error;
  int _scanId = 0; // stale-result guard

  static const List<String> _scanStages = [
    'Reading the app file',
    'Checking what it can do and its code (Androguard, YARA)',
    'Looking it up against known malware',
  ];
  int _currentStageIndex = 0;

  @override
  void initState() {
    super.initState();
    _report = widget.initialReport;
    _fileName = widget.initialFileName;
    if (widget.pickOnOpen && _report == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _pickAndScanApk();
      });
    }
  }

  Future<void> _pickAndScanApk() async {
    try {
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.any,
      );

      if (result != null && result.files.single.path != null) {
        // Capture this scan's ID before going async — prevents stale overwrites
        final thisScanId = ++_scanId;

        setState(() {
          _fileName = result.files.single.name;
          _isScanning = true;
          _error = null;
          _report = null;
          _currentStageIndex = 0;
        });

        setState(() => _currentStageIndex = 1);
        final report = await _scannerService.scanApk(result.files.single);

        // Discard result if a newer scan was started while this one was in flight
        if (thisScanId != _scanId) return;

        // Save scan result to SQLite database to increment user stats
        try {
          final risk = report['risk'] ?? {};
          final riskScore = (risk['score'] as int?) ?? 0;
          // Derive classification from the same 'level' the report displays,
          // so the saved history record can never disagree with the on-screen verdict.
          final level = (risk['level'] as String?) ?? 'LOW';
          final classification = (level == 'CRITICAL' || level == 'HIGH')
              ? 'scam'
              : level == 'MEDIUM'
              ? 'suspicious'
              : 'safe';
          final summary =
              report['ai_explanation'] ?? 'APK static analysis completed.';

          await ScanRepository().saveScan(
            ScanRecord(
              inputText: 'APK: ${_fileName ?? "application.apk"}',
              classification: classification,
              riskScore: riskScore,
              summary: summary,
              timestamp: DateTime.now(),
              source: 'APK Scan',
            ),
          );
        } catch (_) {}

        if (mounted && thisScanId == _scanId) {
          setState(() {
            _currentStageIndex = 2;
            _report = report;
            _isScanning = false;
          });
        }
      }
    } catch (e) {
      debugPrint('APK scan failed: $e');
      if (mounted) {
        setState(() {
          _error = e is ApkScanException
              ? e.message
              : 'The scan could not finish. Check the file and try again.';
          _isScanning = false;
        });
      }
    }
  }

  // ── Progress Steps Widget ──────────────────────────────────────────────────
  Widget _buildProgressSteps() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: const [
              SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: AppColors.primary,
                ),
              ),
              SizedBox(width: 16),
              Text(
                'Checking the app',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 17,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          ...List.generate(_scanStages.length, (index) {
            final isCompleted = index < _currentStageIndex;
            final isCurrent = index == _currentStageIndex;

            Color iconColor = AppColors.textSecondary.withValues(alpha: 0.5);
            IconData icon = Icons.radio_button_unchecked;

            if (isCompleted) {
              iconColor = AppColors.success;
              icon = Icons.check_circle;
            } else if (isCurrent) {
              iconColor = AppColors.primary;
              icon = Icons.sync;
            }

            return AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isCurrent
                    ? AppColors.primary.withValues(alpha: 0.12)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isCurrent
                      ? AppColors.primary.withValues(alpha: 0.4)
                      : Colors.transparent,
                ),
              ),
              child: Row(
                children: [
                  Icon(icon, color: iconColor, size: 22),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      _scanStages[index],
                      style: TextStyle(
                        color: isCompleted
                            ? AppColors.textPrimary
                            : (isCurrent
                                  ? AppColors.primary
                                  : AppColors.textSecondary),
                        fontWeight: isCurrent || isCompleted
                            ? FontWeight.bold
                            : FontWeight.normal,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  // ── Build ──────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.android,
                color: AppColors.primary,
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            const Text(
              'Check an app',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
            ),
          ],
        ),
      ),
      body: Padding(padding: const EdgeInsets.all(16.0), child: _buildBody()),
    );
  }

  /// Chooses the layout based on state.
  ///
  /// Before/while scanning we show the large upload card. Once a report is
  /// available the large card is intentionally *removed* and replaced by a
  /// compact "scanned file" header that scrolls together with the report in a
  /// single [SingleChildScrollView]. Previously the upload card was a fixed
  /// sibling above a bounded scroll region, so it stayed pinned on screen and
  /// never disappeared when the results were scrolled.
  Widget _buildBody() {
    if (_report != null && !_isScanning) {
      return SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildScannedFileHeader(),
            const SizedBox(height: 16),
            _buildReportView(_report!),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildPickerCard(),
        const SizedBox(height: 20),
        if (_isScanning) Expanded(child: Center(child: _buildProgressSteps())),
        if (_error != null && !_isScanning)
          Expanded(
            child: Center(
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.danger.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.danger),
                ),
                child: Text(
                  _error!,
                  style: const TextStyle(
                    color: AppColors.danger,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// Large upload card shown before/while scanning.
  Widget _buildPickerCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppColors.surfaceLight.withValues(alpha: 0.6),
        ),
      ),
      child: Column(
        children: [
          const Icon(Icons.android_rounded, color: AppColors.primary, size: 44),
          const SizedBox(height: 12),
          const Text(
            'Check an app before you install it',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          const Text(
            'Pick the .apk file. ScamShield shows what it could do on your '
            'phone and whether it matches known malware.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: _isScanning ? null : _pickAndScanApk,
            icon: const Icon(
              Icons.file_open_outlined,
              color: AppColors.onPrimary,
            ),
            label: Text(
              _fileName != null ? 'Check another app' : 'Choose an app file',
              style: const TextStyle(
                color: AppColors.onPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
            ),
          ),
        ],
      ),
    );
  }

  /// Compact header shown above the report once a scan completes. Replaces the
  /// large upload card and keeps a "scan another" affordance without occupying
  /// the whole viewport.
  Widget _buildScannedFileHeader() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.surfaceLight.withValues(alpha: 0.6),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.insert_drive_file_outlined,
              color: AppColors.primary,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Scanned file',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textSecondary,
                    letterSpacing: 0,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _fileName ?? 'application.apk',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton.icon(
            onPressed: _isScanning ? null : _pickAndScanApk,
            icon: const Icon(Icons.refresh, size: 16, color: AppColors.primary),
            label: const Text(
              'New scan',
              style: TextStyle(
                color: AppColors.primary,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // REPORT VIEW
  //
  // Read top to bottom like an answer: the verdict, why, what the app could do
  // to you, which checks ran, then the technical record folded away for the
  // few people who want hashes and certificates.
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildReportView(Map<String, dynamic> report) {
    final risk = report['risk'] as Map<String, dynamic>? ?? {};
    final level = risk['level'] as String? ?? 'UNKNOWN';
    final score = (risk['score'] as num?)?.toInt() ?? 0;
    final allReasons =
        (risk['details'] as List<dynamic>?)?.map((e) => '$e').toList() ?? [];
    final breakdown =
        (risk['breakdown'] as List<dynamic>?)?.cast<Map<String, dynamic>>() ??
        [];

    final androguard = report['androguard'] as Map<String, dynamic>? ?? {};
    final permissions =
        (androguard['permissions'] as List<dynamic>?)
            ?.map((e) => '$e')
            .toList() ??
        [];
    final risky =
        (androguard['dangerous_permissions'] as List<dynamic>?)
            ?.map((e) => '$e')
            .toList() ??
        [];
    final certificates = (androguard['certificates'] as List<dynamic>?) ?? [];

    final secrets = report['secrets'] as Map<String, dynamic>? ?? {};
    final yara = report['yara'] as Map<String, dynamic>? ?? {};
    final yaraMatches =
        (yara['matches'] as List<dynamic>?)?.map((e) => '$e').toList() ?? [];
    final osint = report['osint'] as Map<String, dynamic>? ?? {};
    final vt = osint['virustotal'] as Map<String, dynamic>? ?? {};
    final sb = osint['safe_browsing'] as Map<String, dynamic>? ?? {};

    final tone = _toneFor(level);
    // Permission findings are spelled out, in plain words, under "What this
    // app could do", so they are not repeated here with their raw names.
    final reasons = [
      for (final r in allReasons)
        if (!risky.any(r.contains)) r,
    ];
    if (reasons.isEmpty && allReasons.isNotEmpty) {
      reasons.add(
        'It asks for powers that harmful apps misuse. They are listed below.',
      );
    }
    final unsigned = breakdown.any(
      (b) => '${b['factor']}'.toLowerCase().startsWith('not signed'),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildVerdictCard(score, level, report['scan_mode'] as String?, tone),
        const SizedBox(height: AppSpacing.xl),

        AppSection(
          label: 'Why we say this',
          child: _buildReasons(reasons, tone),
        ),
        const SizedBox(height: AppSpacing.xl),

        AppSection(
          label: 'What this app could do on your phone',
          child: _buildCapabilities(risky, permissions.length),
        ),
        const SizedBox(height: AppSpacing.xl),

        AppSection(
          label: 'Safety checks',
          child: _buildChecks(
            yaraMatches: yaraMatches,
            vt: vt,
            sb: sb,
            unsigned: unsigned,
            hasCertificate: certificates.isNotEmpty,
          ),
        ),
        const SizedBox(height: AppSpacing.xl),

        _buildTechnicalDetails(
          report: report,
          secrets: secrets,
          androguard: androguard,
          permissions: permissions,
          risky: risky.toSet(),
          certificates: certificates,
          breakdown: breakdown,
          score: score,
        ),
        const SizedBox(height: AppSpacing.lg),

        SizedBox(
          width: double.infinity,
          height: 48,
          child: OutlinedButton.icon(
            onPressed: () => _exportPdf(report),
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: const Text('Save report as PDF'),
          ),
        ),
        const SizedBox(height: AppSpacing.xxl),
      ],
    );
  }

  Future<void> _exportPdf(Map<String, dynamic> report) async {
    try {
      final pdfPath = await ReportGeneratorService.generatePdf(
        report,
        fileName: _fileName ?? 'scan.apk',
      );
      final opened = await OpenFilex.open(pdfPath);
      if (opened.type != ResultType.done && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'No app on this phone can open PDFs. The file was '
              'saved to $pdfPath',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not save the PDF: $e')));
      }
    }
  }

  Color _toneFor(String level) => level == 'CRITICAL' || level == 'HIGH'
      ? AppColors.danger
      : level == 'MEDIUM'
      ? AppColors.warning
      : AppColors.success;

  // ── Verdict ────────────────────────────────────────────────────────────────

  Widget _buildVerdictCard(
    int score,
    String level,
    String? scanMode,
    Color tone,
  ) {
    // The same verdict panel as a message check, so an app and a message
    // read the same way. The level's bands match how history saves the scan.
    final classification = level == 'CRITICAL' || level == 'HIGH'
        ? 'scam'
        : level == 'MEDIUM'
        ? 'suspicious'
        : 'safe';
    final (headline, advice) = switch (classification) {
      'scam' => (
        'Do not install this app',
        'It shows signs found in harmful apps. Delete the file, and do not '
            'install it even if someone tells you to.',
      ),
      'suspicious' => (
        'Be careful with this app',
        'Install it only if you trust where it came from. Apps from the '
            'Play Store are safer.',
      ),
      _ => (
        'No danger signs found',
        'Our checks found nothing harmful. Still, install apps only from '
            'sources you trust.',
      ),
    };
    final checkedBy = scanMode == 'server'
        ? "Checked by ScamShield's server"
        : 'Checked on this phone';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        VerdictPanel(classification, headline: headline, advice: advice),
        const SizedBox(height: AppSpacing.md),
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    '$score',
                    style: AppText.display.copyWith(color: tone, fontSize: 32),
                  ),
                  Text(' out of 100', style: AppText.secondary),
                  const Spacer(),
                  Text(
                    '${level[0]}${level.substring(1).toLowerCase()} risk',
                    style: AppText.subheading.copyWith(color: tone),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: (score / 100).clamp(0.0, 1.0),
                  minHeight: 10,
                  color: tone,
                  backgroundColor: tone.withValues(alpha: 0.15),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Low', style: AppText.caption),
                  Text('Medium', style: AppText.caption),
                  Text('High', style: AppText.caption),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(checkedBy, style: AppText.caption),
            ],
          ),
        ),
      ],
    );
  }

  // ── Why ────────────────────────────────────────────────────────────────────

  Widget _buildReasons(List<String> reasons, Color tone) {
    if (reasons.isEmpty) {
      return AppCard(
        child: Row(
          children: [
            const Icon(Icons.check_circle, color: AppColors.success),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(
                'Nothing worrying was found in this app.',
                style: AppText.body,
              ),
            ),
          ],
        ),
      );
    }
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < reasons.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpacing.md),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 7),
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: tone,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(child: Text(reasons[i], style: AppText.body)),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ── What it could do ───────────────────────────────────────────────────────

  static const _severe = {
    'READ_SMS',
    'RECEIVE_SMS',
    'SEND_SMS',
    'SYSTEM_ALERT_WINDOW',
    'BIND_ACCESSIBILITY_SERVICE',
    'INSTALL_PACKAGES',
    'BIND_DEVICE_ADMIN',
    'MANAGE_DEVICE_ADMINS',
  };

  static const _riskyPermissions = <String, (String, String)>{
    'READ_SMS': (
      'Read your text messages',
      'Including the one-time passwords your bank sends you.',
    ),
    'RECEIVE_SMS': (
      'Catch incoming texts',
      'It can grab one-time passwords the moment they arrive.',
    ),
    'SEND_SMS': (
      'Send texts from your number',
      'These can cost money or be used to scam your contacts.',
    ),
    'SYSTEM_ALERT_WINDOW': (
      'Draw over other apps',
      'It can put a fake screen on top of your banking app.',
    ),
    'BIND_ACCESSIBILITY_SERVICE': (
      'Watch and control your screen',
      'It can read what you see and tap for you, as banking trojans do.',
    ),
    'INSTALL_PACKAGES': (
      'Install other apps',
      'It can bring more apps onto your phone without asking.',
    ),
    'REQUEST_INSTALL_PACKAGES': (
      'Ask to install other apps',
      'It can bring apps in from outside the Play Store.',
    ),
    'READ_CONTACTS': ('Read your contacts', 'Who you know, and their numbers.'),
    'READ_CALL_LOG': (
      'Read your call history',
      'Who you called and who called you.',
    ),
    'ACCESS_FINE_LOCATION': ('Know where you are', 'Your exact location.'),
    'ACCESS_BACKGROUND_LOCATION': (
      'Track you in the background',
      'Your location, even when the app is closed.',
    ),
    'BIND_DEVICE_ADMIN': (
      'Make itself hard to remove',
      'As a device administrator, it can block you from uninstalling it.',
    ),
    'MANAGE_DEVICE_ADMINS': (
      'Manage device administrators',
      'It can make itself, or other apps, hard to remove.',
    ),
  };

  Widget _buildCapabilities(List<String> risky, int totalPermissions) {
    final names = <String>[];
    for (final p in risky) {
      final short = p.replaceAll('android.permission.', '');
      if (!names.contains(short)) names.add(short);
    }
    // The ones that can empty a bank account come first.
    names.sort(
      (a, b) =>
          (_severe.contains(b) ? 1 : 0).compareTo(_severe.contains(a) ? 1 : 0),
    );

    if (names.isEmpty) {
      return AppCard(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.check_circle, color: AppColors.success),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(
                totalPermissions == 0
                    ? 'It does not ask for any special access to your phone.'
                    : 'It asks for $totalPermissions permissions, none of them '
                          'the kind that banking trojans misuse.',
                style: AppText.body,
              ),
            ),
          ],
        ),
      );
    }

    return AppListGroup(
      children: [
        for (final n in names)
          _CapabilityRow(
            title: _riskyPermissions[n]?.$1 ?? n,
            detail: _riskyPermissions[n]?.$2 ?? 'A high-risk permission.',
            color: _severe.contains(n) ? AppColors.danger : AppColors.warning,
          ),
      ],
    );
  }

  // ── Safety checks ──────────────────────────────────────────────────────────

  Widget _buildChecks({
    required List<String> yaraMatches,
    required Map<String, dynamic> vt,
    required Map<String, dynamic> sb,
    required bool unsigned,
    required bool hasCertificate,
  }) {
    // Malware signatures
    final _Check signatures = yaraMatches.isEmpty
        ? const _Check(
            _CheckState.clear,
            'Known malware patterns',
            'None found in the app.',
          )
        : _Check(
            _CheckState.bad,
            'Known malware patterns',
            'Matched ${yaraMatches.length}: ${yaraMatches.join(', ')}.',
          );

    // VirusTotal
    final vtChecked = vt['checked'] as bool? ?? false;
    final vtBad = (vt['malicious'] as num?)?.toInt() ?? 0;
    final vtWarn = (vt['suspicious'] as num?)?.toInt() ?? 0;
    final _Check virusTotal = !vtChecked
        ? const _Check(
            _CheckState.skipped,
            'Antivirus engines (VirusTotal)',
            'Not checked this time. This needs ScamShield’s server.',
          )
        : vtBad > 0
        ? _Check(
            _CheckState.bad,
            'Antivirus engines (VirusTotal)',
            '$vtBad antivirus ${vtBad == 1 ? 'engine flags' : 'engines flag'} this app as malware.',
          )
        : vtWarn > 0
        ? _Check(
            _CheckState.warn,
            'Antivirus engines (VirusTotal)',
            '$vtWarn ${vtWarn == 1 ? 'engine finds' : 'engines find'} it suspicious.',
          )
        : const _Check(
            _CheckState.clear,
            'Antivirus engines (VirusTotal)',
            'No engine flagged it.',
          );

    // Safe Browsing
    final results =
        (sb['results'] as List<dynamic>?)?.cast<Map<String, dynamic>>() ?? [];
    final flagged = results.where((r) => r['malicious'] == true).toList();
    final _Check web = !(sb['checked'] as bool? ?? false)
        ? _Check(
            _CheckState.skipped,
            'Web addresses inside the app',
            (sb['note'] as String?) ??
                ((sb['urls_found'] as num? ?? results.length) == 0
                    ? 'The app contains no web addresses to check.'
                    : 'Not checked this time. This needs ScamShield’s server.'),
          )
        : flagged.isNotEmpty
        ? _Check(
            _CheckState.bad,
            'Web addresses inside the app',
            '${flagged.length} flagged by Google as dangerous.',
            extra: [for (final r in flagged.take(5)) '${r['url']}'],
          )
        : _Check(
            _CheckState.clear,
            'Web addresses inside the app',
            results.isEmpty
                ? 'The app contains no web addresses.'
                : 'Google flagged none of the ${results.length} it contains.',
          );

    // Signature
    final _Check signed = unsigned
        ? const _Check(
            _CheckState.warn,
            'Who made it',
            'The app is not signed by its maker, so you cannot tell who built it.',
          )
        : hasCertificate
        ? const _Check(
            _CheckState.clear,
            'Who made it',
            'The app carries its maker’s signature.',
          )
        : const _Check(
            _CheckState.skipped,
            'Who made it',
            'The signature could not be read.',
          );

    return AppListGroup(
      children: [
        _CheckRow(signatures),
        _CheckRow(virusTotal),
        _CheckRow(web),
        _CheckRow(signed),
      ],
    );
  }

  // ── Technical details (folded) ─────────────────────────────────────────────

  Widget _buildTechnicalDetails({
    required Map<String, dynamic> report,
    required Map<String, dynamic> secrets,
    required Map<String, dynamic> androguard,
    required List<String> permissions,
    required Set<String> risky,
    required List<dynamic> certificates,
    required List<Map<String, dynamic>> breakdown,
    required int score,
  }) {
    final fileInfo = report['file_info'] as Map<String, dynamic>? ?? {};
    final findings = secrets['findings'] as Map<String, dynamic>? ?? {};
    final urls =
        (secrets['urls'] as List<dynamic>?)?.map((e) => '$e').toList() ?? [];
    final suspicious =
        (secrets['suspicious_urls'] as List<dynamic>?)
            ?.map((e) => '$e')
            .toList() ??
        [];

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.surfaceLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            onTap: () => setState(() => _techOpen = !_techOpen),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Row(
                children: [
                  const Icon(
                    Icons.code_rounded,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Technical details', style: AppText.subheading),
                        Text(
                          'File fingerprints, permissions, score workings',
                          style: AppText.secondary,
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    _techOpen
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    color: AppColors.textSecondary,
                  ),
                ],
              ),
            ),
          ),
          if (_techOpen)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                0,
                AppSpacing.lg,
                AppSpacing.lg,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Divider(height: 1),
                  const SizedBox(height: AppSpacing.lg),
                  _buildInfoRow(
                    'Package',
                    androguard['package_name'] as String? ?? 'Unknown',
                  ),
                  _buildInfoRow(
                    'Size',
                    '${((fileInfo['size'] as num? ?? 0) / 1024 / 1024).toStringAsFixed(2)} MB',
                  ),
                  _buildHashRow('MD5', fileInfo['md5']?.toString() ?? 'N/A'),
                  _buildHashRow('SHA-1', fileInfo['sha1']?.toString() ?? 'N/A'),
                  _buildHashRow(
                    'SHA-256',
                    fileInfo['sha256']?.toString() ?? 'N/A',
                  ),
                  if (certificates.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.sm),
                    _subhead('Signing certificate'),
                    for (final cert in certificates.take(3))
                      _buildCertificate(cert as Map<String, dynamic>? ?? {}),
                  ],
                  if (findings.isNotEmpty || suspicious.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.sm),
                    _subhead('Secrets and suspicious strings'),
                    for (final e in findings.entries)
                      _buildInfoRow(e.key, '${e.value} found'),
                    for (final u in suspicious.take(5))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: SelectableText(
                          u,
                          style: AppText.caption.copyWith(
                            fontFamily: 'monospace',
                            color: AppColors.warning,
                          ),
                        ),
                      ),
                  ],
                  if (urls.isNotEmpty)
                    _buildInfoRow('Web links', '${urls.length} inside the app'),
                  if (permissions.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.sm),
                    _subhead('All ${permissions.length} permissions'),
                    _buildPermissionChips(permissions, risky),
                  ],
                  if (breakdown.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.lg),
                    _subhead('How the score adds up'),
                    _buildBreakdown(breakdown, score),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _subhead(String text) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: Text(text, style: AppText.label),
  );

  Widget _buildCertificate(Map<String, dynamic> c) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (c['subject'] != null)
            Text('Owner: ${c['subject']}', style: AppText.caption),
          if (c['issuer'] != null)
            Text('Issuer: ${c['issuer']}', style: AppText.caption),
          if (c['sha256'] != null)
            SelectableText(
              'SHA-256: ${c['sha256']}',
              style: AppText.caption.copyWith(fontFamily: 'monospace'),
            ),
        ],
      ),
    );
  }

  Widget _buildPermissionChips(List<String> permissions, Set<String> risky) {
    final shown = permissions.take(40).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final p in shown)
              Builder(
                builder: (_) {
                  final short = p
                      .replaceAll('android.permission.', '')
                      .replaceAll('android.', '');
                  final isRisky = risky.any((d) => p.toUpperCase().contains(d));
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: isRisky
                          ? AppColors.dangerWash
                          : AppColors.background,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      short,
                      style: AppText.caption.copyWith(
                        color: isRisky
                            ? AppColors.danger
                            : AppColors.textPrimary,
                        fontWeight: isRisky
                            ? FontWeight.w600
                            : FontWeight.normal,
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
        if (permissions.length > shown.length)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              '+${permissions.length - shown.length} more',
              style: AppText.caption,
            ),
          ),
      ],
    );
  }

  Widget _buildBreakdown(List<Map<String, dynamic>> breakdown, int total) {
    return Column(
      children: [
        for (final item in breakdown)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text('${item['factor']}', style: AppText.secondary),
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  (item['points'] as num? ?? 0) > 0
                      ? '+${item['points']}'
                      : '${item['points']}',
                  style: AppText.subheading,
                ),
              ],
            ),
          ),
        const Divider(height: AppSpacing.lg),
        Row(
          children: [
            Expanded(child: Text('Risk score', style: AppText.subheading)),
            Text('$total / 100', style: AppText.subheading),
          ],
        ),
      ],
    );
  }

  // ── Helper Widgets ─────────────────────────────────────────────────────────

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 84, child: Text(label, style: AppText.label)),
          Expanded(child: Text(value, style: AppText.secondary)),
        ],
      ),
    );
  }

  Widget _buildHashRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 84, child: Text(label, style: AppText.label)),
          Expanded(
            child: GestureDetector(
              onLongPress: () {
                Clipboard.setData(ClipboardData(text: value));
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('$label copied to clipboard')),
                  );
                }
              },
              child: SelectableText(
                value,
                style: AppText.caption.copyWith(
                  fontFamily: 'monospace',
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Small row widgets ────────────────────────────────────────────────────────

class _CapabilityRow extends StatelessWidget {
  final String title;
  final String detail;
  final Color color;
  const _CapabilityRow({
    required this.title,
    required this.detail,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: 14,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Icon(Icons.warning_amber_rounded, size: 22, color: color),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppText.subheading),
                const SizedBox(height: 2),
                Text(detail, style: AppText.secondary),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

enum _CheckState { clear, warn, bad, skipped }

class _Check {
  final _CheckState state;
  final String title;
  final String detail;
  final List<String> extra;
  const _Check(this.state, this.title, this.detail, {this.extra = const []});
}

class _CheckRow extends StatelessWidget {
  final _Check check;
  const _CheckRow(this.check);

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (check.state) {
      _CheckState.clear => (Icons.check_rounded, AppColors.success),
      _CheckState.warn => (Icons.priority_high_rounded, AppColors.warning),
      _CheckState.bad => (Icons.close_rounded, AppColors.danger),
      _CheckState.skipped => (Icons.remove_rounded, AppColors.textSecondary),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: 14,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 22, color: color),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(check.title, style: AppText.subheading),
                const SizedBox(height: 2),
                Text(check.detail, style: AppText.secondary),
                for (final e in check.extra)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: SelectableText(
                      e,
                      style: AppText.caption.copyWith(
                        fontFamily: 'monospace',
                        color: AppColors.danger,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
