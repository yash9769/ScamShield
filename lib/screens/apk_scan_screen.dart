import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import '../services/backend_config.dart';
import '../services/apk_analyzer_service.dart' show ApkScanException;
import '../services/apk_report_text.dart';
import '../services/scanner_service.dart';
import '../services/report_generator_service.dart';
import '../data/repositories/scan_repository.dart';
import '../data/models/scan_record.dart';
import '../theme.dart';
import '../widgets/ui_kit.dart';
import '../widgets/paid_check_card.dart';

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
    'Checking what the app can do',
    'Comparing it with known malware',
  ];
  int _currentStageIndex = 0;

  // The server answers in one go, so the stages are paced on a timer: each
  // lights up in turn, then the last one holds until the answer arrives. The
  // list used to jump to stage 2 and sit there, which looked frozen.
  Timer? _stageTimer;
  bool _slow = false;

  void _startStages() {
    _stageTimer?.cancel();
    _currentStageIndex = 0;
    _slow = false;
    var ticks = 0;
    _stageTimer = Timer.periodic(const Duration(milliseconds: 900), (t) {
      if (!mounted || !_isScanning) {
        t.cancel();
        return;
      }
      ticks++;
      setState(() {
        if (_currentStageIndex < _scanStages.length - 1) _currentStageIndex++;
        // About 8 s in with no answer: the free server is probably waking.
        if (ticks >= 9) _slow = true;
      });
    });
  }

  @override
  void dispose() {
    _stageTimer?.cancel();
    super.dispose();
  }

  /// Samples bundled with the app, so a demo can show a scam and a safe
  /// result in seconds without hunting for an .apk on the phone.
  Future<void> _scanSample(String asset, String name) async {
    if (_isScanning) return;
    final bytes = (await rootBundle.load(asset)).buffer.asUint8List();
    Directory dir;
    try {
      dir = await getTemporaryDirectory();
    } catch (_) {
      dir = Directory.systemTemp; // no platform plugin (tests, desktop shells)
    }
    final file = await File('${dir.path}/$name').writeAsBytes(bytes, flush: true);
    await _runScan(
      PlatformFile(name: name, size: bytes.length, path: file.path),
    );
  }

  @override
  void initState() {
    super.initState();
    _report = widget.initialReport;
    _fileName = widget.initialFileName;
    // Wake a sleeping server now, while the person chooses a file.
    BackendConfig.warmUp();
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
        await _runScan(result.files.single);
      }
    } catch (e) {
      debugPrint('APK pick failed: $e');
    }
  }

  Future<void> _runScan(PlatformFile picked) async {
    try {
      {
        // Capture this scan's ID before going async — prevents stale overwrites
        final thisScanId = ++_scanId;

        setState(() {
          _fileName = picked.name;
          _isScanning = true;
          _error = null;
          _report = null;
        });
        _startStages();

        final report = await _scannerService.scanApk(picked);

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
          _stageTimer?.cancel();
          setState(() {
            _currentStageIndex = _scanStages.length;
            _report = report;
            _isScanning = false;
          });
        }
      }
    } catch (e) {
      _stageTimer?.cancel();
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
          const SizedBox(height: 18),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: TweenAnimationBuilder<double>(
              tween: Tween(
                begin: 0,
                end: (_currentStageIndex + 1) / (_scanStages.length + 1),
              ),
              duration: const Duration(milliseconds: 700),
              curve: Curves.easeInOutCubic,
              builder: (_, v, _) => LinearProgressIndicator(
                value: v,
                minHeight: 6,
                backgroundColor: AppColors.surfaceLight,
                color: AppColors.primary,
              ),
            ),
          ),
          const SizedBox(height: 20),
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
          AnimatedSize(
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: _slow
                ? const Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: Text(
                      'Still working. The server may be waking up, which can '
                      'take up to a minute the first time.',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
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
        child: TweenAnimationBuilder<double>(
          key: ValueKey(_scanId),
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 550),
          curve: Curves.easeOutCubic,
          builder: (_, v, child) => Opacity(
            opacity: v,
            child: Transform.translate(offset: Offset(0, 24 * (1 - v)), child: child),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildScannedFileHeader(),
              const SizedBox(height: 16),
              _buildReportView(_report!),
            ],
          ),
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
          const SizedBox(height: 12),
          const Text(
            'No file handy? Try a sample',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _isScanning
                    ? null
                    : () => _scanSample(
                        'assets/samples/sample_scam_app.apk',
                        'sample_scam_app.apk',
                      ),
                icon: const Icon(Icons.warning_amber_rounded, size: 18),
                label: const Text('Sample scam app'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.danger,
                  side: const BorderSide(color: AppColors.danger),
                ),
              ),
              OutlinedButton.icon(
                onPressed: _isScanning
                    ? null
                    : () => _scanSample(
                        'assets/samples/sample_safe_app.apk',
                        'sample_safe_app.apk',
                      ),
                icon: const Icon(Icons.verified_outlined, size: 18),
                label: const Text('Sample safe app'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.success,
                  side: const BorderSide(color: AppColors.success),
                ),
              ),
            ],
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
    final breakdown =
        (risk['breakdown'] as List<dynamic>?)?.cast<Map<String, dynamic>>() ??
        [];
    final androguard = report['androguard'] as Map<String, dynamic>? ?? {};
    final permissions =
        (androguard['permissions'] as List<dynamic>?)
            ?.map((e) => '$e')
            .toList() ??
        [];
    final risky = ApkReportText.riskyPermissions(report);
    final certificates = (androguard['certificates'] as List<dynamic>?) ?? [];

    final secrets = report['secrets'] as Map<String, dynamic>? ?? {};
    final tone = _toneFor(level);
    final reasons = ApkReportText.reasons(report);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildVerdictCard(score, level, report['scan_mode'] as String?, tone),
        const SizedBox(height: AppSpacing.xl),
        if (level == 'CRITICAL' || level == 'HIGH') ...[
          const PaidCheckCard(
            question:
                'Did you already install it, pay anyone or share a code or OTP?',
          ),
          const SizedBox(height: AppSpacing.xl),
        ],

        AppSection(
          label: 'Why we say this',
          child: _buildReasons(reasons, tone),
        ),
        const SizedBox(height: AppSpacing.xl),

        AppSection(
          label: 'What this app could do on your phone',
          child: _buildCapabilities(report),
        ),
        const SizedBox(height: AppSpacing.xl),

        AppSection(
          label: 'Safety checks',
          child: AppListGroup(
            children: [
              for (final c in ApkReportText.checks(report)) _CheckRow(c),
            ],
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
    // read the same way.
    final text = ApkReportText.verdict(level);
    final (classification, headline, advice) = (
      text.classification,
      text.headline,
      text.advice,
    );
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

  Widget _buildCapabilities(Map<String, dynamic> report) {
    final caps = ApkReportText.capabilities(report);
    if (caps.isEmpty) {
      return AppCard(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.check_circle, color: AppColors.success),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(
                ApkReportText.noCapabilitiesLine(report),
                style: AppText.body,
              ),
            ),
          ],
        ),
      );
    }
    return AppListGroup(
      children: [
        for (final c in caps)
          _CapabilityRow(
            title: c.title,
            detail: c.detail,
            color: c.severe ? AppColors.danger : AppColors.warning,
          ),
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

class _CheckRow extends StatelessWidget {
  final ApkCheck check;
  const _CheckRow(this.check);

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (check.state) {
      CheckState.clear => (Icons.check_rounded, AppColors.success),
      CheckState.warn => (Icons.priority_high_rounded, AppColors.warning),
      CheckState.bad => (Icons.close_rounded, AppColors.danger),
      CheckState.skipped => (Icons.remove_rounded, AppColors.textSecondary),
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
