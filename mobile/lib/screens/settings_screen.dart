import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:http/http.dart' as http;

import '../services/consent_service.dart';
import '../services/trip_service.dart';
import '../widgets/bottom_nav_bar.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with WidgetsBindingObserver {
  // Palette
  static const Color _bgGray = Color(0xFFF2F7FA);
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _neutralGray = Color(0xFF333446);
  static const Color _subtleGray = Color(0xFF666666);
  static const Color _lightGray = Color(0xFFDDDDDD);

  bool _allowBackground = false;
  bool _allowNotifications = false;
  bool _allowGPS = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this); // 👈 listen for lifecycle changes
    _initializeToggles();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this); // cleanup
    super.dispose();
  }

  /// Called when app goes foreground/background
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // 👈 refresh when user comes back from system settings
      _initializeToggles();
    }
  }

  Future<void> _initializeToggles() async {
    final storedBg = await ConsentService.getBackgroundConsent();
    final storedNotif = await ConsentService.getNotificationConsent();
    final storedGPS = await ConsentService.getLocationConsent();

    final osBg = (await Permission.ignoreBatteryOptimizations.status).isGranted;
    final osNotif = (await Permission.notification.status).isGranted;
    final osGPS = (await Permission.locationWhenInUse.status).isGranted;

    setState(() {
      _allowBackground = storedBg && osBg;
      _allowNotifications = storedNotif && osNotif;
      _allowGPS = storedGPS && osGPS;
    });
  }

  Future<void> _onToggle({required String key, required bool newValue}) async {
    Permission perm;
    switch (key) {
      case 'background':
        perm = Permission.ignoreBatteryOptimizations;
        break;
      case 'notifications':
        perm = Permission.notification;
        break;
      case 'gps':
        perm = Permission.locationWhenInUse;
        break;
      default:
        return;
    }

    var status = await perm.status;
    if (newValue && !status.isGranted) {
      status = await perm.request();
    }

    if (!newValue && status.isGranted) {
      // 👇 user trying to turn off → must guide to system settings
      await showDialog(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text("Permission Change"),
          content: Text(
            "To turn off ${key == 'gps' ? 'Location' : key.capitalize()}, please disable it from system settings.",
          ),
          actions: [
            TextButton(
              onPressed: () {
                openAppSettings();
                Navigator.of(context).pop();
              },
              child: const Text("Open Settings"),
            ),
          ],
        ),
      );
    }

    final granted = (await perm.status).isGranted;
    setState(() {
      if (key == 'background') _allowBackground = granted;
      if (key == 'notifications') _allowNotifications = granted;
      if (key == 'gps') _allowGPS = granted;
    });

    switch (key) {
      case 'background':
        await ConsentService.setBackgroundConsent(granted);
        break;
      case 'notifications':
        await ConsentService.setNotificationConsent(granted);
        break;
      case 'gps':
        await ConsentService.setLocationConsent(granted);
        break;
    }
    await ConsentService.setConsentGiven(true);
  }

  Future<void> _logout() async {
    await TripService.instance.stop();
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    final secure = const FlutterSecureStorage();
    await secure.deleteAll();
    await ConsentService.resetConsent();
    if (!mounted) return;
    Navigator.pushNamedAndRemoveUntil(context, '/login', (_) => false);
  }

  Future<void> _deleteAccount() async {
    final controller = TextEditingController();
    final password = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Delete account?"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              "This permanently removes your account, trips and companions.",
            ),
            TextField(
              controller: controller,
              obscureText: true,
              decoration: const InputDecoration(labelText: "Password"),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text("Cancel"),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text),
            child: const Text("Delete"),
          ),
        ],
      ),
    );
    if (password == null || password.isEmpty) return;

    String message = "Could not delete the account. Please try again.";
    try {
      final token = await ConsentService.readAuthToken();
      final res = await http.delete(
        Uri.parse(
          'https://sanchara-api1.sreecharandesu.in/api/auth/account',
        ),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({'password': password}),
      );
      if (res.statusCode == 200) {
        await _logout();
        return;
      }
      if (res.statusCode == 403) message = "Incorrect password.";
    } catch (e) {
      debugPrint("Account deletion failed: $e");
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _buildRecordingSwitch() {
    return FutureBuilder<bool>(
      future: ConsentService.isRecordingPaused(),
      builder: (context, snapshot) => SwitchListTile(
        title: const Text("Record my trips"),
        subtitle: const Text("Turn off to stop sending location"),
        value: !(snapshot.data ?? false),
        onChanged: (record) async {
          await ConsentService.setRecordingPaused(!record);
          if (mounted) setState(() {});
        },
      ),
    );
  }

  Widget _buildSwitchTile({
    required IconData icon,
    required String keyName,
    required String title,
    required bool value,
  }) {
    return SwitchListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      secondary: Icon(icon, color: _subtleGray),
      title: Text(
        title,
        style: TextStyle(color: _neutralGray, fontWeight: FontWeight.w600),
      ),
      value: value,
      activeColor: _neutralGray,
      inactiveTrackColor: _lightGray,
      onChanged: (v) => _onToggle(key: keyName, newValue: v),
    );
  }

  Widget _buildCard({required Widget child}) {
    return Card(
      color: _white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: _lightGray, width: 1),
      ),
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: child,
    );
  }

  Widget _buildAccountSettings() {
    return _buildCard(
      child: ExpansionTile(
        leading: const Icon(Icons.person, color: _subtleGray),
        title: Text(
          "Account Settings",
          style: TextStyle(color: _neutralGray, fontWeight: FontWeight.w600),
        ),
        children: [
          ListTile(
            leading: const Icon(Icons.logout, color: _subtleGray),
            title: const Text("Logout"),
            onTap: _logout,
          ),
          ListTile(
            leading: const Icon(Icons.delete_forever, color: _subtleGray),
            title: const Text("Delete Account"),
            onTap: _deleteAccount,
          ),
        ],
      ),
    );
  }

  Widget _buildHelpContact() {
    return _buildCard(
      child: ListTile(
        leading: const Icon(Icons.help_outline, color: _subtleGray),
        title: const Text("Help & Contact"),
        onTap: () {
          // TODO: Navigate to help/contact screen
        },
      ),
    );
  }

  Widget _buildAboutUs() {
    return _buildCard(
      child: ListTile(
        leading: const Icon(Icons.info_outline, color: _subtleGray),
        title: const Text("About Us"),
        onTap: () {
          // TODO: Navigate to About screen
        },
      ),
    );
  }

  Widget _buildPermissions() {
    return _buildCard(
      child: ExpansionTile(
        leading: const Icon(Icons.lock, color: _subtleGray),
        title: Text(
          "Permissions",
          style: TextStyle(color: _neutralGray, fontWeight: FontWeight.w600),
        ),
        children: [
          _buildSwitchTile(
            icon: Icons.run_circle_outlined,
            keyName: 'background',
            title: 'Background Running',
            value: _allowBackground,
          ),
          _buildSwitchTile(
            icon: Icons.notifications,
            keyName: 'notifications',
            title: 'Notifications',
            value: _allowNotifications,
          ),
          _buildSwitchTile(
            icon: Icons.gps_fixed,
            keyName: 'gps',
            title: 'GPS Location',
            value: _allowGPS,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgGray,
      appBar: AppBar(
        title: const Text(
          "Settings",
          style: TextStyle(
            color: Color(0xFF333446),
            fontWeight: FontWeight.w600,
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: _neutralGray),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: ListView(
          children: [
            _buildPermissions(),
            _buildCard(child: _buildRecordingSwitch()),
            _buildAccountSettings(),
            _buildHelpContact(),
            _buildAboutUs(),
            const SizedBox(height: 20),
            Center(
              child: Text(
                "App version 1.0.0",
                style: TextStyle(color: _subtleGray, fontSize: 12),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: BottomNavBar(
        currentIndex: 3,
        onTap: (index) {
          const routes = [
            '/dashboard',
            '/tripHistory',
            '/companions',
            '/settings',
          ];
          Navigator.pushNamed(context, routes[index]);
        },
      ),
    );
  }
}

extension StringCapitalization on String {
  String capitalize() {
    if (isEmpty) return this;
    return this[0].toUpperCase() + substring(1);
  }
}
