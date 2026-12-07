// lib/services/apk_report_text.dart
//
// What an APK scan report SAYS, in plain words. The screen and the PDF both
// read it, so a person sees the same verdict, reasons and checks in both, and
// neither shows raw names like READ_SMS or "YARA rule(s) matched".

/// How a single safety check came out.
enum CheckState { clear, warn, bad, skipped }

class ApkCheck {
  final CheckState state;
  final String title;
  final String detail;

  /// Extra lines (flagged web addresses) shown in monospace under the detail.
  final List<String> extra;
  const ApkCheck(this.state, this.title, this.detail, {this.extra = const []});
}

/// Something the app is able to do to the person, in words they can weigh.
class ApkCapability {
  final String title;
  final String detail;

  /// True for the powers banking trojans rely on (read OTPs, overlay, admin).
  final bool severe;
  const ApkCapability(this.title, this.detail, {required this.severe});
}

class ApkVerdictText {
  /// 'scam' | 'suspicious' | 'safe', the same words a message check uses.
  final String classification;
  final String headline;
  final String advice;
  const ApkVerdictText(this.classification, this.headline, this.advice);
}

class ApkReportText {
  ApkReportText._();

  static ApkVerdictText verdict(String level) {
    // The level's bands match how history saves the scan.
    if (level == 'CRITICAL' || level == 'HIGH') {
      return const ApkVerdictText(
        'scam',
        'Do not install this app',
        'It shows signs found in harmful apps. Delete the file, and do not '
            'install it even if someone tells you to.',
      );
    }
    if (level == 'MEDIUM') {
      return const ApkVerdictText(
        'suspicious',
        'Be careful with this app',
        'Install it only if you trust where it came from. Apps from the '
            'Play Store are safer.',
      );
    }
    return const ApkVerdictText(
      'safe',
      'No danger signs found',
      'Our checks found nothing harmful. Still, install apps only from '
          'sources you trust.',
    );
  }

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

  static const _words = <String, (String, String)>{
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

  /// The high-risk permission names the report carries (short form).
  static List<String> riskyPermissions(Map<String, dynamic> report) {
    final androguard = report['androguard'] as Map<String, dynamic>? ?? {};
    final names = <String>[];
    for (final p
        in (androguard['dangerous_permissions'] as List<dynamic>?) ??
            const []) {
      final short = '$p'.replaceAll('android.permission.', '');
      if (!names.contains(short)) names.add(short);
    }
    return names;
  }

  static int totalPermissions(Map<String, dynamic> report) {
    final androguard = report['androguard'] as Map<String, dynamic>? ?? {};
    return ((androguard['permissions'] as List<dynamic>?) ?? const []).length;
  }

  /// What the app could do, the most dangerous first.
  static List<ApkCapability> capabilities(Map<String, dynamic> report) {
    final list = [
      for (final n in riskyPermissions(report))
        ApkCapability(
          _words[n]?.$1 ?? n,
          _words[n]?.$2 ?? 'A high-risk permission.',
          severe: _severe.contains(n),
        ),
    ];
    list.sort((a, b) => (b.severe ? 1 : 0).compareTo(a.severe ? 1 : 0));
    return list;
  }

  /// One line when nothing risky was asked for.
  static String noCapabilitiesLine(Map<String, dynamic> report) {
    final total = totalPermissions(report);
    return total == 0
        ? 'It does not ask for any special access to your phone.'
        : 'It asks for $total permissions, none of them the kind that '
              'banking trojans misuse.';
  }

  /// The reasons behind the score. Permission findings are left out: they are
  /// spelled out, in plain words, under what the app could do.
  static List<String> reasons(Map<String, dynamic> report) {
    final risk = report['risk'] as Map<String, dynamic>? ?? {};
    final all =
        (risk['details'] as List<dynamic>?)?.map((e) => '$e').toList() ?? [];
    final risky = riskyPermissions(report);
    final kept = [
      for (final r in all)
        if (!risky.any(r.contains)) r,
    ];
    if (kept.isEmpty && all.isNotEmpty) {
      kept.add(
        'It asks for powers that harmful apps misuse. They are listed below.',
      );
    }
    return kept;
  }

  /// The four checks: malware patterns, antivirus engines, web addresses and
  /// who made the app.
  static List<ApkCheck> checks(Map<String, dynamic> report) {
    final risk = report['risk'] as Map<String, dynamic>? ?? {};
    final breakdown =
        (risk['breakdown'] as List<dynamic>?)?.cast<Map<String, dynamic>>() ??
        [];
    final androguard = report['androguard'] as Map<String, dynamic>? ?? {};
    final hasCertificate =
        ((androguard['certificates'] as List<dynamic>?) ?? const []).isNotEmpty;
    final yara = report['yara'] as Map<String, dynamic>? ?? {};
    final yaraMatches =
        (yara['matches'] as List<dynamic>?)?.map((e) => '$e').toList() ?? [];
    final osint = report['osint'] as Map<String, dynamic>? ?? {};
    final vt = osint['virustotal'] as Map<String, dynamic>? ?? {};
    final sb = osint['safe_browsing'] as Map<String, dynamic>? ?? {};
    final unsigned = breakdown.any(
      (b) => '${b['factor']}'.toLowerCase().startsWith('not signed'),
    );

    final ApkCheck signatures = yaraMatches.isEmpty
        ? const ApkCheck(
            CheckState.clear,
            'Known malware patterns',
            'None found in the app.',
          )
        : ApkCheck(
            CheckState.bad,
            'Known malware patterns',
            'Matched ${yaraMatches.length}: ${yaraMatches.join(', ')}.',
          );

    final vtChecked = vt['checked'] as bool? ?? false;
    final vtBad = (vt['malicious'] as num?)?.toInt() ?? 0;
    final vtWarn = (vt['suspicious'] as num?)?.toInt() ?? 0;
    const vtTitle = 'Antivirus engines (VirusTotal)';
    final ApkCheck virusTotal = !vtChecked
        ? const ApkCheck(
            CheckState.skipped,
            vtTitle,
            'Not checked this time. This needs ScamShield’s server.',
          )
        : vtBad > 0
        ? ApkCheck(
            CheckState.bad,
            vtTitle,
            '$vtBad antivirus ${vtBad == 1 ? 'engine flags' : 'engines flag'} '
            'this app as malware.',
          )
        : vtWarn > 0
        ? ApkCheck(
            CheckState.warn,
            vtTitle,
            '$vtWarn ${vtWarn == 1 ? 'engine finds' : 'engines find'} it '
            'suspicious.',
          )
        : const ApkCheck(CheckState.clear, vtTitle, 'No engine flagged it.');

    final results =
        (sb['results'] as List<dynamic>?)?.cast<Map<String, dynamic>>() ?? [];
    final flagged = results.where((r) => r['malicious'] == true).toList();
    const webTitle = 'Web addresses inside the app';
    final ApkCheck web = !(sb['checked'] as bool? ?? false)
        ? ApkCheck(
            CheckState.skipped,
            webTitle,
            (sb['note'] as String?) ??
                ((sb['urls_found'] as num? ?? results.length) == 0
                    ? 'The app contains no web addresses to check.'
                    : 'Not checked this time. This needs ScamShield’s server.'),
          )
        : flagged.isNotEmpty
        ? ApkCheck(
            CheckState.bad,
            webTitle,
            '${flagged.length} flagged by Google as dangerous.',
            extra: [for (final r in flagged.take(5)) '${r['url']}'],
          )
        : ApkCheck(
            CheckState.clear,
            webTitle,
            results.isEmpty
                ? 'The app contains no web addresses.'
                : 'Google flagged none of the ${results.length} it contains.',
          );

    final ApkCheck signed = unsigned
        ? const ApkCheck(
            CheckState.warn,
            'Who made it',
            'The app is not signed by its maker, so you cannot tell who built it.',
          )
        : hasCertificate
        ? const ApkCheck(
            CheckState.clear,
            'Who made it',
            'The app carries its maker’s signature.',
          )
        : const ApkCheck(
            CheckState.skipped,
            'Who made it',
            'The signature could not be read.',
          );

    return [signatures, virusTotal, web, signed];
  }
}
