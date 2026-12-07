// lib/services/api_service.dart

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'scam_detector.dart';
import 'consent_service.dart';
import 'backend_config.dart';

class ApiService {
  static final ConsentService _consentService = ConsentService();
  // The Android emulator reaches the host machine via 10.0.2.2, not 127.0.0.1
  // (which resolves to the emulator itself). Hardcoding the loopback address
  // meant every text analysis silently failed on Android and fell into the
  // error path. Matches the resolution used by ScannerService/OsintService.
  static String get _baseUrl => BackendConfig.baseUrl;

  /// Calls the FastAPI backend to analyze the text using Gemini AI.
  ///
  /// Data-minimisation control (DPDP): if the user has turned off
  /// AI-assisted analysis in Settings > Privacy & Data, this skips the
  /// network call entirely rather than sending scan content to a
  /// third-party AI provider. The caller's existing fallback path (matching
  /// the "Analysis Unavailable" label) then runs the on-device heuristic
  /// engine, so scanning keeps working with no other code changes needed.
  static Future<AnalysisResult> analyzeMessage(String text) async {
    if (!await _consentService.isAiProcessingEnabled()) {
      return const AnalysisResult(
        classification: ScamClassification.safe,
        riskScore: 0,
        aiPowered: false,
        reasons: [
          DetectionReason(
            label: 'Analysis Unavailable',
            description:
                'AI-assisted analysis is turned off in Settings > Privacy & Data. '
                'Using the on-device engine instead.',
            scoreContribution: 0,
            iconCategory: IconCategory.suspicious,
          ),
        ],
        summary: 'AI-assisted analysis is disabled by your privacy settings.',
      );
    }
    try {
      final response = await http
          .post(
            Uri.parse('$_baseUrl/analyze'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'text': text}),
          )
          .timeout(BackendConfig.timeout(const Duration(seconds: 10)));

      if (response.statusCode == 200) {
        BackendConfig.markAwake();
        final Map<String, dynamic> data = jsonDecode(response.body);
        return _parseAnalysisResult(data);
      } else {
        throw Exception('Failed to analyze message: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('ScamShield API error: $e');
      // Surface a clear, non-alarming failure state. Note the riskScore of 0
      // and the "unknown" framing: a connection failure tells us nothing about
      // the message, so scoring it 50/suspicious (as this previously did) would
      // invent a risk verdict the engine never actually produced. The raw
      // exception is logged, not shown, to avoid leaking internals to the user.
      return AnalysisResult(
        classification: ScamClassification.safe,
        riskScore: 0,
        aiPowered: false,
        reasons: [
          DetectionReason(
            label: 'Analysis Unavailable',
            description:
                'Could not reach the analysis engine, so this message has NOT been checked. '
                'Please check your connection and try again.',
            scoreContribution: 0,
            iconCategory: IconCategory.suspicious,
          ),
        ],
        summary:
            'Not analysed — the analysis service is unreachable. '
            'This is not a verdict of safety.',
      );
    }
  }

  /// Calls the FastAPI backend to analyze a voice note file.
  static Future<AnalysisResult> analyzeVoice(File audioFile) => _analyzeUpload(
    audioFile,
    path: '/analyze-voice',
    // Whisper transcription is slow, so voice gets a long timeout; 10 s made
    // every real voice note "fail".
    timeout: const Duration(seconds: 90),
    failureLabel: voiceFailedLabel,
  );

  /// Calls the FastAPI backend to analyze a screenshot image file via OCR.
  static Future<AnalysisResult> analyzeImage(File imageFile) => _analyzeUpload(
    imageFile,
    path: '/analyze-image',
    timeout: const Duration(seconds: 45),
    failureLabel: imageFailedLabel,
  );

  static const String voiceFailedLabel = 'Voice Note Scan Failed';
  static const String imageFailedLabel = 'Image Scan Failed';

  /// The failure description when no server answered at all, as opposed to a
  /// server that answered and explained why it could not analyse the file.
  static const String uploadUnreachable =
      'The ScamShield server could not be reached.';

  static Future<AnalysisResult> _analyzeUpload(
    File file, {
    required String path,
    required Duration timeout,
    required String failureLabel,
  }) async {
    String reason = uploadUnreachable;
    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('$_baseUrl$path'),
      );
      request.files.add(await http.MultipartFile.fromPath('file', file.path));
      final streamed = await request.send().timeout(
        BackendConfig.timeout(timeout),
      );
      final response = await http.Response.fromStream(
        streamed,
      ).timeout(BackendConfig.timeout(timeout));
      if (response.statusCode == 200) {
        return _parseAnalysisResult(jsonDecode(response.body));
      }
      // The server says why it refused (no speech found, no text in the
      // picture, file too large, transcription not set up). Showing that is
      // far more useful than a generic "unreachable", which sends people
      // checking a server address that is fine.
      reason =
          _serverDetail(response.body) ??
          'The server could not analyse this file.';
    } on TimeoutException {
      reason =
          'The server took too long to answer. If it was asleep, try again in a minute.';
    } catch (e) {
      debugPrint('Upload analysis error ($path): $e');
    }
    return AnalysisResult(
      classification: ScamClassification.suspicious,
      riskScore: 0,
      aiPowered: false,
      reasons: [
        DetectionReason(
          label: failureLabel,
          description: reason,
          scoreContribution: 0,
          iconCategory: IconCategory.suspicious,
        ),
      ],
      summary: 'Not analysed: $reason This is not a verdict of safety.',
    );
  }

  /// FastAPI puts a refusal's reason in `detail`, a string for HTTPException
  /// and a list for validation errors.
  static String? _serverDetail(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map && decoded['detail'] is String) {
        final text = (decoded['detail'] as String).trim();
        if (text.isNotEmpty) return text.endsWith('.') ? text : '$text.';
      }
    } catch (_) {}
    return null;
  }

  static AnalysisResult _parseAnalysisResult(Map<String, dynamic> json) {
    return AnalysisResult(
      classification: _parseClassification(json['classification']),
      riskScore: json['riskScore'] ?? 0,
      aiPowered: json['aiPowered'] ?? true,
      reasons: (json['reasons'] as List)
          .map(
            (r) => DetectionReason(
              label: r['label'],
              description: r['description'],
              scoreContribution: r['scoreContribution'],
              iconCategory: _parseIconCategory(r['iconCategory']),
            ),
          )
          .toList(),
      summary: json['summary'] ?? '',
    );
  }

  static ScamClassification _parseClassification(String? value) {
    switch (value) {
      case 'scam':
        return ScamClassification.scam;
      case 'suspicious':
        return ScamClassification.suspicious;
      case 'safe':
      default:
        return ScamClassification.safe;
    }
  }

  static IconCategory _parseIconCategory(String? value) {
    switch (value) {
      case 'financial':
        return IconCategory.financial;
      case 'link':
        return IconCategory.link;
      case 'urgency':
        return IconCategory.urgency;
      case 'manipulation':
        return IconCategory.manipulation;
      case 'safe':
        return IconCategory.safe;
      case 'suspicious':
      default:
        return IconCategory.suspicious;
    }
  }
}
