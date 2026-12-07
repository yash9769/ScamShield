// test/data/message_corpus_test.dart
//
// The shared corpus of realistic Indian scam and genuine messages
// (server/message_corpus.json). The same file is run through the Python rules
// in server/test_message_corpus.py, so the phone and the server cannot drift.
//
// The messages were written by us from common scam patterns, not collected
// from real victims: a pass here means "no known pattern is missed", not
// "every scam is caught".

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scamshield/services/scam_detector.dart';

void main() {
  final corpus =
      json.decode(File('server/message_corpus.json').readAsStringSync())
          as Map<String, dynamic>;
  final scams = (corpus['scam'] as List).cast<String>();
  final genuine = (corpus['genuine'] as List).cast<String>();

  test('corpus is a sensible size', () {
    expect(scams.length, greaterThanOrEqualTo(40));
    expect(genuine.length, greaterThanOrEqualTo(30));
  });

  for (final m in scams) {
    test('flags scam: ${m.substring(0, m.length < 60 ? m.length : 60)}', () {
      expect(
        ScamDetector.analyze(m).classification,
        isNot(ScamClassification.safe),
      );
    });
  }

  for (final m in genuine) {
    test(
      'leaves genuine alone: ${m.substring(0, m.length < 60 ? m.length : 60)}',
      () {
        expect(ScamDetector.analyze(m).classification, ScamClassification.safe);
      },
    );
  }
}
