// lib/services/phone_number_check.dart
//
// What can be said about a phone number from the number alone. The community
// reports (server) and the person's own history (phone) are added by the
// screen; this part needs neither and is pure so it can be tested.
//
// Nothing here ever says a number is "safe". A number nobody has reported yet
// is only that.

enum NumberKind {
  indianMobile,
  indianLandline,
  tollFree,
  telemarketer,
  international,
  shortCode,
  invalid,
}

class NumberFacts {
  const NumberFacts({
    required this.kind,
    required this.canonical,
    required this.display,
    this.warnings = const [],
  });

  final NumberKind kind;

  /// Digits only, with the Indian country code and trunk 0 removed. What the
  /// community lookup is keyed on (the server normalizes the same way).
  final String canonical;

  /// Tidy form for showing back to the person.
  final String display;

  /// Translation keys for the plain-language reasons to be careful.
  final List<String> warnings;

  bool get isValid => kind != NumberKind.invalid;

  /// A number that can be looked up in the community reports.
  bool get lookupable =>
      kind == NumberKind.indianMobile ||
      kind == NumberKind.indianLandline ||
      kind == NumberKind.tollFree ||
      kind == NumberKind.telemarketer ||
      kind == NumberKind.international;
}

class PhoneNumberCheck {
  PhoneNumberCheck._();

  static NumberFacts analyze(String input) {
    final raw = input.trim();
    if (raw.isEmpty) return _invalid(raw);

    // A sender name like "HDFCBK" or "VK-SBIINB": letters, not a number.
    if (RegExp(r'[A-Za-z]').hasMatch(raw)) {
      final clean = raw.replaceAll(RegExp(r'[^A-Za-z0-9-]'), '');
      if (clean.length >= 3 && clean.length <= 11) {
        return NumberFacts(
          kind: NumberKind.shortCode,
          canonical: clean.toUpperCase(),
          display: clean.toUpperCase(),
          warnings: const ['nc_short'],
        );
      }
      return _invalid(raw);
    }

    final hasPlus = raw.startsWith('+') || raw.startsWith('00');
    var digits = raw.replaceAll(RegExp(r'\D'), '');
    if (raw.startsWith('00')) digits = digits.substring(2);
    if (digits.isEmpty) return _invalid(raw);

    // Short codes (5 or 6 digits), e.g. a bank's SMS shortcode.
    if (!hasPlus && digits.length >= 3 && digits.length <= 6) {
      return NumberFacts(
        kind: NumberKind.shortCode,
        canonical: digits,
        display: digits,
        warnings: const ['nc_short'],
      );
    }

    // International: a "+" country code that is not 91.
    if (hasPlus && !digits.startsWith('91')) {
      if (digits.length < 8 || digits.length > 15) return _invalid(raw);
      return NumberFacts(
        kind: NumberKind.international,
        canonical: digits,
        display: '+$digits',
        warnings: const ['nc_intl'],
      );
    }

    // Strip +91 / 91 / the trunk 0.
    var local = digits;
    if (local.length == 12 && local.startsWith('91')) {
      local = local.substring(2);
    } else if (local.length == 11 && local.startsWith('0')) {
      local = local.substring(1);
    }

    if (local.startsWith('1800') || local.startsWith('1860')) {
      return NumberFacts(
        kind: NumberKind.tollFree,
        canonical: local,
        display: local,
        warnings: const ['nc_tollfree'],
      );
    }
    if (local.startsWith('140') && local.length == 10) {
      return NumberFacts(
        kind: NumberKind.telemarketer,
        canonical: local,
        display: local,
        warnings: const ['nc_tele'],
      );
    }
    if (local.length == 10 && RegExp(r'^[6-9]').hasMatch(local)) {
      return NumberFacts(
        kind: NumberKind.indianMobile,
        canonical: local,
        display: '+91 ${local.substring(0, 5)} ${local.substring(5)}',
      );
    }
    // Landline: area code + number, 8 to 10 digits after the trunk 0 is
    // removed, starting 2 to 5 (e.g. 22 1234 5678 for Mumbai).
    if (local.length >= 8 &&
        local.length <= 10 &&
        RegExp(r'^[2-5]').hasMatch(local)) {
      return NumberFacts(
        kind: NumberKind.indianLandline,
        canonical: local,
        display: local,
      );
    }
    return _invalid(raw);
  }

  static NumberFacts _invalid(String raw) =>
      NumberFacts(kind: NumberKind.invalid, canonical: '', display: raw);

  /// True when [source] (a scan record's source, e.g. "SMS from +919876543210")
  /// names this number.
  static bool sourceMatches(String? source, NumberFacts facts) {
    if (source == null || !facts.isValid) return false;
    final theirs = source.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
    final ours = facts.canonical.toUpperCase();
    if (ours.length < 5) return false;
    return theirs.endsWith(ours) || theirs.contains(ours);
  }
}
