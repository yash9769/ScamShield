// test/support/isolated_db.dart
//
// Test files run in parallel processes, and the app's database is a file at a
// fixed path. One test deleting it (the right-to-erasure tests do) broke
// another file's screen mid-run: "no such table: user_preferences". Giving each
// test process its own folder removes the race.

import 'dart:io';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void useIsolatedDatabase() {
  final dir = Directory.systemTemp.createTempSync('scamshield_test_db_');
  // ignore: deprecated_member_use
  databaseFactoryFfi.setDatabasesPath(dir.path);
}
