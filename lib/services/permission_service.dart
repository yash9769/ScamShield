// lib/services/permission_service.dart
// Centralized service for requesting permissions once and persisting consent.

import 'package:flutter/foundation.dart' show kIsWeb;
import 'dart:io' if (dart.library.html) 'dart:html';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'sms_screening_service.dart';

class PermissionService {
  static const String _permissionsGrantedKey =
      'scamshield_all_permissions_granted';

  /// Check if permissions have already been requested & granted once.
  static Future<bool> hasGrantedPermissions() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_permissionsGrantedKey) ?? false;
  }

  /// Request all essential app permissions once.
  static Future<bool> requestAllPermissionsOnce() async {
    // Web doesn't need these mobile permissions
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_permissionsGrantedKey, true);
      return true;
    }
    
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_permissionsGrantedKey) == true) {
      return true;
    }

    try {
      if (Platform.isAndroid) {
        final statuses = await [
          Permission.storage,
          Permission.photos,
          Permission.notification,
        ].request();

        final isGranted = statuses.values.any(
          (s) => s.isGranted || s.isLimited,
        );
        if (isGranted) {
          await prefs.setBool(_permissionsGrantedKey, true);
        }
        return isGranted;
      } else if (Platform.isIOS) {
        final statuses = await [
          Permission.photos,
          Permission.notification,
        ].request();

        final isGranted = statuses.values.any(
          (s) => s.isGranted || s.isLimited,
        );
        if (isGranted) {
          await prefs.setBool(_permissionsGrantedKey, true);
        }
        return isGranted;
      }
    } catch (_) {}

    await prefs.setBool(_permissionsGrantedKey, true);
    return true;
  }

  /// True when the first-launch SMS request was refused; the home screen then
  /// shows the how-to-allow guide once and clears it.
  static bool smsNeedsGuide = false;

  static const String _smsAskedKey = 'scamshield_sms_permission_asked';

  /// Asks, once, for what automatic SMS checking needs, so the person sets
  /// everything up at the start instead of hunting through Settings later:
  /// notifications (to show the alert) and the SMS-received permission.
  /// If SMS is granted, automatic checking is switched on. Declining is fine:
  /// the app works without it and the switch stays in Profile.
  static Future<void> requestSmsSetupOnce() async {
    if (kIsWeb) return;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_smsAskedKey) == true) return;
    try {
      if (!Platform.isAndroid) return;
      await prefs.setBool(_smsAskedKey, true); // ask only once, even if declined
      await Permission.notification.request();
      smsNeedsGuide = !await SmsScreeningService.requestPermissionAndEnable();
    } catch (_) {}
  }
}
