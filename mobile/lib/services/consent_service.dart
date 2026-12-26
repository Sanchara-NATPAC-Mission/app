import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter/foundation.dart';

class ConsentService {
  static const _keyBackground = 'allowBackground';
  static const _keyNotifications = 'allowNotifications';
  static const _keyLocation = 'allowGPS';
  static const _keyGivenConsent = 'hasGivenConsent';
  static const _keyDeviceId = 'deviceId';
  static const _keyAuthToken = 'authToken';
  static const _keyRecordingPaused = 'tripRecordingPaused';
  static const _secureStorage = FlutterSecureStorage();

  /// The session token, kept in the platform keystore. A token saved in
  /// shared preferences by an older build is moved over on first read.
  static Future<String?> readAuthToken() async {
    final stored = await _secureStorage.read(key: _keyAuthToken);
    final prefs = await SharedPreferences.getInstance();
    final legacy = prefs.getString(_keyAuthToken);
    if (legacy == null) return stored;
    if (stored == null) {
      await _secureStorage.write(key: _keyAuthToken, value: legacy);
    }
    await prefs.remove(_keyAuthToken);
    return stored ?? legacy;
  }

  static Future<bool> isRecordingPaused() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload(); // the setting may have changed in another isolate
    return prefs.getBool(_keyRecordingPaused) ?? false;
  }

  static Future<void> setRecordingPaused(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyRecordingPaused, value);
  }

  /// Location leaves the device only with consent and while recording is on.
  static Future<bool> canUploadLocation() async {
    if (await isRecordingPaused()) return false;
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyGivenConsent) ?? false;
  }

  // ——————————————————————
  // Persisted Setters
  // ——————————————————————
  static Future<void> setBackgroundConsent(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyBackground, value);
    debugPrint("✅ Background consent set: $value");
  }

  static Future<void> setNotificationConsent(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyNotifications, value);
    debugPrint("✅ Notification consent set: $value");
  }

  static Future<void> setLocationConsent(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyLocation, value);
    debugPrint("✅ Location consent set: $value");
  }

  static Future<void> setConsentGiven(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyGivenConsent, value);
    debugPrint("✅ Consent given flag set: $value");
  }

  static Future<void> setDeviceId(String id) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyDeviceId, id);
    debugPrint("✅ Device ID stored: $id");
  }

  static Future<void> setAuthToken(String token) async {
    await _secureStorage.write(key: _keyAuthToken, value: token);
    debugPrint("✅ Auth token stored");
  }

  // ——————————————————————
  // Persisted Getters
  // ——————————————————————
  static Future<bool> getBackgroundConsent() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getBool(_keyBackground) ?? false;
    debugPrint("🔍 Background consent: $value");
    return value;
  }

  static Future<bool> getNotificationConsent() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getBool(_keyNotifications) ?? false;
    debugPrint("🔍 Notification consent: $value");
    return value;
  }

  static Future<bool> getLocationConsent() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getBool(_keyLocation) ?? false;
    debugPrint("🔍 Location consent: $value");
    return value;
  }

  static Future<bool> hasGivenConsent() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getBool(_keyGivenConsent) ?? false;
    debugPrint("🔍 Consent given: $value");
    return value;
  }

  static Future<String> getDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getString(_keyDeviceId) ?? 'unknown';
    debugPrint("🔍 Device ID: $id");
    return id;
  }

  static Future<String> getAuthToken() async {
    final token = await readAuthToken();
    debugPrint(
      "🔍 getAuthToken: ${token != null && token.isNotEmpty ? 'Token found' : 'Token missing'}",
    );
    if (token == null || token.isEmpty) {
      throw Exception('Auth token not found');
    }
    return token;
  }

  static Future<bool> hasAuthToken() async {
    final token = await readAuthToken();
    final hasToken = token != null && token.isNotEmpty;
    debugPrint("🔍 hasAuthToken: $hasToken");
    return hasToken;
  }

  static Future<Map<String, bool>> getConsentStatus() async {
    final prefs = await SharedPreferences.getInstance();
    final status = {
      'background': prefs.getBool(_keyBackground) ?? false,
      'notifications': prefs.getBool(_keyNotifications) ?? false,
      'location': prefs.getBool(_keyLocation) ?? false,
      'consentGiven': prefs.getBool(_keyGivenConsent) ?? false,
    };
    debugPrint("📝 Consent Summary:");
    status.forEach((key, value) {
      debugPrint("   $key: $value");
    });
    return status;
  }

  // ——————————————————————
  // OS Permission Requests
  // ——————————————————————
  static Future<PermissionStatus> requestBackgroundPermission() async {
    debugPrint("🔍 Requesting background permission...");
    final result = await Permission.ignoreBatteryOptimizations.request();
    debugPrint("🔍 Background permission result: $result");
    return result;
  }

  static Future<PermissionStatus> requestNotificationPermission() async {
    debugPrint("🔍 Requesting notification permission...");
    final result = await Permission.notification.request();
    debugPrint("🔍 Notification permission result: $result");
    return result;
  }

  static Future<PermissionStatus> requestLocationPermission() async {
    debugPrint("🔍 Requesting location permission...");
    final result = await Permission.locationAlways.request();
    debugPrint("🔍 Location permission result: $result");
    return result;
  }

  static Future<bool> requestLocationWithGPSCheck() async {
    debugPrint("🔍 Requesting location permission with GPS check...");
    final status = await requestLocationPermission();
    if (!status.isGranted) {
      debugPrint("❌ Location permission not granted");
      return false;
    }

    bool gpsEnabled = await Geolocator.isLocationServiceEnabled();
    if (!gpsEnabled) {
      debugPrint("❌ GPS not enabled. Opening settings...");
      await Geolocator.openLocationSettings();
      await Future.delayed(const Duration(seconds: 2));
      gpsEnabled = await Geolocator.isLocationServiceEnabled();
    }

    debugPrint("🔍 GPS enabled: $gpsEnabled");
    return gpsEnabled;
  }

  static Future<Map<String, PermissionStatus>> requestAllPermissions({
    required bool background,
    required bool notifications,
    required bool location,
  }) async {
    debugPrint("🔍 Starting permission requests:");
    debugPrint("   Background: $background");
    debugPrint("   Notifications: $notifications");
    debugPrint("   Location: $location");

    await setBackgroundConsent(background);
    await setNotificationConsent(notifications);
    await setLocationConsent(location);
    await setConsentGiven(true);

    final results = <String, PermissionStatus>{};

    if (background) {
      final result = await requestBackgroundPermission();
      results['background'] = result;
    }
    if (notifications) {
      final result = await requestNotificationPermission();
      results['notifications'] = result;
    }
    if (location) {
      final granted = await requestLocationWithGPSCheck();
      final result = granted
          ? PermissionStatus.granted
          : PermissionStatus.denied;
      results['location'] = result;
    }

    debugPrint("🔍 Permission results:");
    results.forEach((key, value) {
      debugPrint("   $key: $value");
    });

    return results;
  }

  static Future<bool> isFullyReady() async {
    final locGranted = await Permission.locationAlways.isGranted;
    final gpsOn = await Geolocator.isLocationServiceEnabled();
    final consent = await hasGivenConsent();
    final ready = locGranted && gpsOn && consent;
    debugPrint(
      "🔍 isFullyReady: $ready (location=$locGranted, gps=$gpsOn, consent=$consent)",
    );
    return ready;
  }

  static Future<void> resetConsent() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyBackground);
    await prefs.remove(_keyNotifications);
    await prefs.remove(_keyLocation);
    await prefs.remove(_keyGivenConsent);
    await prefs.remove(_keyDeviceId);
    await prefs.remove(_keyAuthToken);
    await _secureStorage.delete(key: _keyAuthToken);
    debugPrint("🔄 Consent and token data reset");
  }
}
