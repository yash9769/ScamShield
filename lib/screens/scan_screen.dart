import 'dart:async';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme.dart';
import '../widgets/motion.dart';
import '../widgets/ui_kit.dart';
import '../services/osint_service.dart';
import '../services/scam_detector.dart';
import '../services/api_service.dart';
import '../services/share_intent_service.dart';
import '../services/community_report_service.dart';
import '../services/cloud_account_service.dart';
import '../services/verdict_feedback_service.dart';
import '../widgets/result_actions.dart';
import '../services/backend_config.dart';
import '../widgets/report_wrong_answer_sheet.dart';
import '../services/localization_service.dart';
import '../data/models/scan_record.dart';
import '../services/upi_parser.dart';
import '../data/repositories/scan_repository.dart';
import 'qr_scan_screen.dart';
import 'qr_result_screen.dart';
import 'upi_verify_screen.dart';
import 'apk_scan_screen.dart';
import 'breach_screen.dart';
import 'cybercrime_screen.dart';
import 'sim_lock_screen.dart';
import 'how_we_check_screen.dart';
import '../data/scan_examples.dart';
import '../widgets/scan_now_bottom_sheet.dart';
import '../widgets/paid_check_card.dart';

class ScanScreen extends StatefulWidget {
  /// Which way of checking opens first: 0 message, 1 link, 2 voice, 3 image,
  /// 4 app. Simple Mode opens the screen on the kind of thing the person
  /// picked.
  final int initialTab;

  /// Opens the QR camera as soon as the screen shows.
  final bool scanQrOnOpen;

  const ScanScreen({super.key, this.initialTab = 0, this.scanQrOnOpen = false});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen>
    with SingleTickerProviderStateMixin {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();

  AnalysisResult? _result;
  bool _isAnalyzing = false;
  final ScanRepository _repo = ScanRepository();

  late int _activeTab = widget.initialTab.clamp(0, 4);

  // Community reporting — only meaningful for a URL, so this is populated
  // from the Link/URL tab and cleared whenever the input changes.
  String? _reportableUrl;
  ReputationResult? _reputation;
  bool _reportSubmitting = false;
  bool _reportSubmitted = false;

  // Verdict feedback — "was this right?". Held per result rather than
  // persisted: the point is to catch the user's reaction while the verdict is
  // still in front of them.
  String? _analyzedText;
  VerdictAgreement? _feedbackGiven;
  bool _feedbackSending = false;
  bool _resultIsExample = false;

  /// The phone's own quick verdict, shown while a sleeping server wakes up.
  AnalysisResult? _preview;

  @override
  void initState() {
    super.initState();
    // A free host sleeps when idle. Waking it now means it is usually ready
    // by the time someone has pasted a message.
    BackendConfig.warmUp();
    _controller.addListener(() => setState(() {}));
    ShareIntentService.pending.addListener(_onSharedContent);
    // Handle content shared before this screen instance existed (e.g. a
    // cold-start share landed while MainNavigation was still building).
    // Deferred to after the first frame so it's safe to call setState.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _onSharedContent();
      if (widget.scanQrOnOpen && mounted) _scanQrCode();
    });
  }

  @override
  void dispose() {
    ShareIntentService.pending.removeListener(_onSharedContent);
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onSharedContent() {
    final request = ShareIntentService.pending.value;
    if (request == null) return;
    ShareIntentService.consume();

    switch (request.kind) {
      case SharedScanKind.text:
        final isLink =
            request.value.startsWith('http://') ||
            request.value.startsWith('https://');
        setState(() {
          _activeTab = isLink ? 1 : 0;
          _controller.text = request.value;
          _controller.selection = TextSelection.fromPosition(
            TextPosition(offset: _controller.text.length),
          );
        });
        _analyze(source: 'Shared');
        break;
      case SharedScanKind.image:
        setState(() => _activeTab = 3);
        _analyzeSharedImage(request.value);
        break;
    }
  }

  Future<void> _analyzeSharedImage(String path) =>
      _analyzeAttachment(File(path), isVoice: false, source: 'Shared Image');

  /// Audio files the server's Whisper step accepts, and the limits it enforces
  /// (MAX_AUDIO_SIZE_MB / MAX_IMAGE_SIZE_MB). Checked here so a too-large file
  /// is refused instantly instead of after a long upload.
  static const int _maxAudioBytes = 25 * 1024 * 1024;
  static const int _maxImageBytes = 10 * 1024 * 1024;

  String? _attachedName;

  /// Voice and image scans used to be a text box with a different placeholder:
  /// there was no way to attach the actual voice note or screenshot, although
  /// the analysis code behind them existed.
  Future<void> _pickVoiceNote() async {
    final picked = await _pickFile(FileType.audio, 'audio files');
    final file = picked?.files.single;
    if (file == null || file.path == null) return;
    if (file.size > _maxAudioBytes) {
      _showSnackBar(
        'That file is over 25 MB. Choose a shorter voice note.',
        isError: true,
      );
      return;
    }
    await _analyzeAttachment(File(file.path!), isVoice: true, name: file.name);
  }

  /// The system file picker throws on a phone when storage permission is
  /// refused or a picker is already open (a double tap). Without this the tap
  /// would do nothing at all, with no explanation.
  Future<FilePickerResult?> _pickFile(FileType type, String what) async {
    try {
      return await FilePicker.platform.pickFiles(
        type: type,
        allowMultiple: false,
      );
    } catch (e) {
      debugPrint('File picker failed: $e');
      _showSnackBar(
        'Could not open your $what. Allow file access for ScamShield in '
        'Settings and try again.',
        isError: true,
      );
      return null;
    }
  }

  Future<void> _pickImage(ImageSource from) async {
    XFile? picked;
    try {
      picked = await ImagePicker().pickImage(source: from, imageQuality: 92);
    } catch (e) {
      _showSnackBar(
        from == ImageSource.camera
            ? 'Could not open the camera. Check the camera permission in Settings.'
            : 'Could not open your photos. Check the permission in Settings.',
        isError: true,
      );
      return;
    }
    if (picked == null) return;
    final size = await picked.length();
    if (size > _maxImageBytes) {
      _showSnackBar(
        'That image is over 10 MB. Choose a smaller one.',
        isError: true,
      );
      return;
    }
    await _analyzeAttachment(
      File(picked.path),
      isVoice: false,
      name: picked.name,
    );
  }

  Future<void> _pickImageFile() async {
    final picked = await _pickFile(FileType.image, 'images');
    final file = picked?.files.single;
    if (file == null || file.path == null) return;
    if (file.size > _maxImageBytes) {
      _showSnackBar(
        'That image is over 10 MB. Choose a smaller one.',
        isError: true,
      );
      return;
    }
    await _analyzeAttachment(File(file.path!), isVoice: false, name: file.name);
  }

  Future<void> _analyzeAttachment(
    File file, {
    required bool isVoice,
    String? name,
    String? source,
  }) async {
    final label = name ?? file.path.split('/').last;
    setState(() {
      _isAnalyzing = true;
      _result = null;
      _preview = null;
      _attachedName = label;
    });

    final result = isVoice
        ? await ApiService.analyzeVoice(file)
        : await ApiService.analyzeImage(file);

    // A failed upload says nothing about the file, so don't file it in
    // history as if it had been checked.
    final failed = _isFailedResult(result);
    if (!failed) {
      try {
        final record = ScanRecord.fromAnalysisResult(
          inputText: '${isVoice ? 'Voice note' : 'Image'}: $label',
          result: result,
          source: source ?? (isVoice ? 'Voice Note' : 'Image'),
        );
        await _repo.saveScan(record);
      } catch (_) {}
      _maybeAlertFamily(result);
    }

    if (mounted) {
      setState(() {
        _result = result;
        _isAnalyzing = false;
        // An attachment has no reportable URL of its own — clear any leftover
        // community-report state from a previous text/link scan.
        _reportableUrl = null;
        _reputation = null;
        _reportSubmitted = false;
        // The transcript / OCR text isn't surfaced here, so there is nothing
        // stable to hash: feedback is offered on text and link scans only.
        _analyzedText = null;
        _feedbackGiven = null;
        _preview = null;
      });
      if (failed) {
        final what = isVoice ? 'voice note' : 'image';
        final why = result.reasons.first.description;
        _showSnackBar(
          why == ApiService.uploadUnreachable
              ? 'Could not analyse the $what. It needs the ScamShield server: '
                    'check Profile > Server address.'
              : 'Could not analyse the $what. $why',
          isError: true,
        );
      }
    }
  }

  Future<void> _analyze({String? source, bool example = false}) async {
    final text = _controller.text.trim();
    if (text.isEmpty) {
      _showSnackBar(LocalizationService.tr('scan_empty_input'), isError: true);
      return;
    }

    AnalysisResult? preview;
    if (!BackendConfig.isAwake) {
      try {
        preview = ScamDetector.analyze(text);
      } catch (_) {}
    }
    setState(() {
      _isAnalyzing = true;
      _result = null;
      _preview = preview;
    });

    AnalysisResult result;
    try {
      result = await ApiService.analyzeMessage(text);
      if (result.riskScore == 0 &&
          !result.aiPowered &&
          (result.reasons.isEmpty ||
              result.reasons.first.label == 'Analysis Unavailable')) {
        result = ScamDetector.analyze(text);
      }
    } catch (_) {
      result = ScamDetector.analyze(text);
    }

    result = await _withThreatIntel(text, result);

    // An example is for trying the app out. It is not kept in History and
    // never alerts family, however scary it looks.
    if (!example) {
      try {
        final resolvedSource = source ?? (_activeTab == 1 ? 'Link' : 'Manual');
        final record = ScanRecord.fromAnalysisResult(
          inputText: text,
          result: result,
          source: resolvedSource,
        );
        await _repo.saveScan(record);
      } catch (_) {}

      _maybeAlertFamily(result);
    }

    if (mounted) {
      setState(() {
        _result = result;
        _isAnalyzing = false;
        _reportableUrl = null;
        _reputation = null;
        _reportSubmitted = false;
        _analyzedText = text;
        _feedbackGiven = null;
        _resultIsExample = example;
        _preview = null;
      });
      _maybeCheckCommunityReputation(text);
    }
  }

  /// The text analysis only reads the wording, so a known-malicious link with
  /// calm wording came back SAFE. Every link in the message is also checked
  /// with Google Safe Browsing and VirusTotal (through the server); a hit makes
  /// the verdict a scam whatever the wording says.
  Future<AnalysisResult> _withThreatIntel(
    String text,
    AnalysisResult result,
  ) async {
    try {
      final urls = RegExp(r'https?://[^\s]+', caseSensitive: false)
          .allMatches(text)
          .map((m) => m.group(0)!.replaceAll(RegExp(r'[).,;!?]+$'), ''))
          .toSet()
          .take(5)
          .toList();
      if (urls.isEmpty) return result;
      final checks = await OsintService.checkUrlsGoogleSafeBrowsing(urls);
      final flagged = checks.where((c) => c.isMalicious).toList();
      if (flagged.isEmpty) return result;
      final providers = flagged.map((c) => c.provider).toSet().join(' and ');
      return AnalysisResult(
        classification: ScamClassification.scam,
        riskScore: result.riskScore < 95 ? 95 : result.riskScore,
        aiPowered: result.aiPowered,
        summary:
            'A link in this message is flagged as dangerous by $providers. '
            'Do not open it.',
        reasons: [
          for (final c in flagged)
            DetectionReason(
              label: 'Flagged by ${c.provider}',
              description: c.details,
              scoreContribution: 60,
              iconCategory: IconCategory.link,
            ),
          ...result.reasons,
        ],
      );
    } catch (_) {
      return result;
    }
  }

  /// Relays a dangerous verdict to the user's family group, if they're in one.
  ///
  /// Fire-and-forget on purpose: a relative's phone being unreachable must
  /// never delay or fail the scan the user is standing there waiting for. Only
  /// the verdict and summary go out — never the message itself.
  void _maybeAlertFamily(AnalysisResult result) {
    final isDangerous =
        result.classification == ScamClassification.scam ||
        (result.classification == ScamClassification.suspicious &&
            result.riskScore >= 60);
    if (!isDangerous) return;

    CloudAccountService.raiseAlert(
      classification: result.classification.name,
      riskScore: result.riskScore,
      summary: result.summary,
    );
  }

  /// A URL/link is a stable enough indicator to crowdsource against — free
  /// text isn't (two people rarely type the exact same scam message), so
  /// community reporting is scoped to the Link/URL tab.
  void _maybeCheckCommunityReputation(String text) {
    final looksLikeUrl =
        _activeTab == 1 ||
        text.startsWith('http://') ||
        text.startsWith('https://');
    if (!looksLikeUrl) return;

    final url = text;
    setState(() => _reportableUrl = url);
    CommunityReportService.checkReputation(
      type: IndicatorType.url,
      value: url,
    ).then((result) {
      if (mounted && _reportableUrl == url) {
        setState(() => _reputation = result);
      }
    });
  }

  Future<void> _reportCurrentUrlAsScam() async {
    final url = _reportableUrl;
    if (url == null || _reportSubmitting) return;

    setState(() => _reportSubmitting = true);
    final ok = await CommunityReportService.reportIndicator(
      type: IndicatorType.url,
      value: url,
      category: _result?.classification.name,
    );
    if (!mounted) return;
    setState(() {
      _reportSubmitting = false;
      _reportSubmitted = ok;
    });
    _showSnackBar(
      ok
          ? 'Thanks — reported to help protect other users.'
          : 'Could not submit the report. Check your connection.',
      isError: !ok,
    );
  }

  void _clearAll() {
    setState(() {
      _controller.clear();
      _result = null;
      _reportableUrl = null;
      _reputation = null;
      _reportSubmitted = false;
      _analyzedText = null;
      _feedbackGiven = null;
    });
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    if (data?.text != null && data!.text!.isNotEmpty) {
      _controller.text = data.text!;
      _controller.selection = TextSelection.fromPosition(
        TextPosition(offset: _controller.text.length),
      );
    } else {
      _showSnackBar('Clipboard is empty.', isError: false);
    }
  }

  Future<void> _scanQrCode() async {
    final decoded = await Navigator.of(
      context,
    ).push<String>(MaterialPageRoute(builder: (_) => const QrScanScreen()));
    if (!mounted || decoded == null || decoded.isEmpty) return;
    await _handleQrPayload(decoded);
  }

  /// What happens to a QR code's contents, whether a camera read them or the
  /// person tapped an example.
  Future<void> _handleQrPayload(String decoded) async {
    // A UPI payment QR gets the dedicated pre-payment check rather than being
    // dropped into the text box: the payee handle is the thing that needs
    // verifying, and it needs verifying *before* the payment app opens.
    final upi = UpiParser.tryParse(decoded);
    if (upi != null) {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => UpiVerifyScreen(request: upi, rawPayload: decoded),
        ),
      );
      return;
    }

    // Show what the code actually holds (the real address, who owns it, and
    // the tricks used to disguise bad ones) BEFORE anything is analysed or
    // opened. A verdict alone doesn't tell someone where they'd be sent.
    final action = await Navigator.of(context).push<QrAction>(
      MaterialPageRoute(builder: (_) => QrResultScreen(raw: decoded)),
    );
    if (!mounted || action != QrAction.analyze) return;

    setState(() {
      _activeTab = 1; // QR payloads are almost always a URL/UPI link
      _controller.text = decoded;
      _controller.selection = TextSelection.fromPosition(
        TextPosition(offset: _controller.text.length),
      );
    });
    _analyze();
  }

  void _showSnackBar(String message, {required bool isError}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? AppColors.danger : AppColors.textPrimary,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(LocalizationService.tr('scan_title')),
        centerTitle: false,
        actions: [
          if (_result != null || _controller.text.isNotEmpty)
            TextButton.icon(
              onPressed: _clearAll,
              icon: const Icon(Icons.refresh, size: 20),
              label: Text(LocalizationService.tr('scan_clear')),
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          AppSpacing.sm,
          AppSpacing.screen,
          AppSpacing.xxxl,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // No entrance animation on the controls: they are the screen, and
            // making someone wait for them to slide in is motion for its own
            // sake. Only the result animates, because it is new information.
            _buildTabHeader(),
            const SizedBox(height: AppSpacing.lg),
            if (_activeTab == _appTab) ...[
              _buildAppPanel(),
              const SizedBox(height: AppSpacing.xxxl),
              _buildMoreScans(),
            ] else ...[
              _buildInputField(),
              const SizedBox(height: AppSpacing.lg),
              _buildActionButton(),
              const SizedBox(height: AppSpacing.xxl),
              if (_isAnalyzing) _buildAnalyzingWidget(),
              if (_result != null && !_isAnalyzing)
                Reveal(onChange: true, child: _buildResultCard()),
              if (_result != null &&
                  !_isAnalyzing &&
                  _result!.classification == ScamClassification.scam) ...[
                const SizedBox(height: AppSpacing.lg),
                Reveal(onChange: true, child: const PaidCheckCard()),
              ],
              if (_result != null &&
                  !_isAnalyzing &&
                  _analyzedText != null) ...[
                const SizedBox(height: AppSpacing.lg),
                Reveal(onChange: true, child: _buildFeedbackSection()),
              ],
              if (_result != null &&
                  !_isAnalyzing &&
                  _reportableUrl != null) ...[
                const SizedBox(height: AppSpacing.lg),
                Reveal(onChange: true, child: _buildCommunitySection()),
              ],
              if (_result == null && !_isAnalyzing) _buildSamplePrompts(),
              // Stays after a result too: it used to vanish with the first
              // check, taking the app, QR and email checks with it.
              if (!_isAnalyzing) ...[
                const SizedBox(height: AppSpacing.xxxl),
                _buildMoreScans(),
              ],
            ],
          ],
        ),
      ),
    );
  }

  /// A slim segmented control.
  ///
  /// This was a 2×2 block of four full-width tabs with ALL-CAPS labels, which
  /// ate about a fifth of the screen before the user could type anything. Four
  /// short segments on one row say the same thing in a quarter of the space.
  Widget _buildTabHeader() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.surfaceLight),
      ),
      child: Row(
        children: [
          Expanded(
            child: _buildTabButton(
              0,
              'Text',
              Icons.chat_bubble_outline_rounded,
            ),
          ),
          Expanded(child: _buildTabButton(1, 'Link', Icons.link_rounded)),
          Expanded(child: _buildTabButton(2, 'Voice', Icons.mic_none_rounded)),
          Expanded(child: _buildTabButton(3, 'Image', Icons.image_outlined)),
          // Apps sit with the other things people get sent. Behind "More ways
          // to check" at the foot of the page, people did not find them.
          Expanded(child: _buildTabButton(4, 'App', Icons.android_rounded)),
        ],
      ),
    );
  }

  Widget _buildTabButton(int index, String label, IconData icon) {
    final isSel = _activeTab == index;
    return GestureDetector(
      onTap: () => setState(() => _activeTab = index),
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: AppMotion.fast,
        curve: AppMotion.curve,
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: isSel ? AppColors.primaryWash : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
        child: Column(
          children: [
            Icon(
              icon,
              color: isSel ? AppColors.primary : AppColors.textSecondary,
              size: 22,
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                color: isSel ? AppColors.primary : AppColors.textSecondary,
                fontWeight: isSel ? FontWeight.w600 : FontWeight.w400,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The input.
  ///
  /// The ALL-CAPS "PASTE SUSPICIOUS TEXT" header above the field is gone — the
  /// placeholder already says what to do, and a label that repeats the
  /// placeholder is just noise above the thing you were going to tap anyway.
  /// Paste and Scan-QR became icon buttons on one quiet row underneath.
  Widget _buildInputField() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.surfaceLight),
      ),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _controller,
            focusNode: _focusNode,
            maxLines: 6,
            minLines: 4,
            style: AppText.body,
            decoration: InputDecoration(
              hintText: _activeTab == 0
                  ? LocalizationService.tr('scan_hint')
                  : _activeTab == 1
                  ? 'Paste the link here'
                  : _activeTab == 2
                  ? 'Attach a voice note below, or paste what the caller said'
                  : 'Attach a screenshot or photo below, or paste its text',
              hintStyle: AppText.bodyMuted,
              filled: false,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                vertical: AppSpacing.sm,
              ),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
            ),
          ),
          if (_attachedName != null && (_activeTab == 2 || _activeTab == 3))
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Row(
                children: [
                  Icon(
                    _activeTab == 2
                        ? Icons.graphic_eq_rounded
                        : Icons.image_outlined,
                    size: 16,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _attachedName!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.caption,
                    ),
                  ),
                  InkWell(
                    onTap: () => setState(() => _attachedName = null),
                    child: const Padding(
                      padding: EdgeInsets.all(4),
                      child: Icon(Icons.close, size: 14),
                    ),
                  ),
                ],
              ),
            ),
          const Divider(height: 1),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Five actions on the Image tab are wider than a phone, so they
              // wrap onto a second line instead of overflowing the card.
              Expanded(
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _inputAction(
                      Icons.content_paste_rounded,
                      'Paste',
                      _pasteFromClipboard,
                    ),
                    _inputAction(
                      Icons.qr_code_scanner_rounded,
                      'Scan QR',
                      _scanQrCode,
                    ),
                    if (_activeTab == 2)
                      _inputAction(
                        Icons.attach_file_rounded,
                        'Attach voice note',
                        _pickVoiceNote,
                      ),
                    if (_activeTab == 3) ...[
                      _inputAction(
                        Icons.photo_library_outlined,
                        'Gallery',
                        () => _pickImage(ImageSource.gallery),
                      ),
                      _inputAction(
                        Icons.photo_camera_outlined,
                        'Camera',
                        () => _pickImage(ImageSource.camera),
                      ),
                      _inputAction(
                        Icons.folder_open_outlined,
                        'Files',
                        _pickImageFile,
                      ),
                    ],
                    ..._exampleActions(),
                  ],
                ),
              ),
              if (_controller.text.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(left: 8, top: 10),
                  child: Text(
                    '${_controller.text.trim().length}',
                    style: AppText.caption,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// One tap runs a ready-made scam or safe example for the open tab, so a
  /// demo does not depend on typing, a file or a camera.
  List<Widget> _exampleActions() {
    final kind = switch (_activeTab) {
      0 || 3 => ExampleKind.text,
      1 => ExampleKind.link,
      2 => ExampleKind.voice,
      _ => null,
    };
    if (kind == null) return const [];
    final list = ScanExamples.of(kind);
    final scam = list.firstWhere((e) => e.expect == 'scam');
    final safe = list.firstWhere((e) => e.expect == 'safe');
    Widget chip(String label, IconData icon, Color color, ScanExample e) {
      return Padding(
        padding: const EdgeInsets.only(right: 8, top: 4),
        child: OutlinedButton.icon(
          onPressed: _isAnalyzing ? null : () => _tryExample(e),
          icon: Icon(icon, size: 18),
          label: Text(label),
          style: OutlinedButton.styleFrom(
            foregroundColor: color,
            side: BorderSide(color: color.withValues(alpha: 0.7)),
            minimumSize: const Size(44, 40),
          ),
        ),
      );
    }

    final tag = switch (_activeTab) {
      2 => 'call',
      3 => 'screenshot',
      _ => '',
    };
    return [
      chip(
        tag.isEmpty ? 'Scam example' : 'Scam $tag example',
        Icons.warning_amber_rounded,
        AppColors.danger,
        scam,
      ),
      chip(
        tag.isEmpty ? 'Safe example' : 'Safe $tag example',
        Icons.verified_outlined,
        AppColors.success,
        safe,
      ),
      if (_activeTab == 1)
        chip(
          'QR example',
          Icons.qr_code_2_rounded,
          AppColors.danger,
          ScanExamples.of(ExampleKind.qr).firstWhere((e) => e.isScam),
        ),
    ];
  }

  Widget _inputAction(IconData icon, String label, VoidCallback onTap) {
    return TextButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 20, color: AppColors.primary),
      label: Text(label, style: const TextStyle(fontSize: 15)),
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
        minimumSize: const Size(44, 44),
      ),
    );
  }

  /// One primary action, in plain words.
  ///
  /// Was a gradient-filled "ANALYZE FOR THREATS". The gradient is gone (the
  /// theme's flat primary is enough to mark the one thing on screen you press)
  /// and so is the jargon — "check" is what a person would call this.
  Widget _buildActionButton() {
    final hasText = _controller.text.trim().isNotEmpty;
    return ElevatedButton.icon(
      onPressed: _isAnalyzing
          ? null
          : hasText
          ? _analyze
          : () => _showSnackBar(
              'Paste or type a message, link or number first, or attach a '
              'file.',
              isError: false,
            ),
      icon: const Icon(Icons.shield_outlined, size: 20),
      label: Text(LocalizationService.tr('scan_button')),
    );
  }

  /// The waiting state.
  ///
  /// Was a pulsing 48px brain icon over "Analyzing with Gemini AI…". Two
  /// problems: the animation added drama to a moment that is already tense,
  /// and the copy named a provider that may not even be the one running —
  /// analysis falls back to Groq or to the on-device engine, and says so
  /// honestly now.
  Widget _buildAnalyzingWidget() =>
      AnalyzingCard(waking: !BackendConfig.isAwake, preview: _preview);

  /// The verdict — the single most important thing this app ever renders.
  ///
  /// What changed: the answer now leads with what to *do*, not what was
  /// measured. The old card opened with a coloured word, a "GEMINI AI" badge
  /// and "Risk Score: 87/100" — a measurement, a vendor name, and a number
  /// nobody can act on, all above the advice. Someone reading this is often
  /// mid-decision about whether to tap a link or send money; the instruction
  /// belongs at the top and the diagnostics belong below it.
  ///
  /// The verdict's colour, icon and wording come from the shared kit
  /// (verdictStyleFor), so this card, History, Home and Simple Mode cannot
  /// describe the same result differently.
  /// True for the placeholder result an upload that could not be analysed
  /// turns into. It carries no verdict, so it is shown as "couldn't check",
  /// never as a (misleading) caution with a score of 0.
  static bool _isFailedResult(AnalysisResult r) =>
      _isFailedUpload(r) ||
      (r.reasons.isNotEmpty && r.reasons.first.label == 'Analysis Unavailable');

  /// Only image/voice uploads that were never analysed get the dedicated card;
  /// a text scan that fell back to the on-device engine still has a real
  /// verdict to show.
  static bool _isFailedUpload(AnalysisResult r) =>
      r.reasons.isNotEmpty &&
      (r.reasons.first.label == ApiService.voiceFailedLabel ||
          r.reasons.first.label == ApiService.imageFailedLabel);

  Widget _buildCouldNotCheckCard(AnalysisResult r) {
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.help_outline_rounded,
            size: 32,
            color: AppColors.textSecondary,
          ),
          const SizedBox(height: AppSpacing.md),
          Text("Couldn't check this", style: AppText.heading),
          const SizedBox(height: AppSpacing.sm),
          Text(r.reasons.first.description, style: AppText.body),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Nothing was analysed, so this is not a verdict of safety. '
            'Try again in a minute, or paste the message text instead.',
            style: AppText.secondary,
          ),
        ],
      ),
    );
  }

  Widget _buildResultCard() {
    final r = _result!;
    if (_isFailedUpload(r)) return _buildCouldNotCheckCard(r);
    final key = r.classification.name;
    final v = verdictStyleFor(key);
    final english = LocalizationService.language.value == 'en';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        VerdictPanel(
          key,
          // The shared English sentence where we have it, the translated
          // verdict otherwise: this is the one line that must be understood.
          headline: english ? null : LocalizationService.tr('verdict_$key'),
          advice: english
              ? null
              : LocalizationService.tr('verdict_${key}_detail'),
          actions: [
            if (v.verdict == Verdict.scam)
              VerdictPanelButton(
                label: 'Report this scam',
                icon: Icons.local_police_outlined,
                verdictColor: v.color,
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => CybercrimeScreen(
                      record: ScanRecord.fromAnalysisResult(
                        inputText: _analyzedText ?? _controller.text,
                        result: r,
                        source: 'Manual',
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                english
                    ? 'Why we think so'
                    : LocalizationService.tr('scan_summary'),
                style: AppText.heading,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(r.summary, style: AppText.body),
              if (r.reasons.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.lg),
                for (final reason in r.reasons)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Icon(
                            v.verdict == Verdict.safe
                                ? Icons.check_rounded
                                : Icons.error_outline_rounded,
                            size: 20,
                            color: v.color,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(reason.label, style: AppText.subheading),
                              const SizedBox(height: 2),
                              Text(
                                reason.description,
                                style: AppText.secondary,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
              const Divider(height: AppSpacing.xxl),
              // The score, said in words, and where the answer came from.
              Text(
                '${LocalizationService.tr('scan_risk_score')}: '
                '${r.riskScore} out of 100. '
                '${r.aiPowered ? 'Checked by ScamShield\'s AI.' : 'Checked on this phone.'}',
                style: AppText.caption,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _submitFeedback(VerdictAgreement agreement) async {
    final text = _analyzedText;
    final result = _result;
    if (text == null || result == null || _feedbackSending) return;

    setState(() => _feedbackSending = true);
    final outcome = await VerdictFeedbackService.submit(
      text: text,
      classification: result.classification.name,
      riskScore: result.riskScore,
      agreement: agreement,
    );
    if (!mounted) return;

    setState(() {
      _feedbackSending = false;
      // Claim it only if it was actually recorded, here or on the server.
      _feedbackGiven = outcome == FeedbackOutcome.notRecorded
          ? null
          : agreement;
    });

    if (outcome == FeedbackOutcome.notRecorded) {
      _showSnackBar(
        "Couldn't record that: consent for sending feedback isn't on file.",
        isError: true,
      );
      return;
    }

    if (agreement == VerdictAgreement.missed) {
      // "It was a scam" is not just a data point. This person may have lost
      // money or be about to, so put the next step right there.
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 10),
          behavior: SnackBarBehavior.floating,
          content: Text(
            outcome == FeedbackOutcome.sent
                ? 'Thanks. If you lost money or shared details, report it now.'
                : 'Saved on this device. If you lost money or shared details, report it now.',
          ),
          action: SnackBarAction(
            label: 'Report',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => CybercrimeScreen(
                  record: ScanRecord.fromAnalysisResult(
                    inputText: text,
                    result: result,
                    source: 'Manual',
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    } else if (outcome == FeedbackOutcome.savedOnDevice) {
      _showSnackBar(
        'Saved on this device. It will be sent when the server is reachable.',
        isError: false,
      );
    }
  }

  /// "Was this right?" — the one thing the detection pipeline cannot work out
  /// on its own. A false positive on a real bank SMS is invisible to us unless
  /// the person who received it says so.
  Widget _buildFeedbackSection() {
    final r = _result!;
    final flagged = r.classification != ScamClassification.safe;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _feedbackCard(flagged),
        if (flagged && !_resultIsExample) ...[
          WarnFamilyButton(
            classification: r.classification.name,
            original: _analyzedText,
            summary: r.summary,
          ),
          const SizedBox(height: 8),
        ],
        if (!_resultIsExample)
          TextButton.icon(
            onPressed: _reportWrongAnswer,
            icon: const Icon(Icons.flag_outlined, size: 20),
            label: const Text('Report a wrong answer'),
            style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          ),
      ],
    );
  }

  Future<void> _reportWrongAnswer() async {
    final text = _analyzedText;
    final result = _result;
    if (text == null || result == null) return;
    await showReportWrongAnswerSheet(
      context,
      text: text,
      shown: result.classification.name,
      riskScore: result.riskScore,
      source: _activeTab == 1 ? 'link' : 'text',
    );
  }

  Widget _feedbackCard(bool flagged) {
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: _feedbackGiven != null
          ? Row(
              children: [
                const Icon(
                  Icons.check_circle_outline,
                  color: AppColors.primary,
                  size: 22,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    LocalizationService.tr('feedback_thanks'),
                    style: AppText.body,
                  ),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  LocalizationService.tr('feedback_prompt'),
                  style: AppText.subheading,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  LocalizationService.tr('feedback_privacy'),
                  style: AppText.secondary,
                ),
                const SizedBox(height: AppSpacing.lg),
                // Stacked, not side by side: the labels are whole phrases,
                // and at a large font size two half-width buttons cut them off.
                _feedbackButton(
                  label: LocalizationService.tr('feedback_correct'),
                  icon: Icons.thumb_up_outlined,
                  agreement: VerdictAgreement.correct,
                ),
                const SizedBox(height: AppSpacing.sm),
                // The useful wrong answer differs by verdict: on a flagged
                // message the mistake worth reporting is "this is actually
                // fine", and on a safe one it is "this was actually a scam".
                flagged
                    ? _feedbackButton(
                        label: LocalizationService.tr('feedback_legit'),
                        icon: Icons.thumb_down_outlined,
                        agreement: VerdictAgreement.falsePositive,
                      )
                    : _feedbackButton(
                        label: LocalizationService.tr('feedback_was_scam'),
                        icon: Icons.thumb_down_outlined,
                        agreement: VerdictAgreement.missed,
                      ),
              ],
            ),
    );
  }

  /// Both answers look the same: neither is the "right" one to press, and
  /// green and red are reserved for verdicts.
  Widget _feedbackButton({
    required String label,
    required IconData icon,
    required VerdictAgreement agreement,
  }) {
    return OutlinedButton.icon(
      onPressed: _feedbackSending ? null : () => _submitFeedback(agreement),
      icon: Icon(icon, size: 20),
      label: Text(label),
      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
    );
  }

  Widget _buildCommunitySection() {
    final reputation = _reputation;
    final (String text, Color color) = switch (reputation) {
      null => (
        'Checking what other people reported...',
        AppColors.textSecondary,
      ),
      _ when !reputation.checked => (
        'Could not reach the community reports right now.',
        AppColors.textSecondary,
      ),
      _ when reputation.reported => (
        '${reputation.reportCount} people reported this link as a scam'
            '${reputation.category != null ? " (${reputation.category})" : ""}.',
        AppColors.danger,
      ),
      _ when reputation.reportCount > 0 => (
        'Reported ${reputation.reportCount} time(s). Not yet enough reports '
            'to be sure.',
        AppColors.warning,
      ),
      _ => ('Nobody has reported this link yet.', AppColors.textSecondary),
    };
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Community reports', style: AppText.subheading),
          const SizedBox(height: AppSpacing.xs),
          Text(
            text,
            style: AppText.body.copyWith(
              color: color,
              fontWeight: color == AppColors.textSecondary
                  ? FontWeight.w400
                  : FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          OutlinedButton.icon(
            onPressed: (_reportSubmitting || _reportSubmitted)
                ? null
                : _reportCurrentUrlAsScam,
            icon: Icon(
              _reportSubmitted
                  ? Icons.check_circle_outline
                  : Icons.flag_outlined,
              size: 20,
            ),
            label: Text(
              _reportSubmitted
                  ? 'Reported. Thank you.'
                  : 'Report this link as a scam',
            ),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
          ),
        ],
      ),
    );
  }

  static const _appTab = 4;

  /// The App tab: apps are checked on their own screen, which has the full
  /// report, so this explains what it is for and opens the file picker.
  Widget _buildAppPanel() {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Check an app before you install it', style: AppText.heading),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Scammers send fake bank, KYC and delivery apps as .apk files on '
            'WhatsApp and SMS. Pick the file: ScamShield shows what it could '
            'do on your phone and whether it matches known malware.',
            style: AppText.bodyMuted,
          ),
          const SizedBox(height: AppSpacing.lg),
          ElevatedButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const ApkScanScreen(pickOnOpen: true),
              ),
            ),
            icon: const Icon(Icons.android_rounded, size: 20),
            label: const Text('Choose an app file'),
          ),
        ],
      ),
    );
  }

  /// Every other kind of check the app can do, one tap from the Scan tab.
  /// They used to be spread over Home, a bottom sheet and the Breach tab, so
  /// people on this screen never found the APK scanner or the email check.
  Widget _buildMoreScans() {
    void open(Widget screen) =>
        Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    final scans = <(IconData, String, String, VoidCallback)>[
      (
        Icons.android_rounded,
        'App (APK)',
        'Permissions, YARA, VirusTotal',
        () => open(const ApkScanScreen()),
      ),
      (
        Icons.qr_code_scanner,
        'QR or UPI code',
        'Where it leads, who gets paid',
        _scanQrCode,
      ),
      (
        Icons.folder_open_rounded,
        'File or clipboard',
        'Documents, screenshots, copied text',
        () => ScanNowBottomSheet.show(context),
      ),
      (
        Icons.alternate_email,
        'Email leak',
        'Was my email in a breach?',
        () => open(const BreachScreen()),
      ),
      (
        Icons.phonelink_lock_outlined,
        'Device check',
        'Root status and SIM safety',
        () => open(const SimLockScreen()),
      ),
      (
        Icons.local_police_outlined,
        'Report a scam',
        'Call 1930, evidence PDF',
        () => open(const CybercrimeScreen()),
      ),
      (
        Icons.fact_check_outlined,
        'How ScamShield checks',
        'What is looked at, and test it yourself',
        () => open(const HowWeCheckScreen()),
      ),
    ];

    return AppSection(
      label: 'More ways to check',
      child: AppListGroup(
        children: [
          for (final (icon, title, subtitle, onTap) in scans)
            AppListRow(
              icon: icon,
              title: title,
              subtitle: subtitle,
              onTap: onTap,
            ),
        ],
      ),
    );
  }

  /// Tappable examples for the open tab. Each one runs the real check, so a
  /// person can see what a scam looks like and what a genuine message does.
  Widget _buildSamplePrompts() {
    final kinds = switch (_activeTab) {
      0 => [ExampleKind.text],
      1 => [ExampleKind.link, ExampleKind.qr],
      2 => [ExampleKind.voice],
      3 => [ExampleKind.text],
      _ => <ExampleKind>[],
    };
    if (kinds.isEmpty) return const SizedBox.shrink();
    final examples = [for (final k in kinds) ...ScanExamples.of(k)];
    final label = switch (_activeTab) {
      0 => 'Not sure what to paste? Try an example',
      1 => 'Try an example link or QR code',
      3 => 'No screenshot handy? Try the text a screenshot might hold',
      _ => 'Try an example of what a caller says',
    };

    return AppSection(
      label: label,
      child: AppListGroup(
        children: [
          for (final e in examples)
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => _tryExample(e),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Icon(
                          switch (e.kind) {
                            ExampleKind.text => Icons.sms_outlined,
                            ExampleKind.link => Icons.link_rounded,
                            ExampleKind.voice => Icons.mic_none_rounded,
                            ExampleKind.qr => Icons.qr_code_2_rounded,
                          },
                          color: AppColors.textSecondary,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(e.title, style: AppText.subheading),
                            const SizedBox(height: 2),
                            Text(
                              e.body,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.secondary,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              e.expect == 'scam'
                                  ? 'Example of a scam'
                                  : e.expect == 'safe'
                                  ? 'Example of a genuine one'
                                  : 'Example of a payment QR',
                              style: AppText.caption.copyWith(
                                color: e.expect == 'scam'
                                    ? AppColors.danger
                                    : e.expect == 'safe'
                                    ? AppColors.success
                                    : AppColors.textSecondary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _tryExample(ScanExample e) {
    if (e.kind == ExampleKind.qr) {
      _handleQrPayload(e.body);
      return;
    }
    _controller.text = e.body;
    _analyze(source: 'Example', example: true);
  }
}

/// Shown while a check runs. If the server may be asleep, says so after a few
/// seconds and, when the phone's own rules already see a problem, shows that
/// at once so nobody has to sit through the wait with no answer.
@visibleForTesting
class AnalyzingCard extends StatefulWidget {
  const AnalyzingCard({super.key, required this.waking, this.preview});

  final bool waking;
  final AnalysisResult? preview;

  @override
  State<AnalyzingCard> createState() => AnalyzingCardState();
}

class AnalyzingCardState extends State<AnalyzingCard> {
  Timer? _timer;
  bool _slow = false;

  @override
  void initState() {
    super.initState();
    if (widget.waking) {
      _timer = Timer(const Duration(seconds: 3), () {
        if (mounted) setState(() => _slow = true);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.preview;
    // Only a warning is shown early. "No red flags yet" would read as safe
    // before the deeper check has had its say.
    final warn = p != null && p.classification != ScamClassification.safe;
    return AppCard(
      padding: const EdgeInsets.symmetric(
        vertical: AppSpacing.xxl,
        horizontal: AppSpacing.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  LocalizationService.tr('scan_analyzing'),
                  style: AppText.body,
                ),
              ),
            ],
          ),
          if (_slow) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              'Waking up our server. Free hosting sleeps when idle, so the '
              'first check can take up to a minute. Later ones are quick.',
              style: AppText.secondary,
            ),
          ],
          if (_slow && warn) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              'Meanwhile, a quick look on this phone: '
              '${p.classification == ScamClassification.scam ? 'this looks like a scam' : 'this looks suspicious'}. '
              'Do not tap links or share anything until the full check is done.',
              style: AppText.body.copyWith(fontWeight: FontWeight.w600),
            ),
          ],
        ],
      ),
    );
  }
}
