import 'scam_lexicon.dart';

/// Multilingual scam rules (English, Hindi, Marathi, Hinglish) driven by the
/// generated [kLexiconConcepts] / [kLexiconRules]. The server applies the same
/// spec from server/scam_lexicon.json (see tool/gen_lexicon.py).
class LexiconRules {
  LexiconRules._();

  static bool _isAscii(String s) => s.codeUnits.every((c) => c < 128);

  /// Each stem becomes either a RegExp or a plain-substring marker (String).
  static final Map<String, List<Object>> _compiled = {
    for (final e in kLexiconConcepts.entries)
      e.key: [
        for (final stem in e.value)
          if (stem.startsWith('re:'))
            RegExp(stem.substring(3))
          else if (_isAscii(stem))
            RegExp(
              '(?<![a-z0-9])${RegExp.escape(stem.endsWith(r'$') ? stem.substring(0, stem.length - 1) : stem)}${stem.endsWith(r'$') ? '(?![a-z0-9])' : ''}',
            )
          else
            stem,
      ],
  };

  static Set<String> concepts(String lower) {
    final found = <String>{};
    _compiled.forEach((name, pats) {
      for (final p in pats) {
        final hit = p is String ? lower.contains(p) : (p as RegExp).hasMatch(lower);
        if (hit) {
          found.add(name);
          break;
        }
      }
    });
    return found;
  }

  /// Rules whose conditions hold for [c].
  static List<Map<String, dynamic>> fired(Set<String> c) {
    final out = <Map<String, dynamic>>[];
    for (final r in kLexiconRules) {
      final all = (r['all'] as List).cast<String>();
      final any = (r['any'] as List).cast<String>();
      final none = (r['none'] as List).cast<String>();
      if (!all.every(c.contains)) continue;
      if (any.isNotEmpty && !any.any(c.contains)) continue;
      if (none.any(c.contains)) continue;
      if (r['needs_link'] == true && !c.contains('LINK')) continue;
      out.add(r);
    }
    return out;
  }

  /// Score ceiling for warnings, maintenance notices and delivered codes.
  static int? capFor(Set<String> c, {required bool hasLink, required bool anyRule}) {
    for (final cap in kLexiconCaps) {
      final all = (cap['all'] as List).cast<String>();
      final none = ((cap['none'] ?? const []) as List).cast<String>();
      if (!all.every(c.contains)) continue;
      if (none.any(c.contains)) continue;
      if (cap['unless_link'] == true && hasLink) continue;
      if (cap['unless_rule'] == true && anyRule) continue;
      return cap['max'] as int;
    }
    return null;
  }

  static List<Map<String, dynamic>> boosts(Set<String> c) => [
        for (final b in kLexiconBoosts)
          if ((b['all'] as List).cast<String>().every(c.contains) &&
              ((b['any'] as List).isEmpty ||
                  (b['any'] as List).cast<String>().any(c.contains)))
            b,
      ];
}
