// lib/services/outbox.dart
//
// A small on-device queue for things that must reach the server eventually
// (wrong-answer reports, error reports) but must never make the app wait,
// fail loudly or lose them because the server was asleep or the phone offline.

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Outbox {
  Outbox(this.key, {this.maxItems = 30});

  final String key;
  final int maxItems;

  /// Adds an item, dropping the oldest when full.
  Future<void> add(Map<String, dynamic> item) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final queue = [
        ...(prefs.getStringList(key) ?? const <String>[]),
        jsonEncode(item),
      ];
      await prefs.setStringList(
        key,
        queue.length > maxItems
            ? queue.sublist(queue.length - maxItems)
            : queue,
      );
    } catch (e) {
      debugPrint('Outbox($key).add failed: $e');
    }
  }

  Future<int> get length async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return (prefs.getStringList(key) ?? const <String>[]).length;
    } catch (_) {
      return 0;
    }
  }

  /// Sends queued items in order with [send]; stops at the first failure and
  /// keeps it and everything after it. Safe to call often.
  Future<void> flush(Future<bool> Function(Map<String, dynamic>) send) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final queue = prefs.getStringList(key) ?? const <String>[];
      if (queue.isEmpty) return;
      var firstUnsent = queue.length;
      for (var i = 0; i < queue.length; i++) {
        Map<String, dynamic> item;
        try {
          item = Map<String, dynamic>.from(jsonDecode(queue[i]) as Map);
        } catch (_) {
          continue; // unreadable: drop it
        }
        if (!await send(item)) {
          firstUnsent = i;
          break;
        }
      }
      await prefs.setStringList(key, queue.sublist(firstUnsent));
    } catch (e) {
      debugPrint('Outbox($key).flush failed: $e');
    }
  }
}
