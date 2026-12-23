import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  runApp(const QasrTrackerApp());
}

class QasrTrackerApp extends StatelessWidget {
  const QasrTrackerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'কসর ও মুকিম ট্র্যাকার',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0F766E)),
        useMaterial3: true,
      ),
      home: const TrackerHomePage(),
    );
  }
}

class TrackerHomePage extends StatefulWidget {
  const TrackerHomePage({super.key});

  @override
  State<TrackerHomePage> createState() => _TrackerHomePageState();
}

class _TrackerHomePageState extends State<TrackerHomePage> {
  double? homeLat;
  double? homeLng;
  double? currentLat;
  double? currentLng;
  double? roadDistanceKm;
  bool stayLessThan15Days = true;
  bool loading = false;
  String statusMessage = 'আগে বাড়ি (ওয়াতনে আসলি) সেট করুন';

  static const double safarThresholdKm = 77.25;

  @override
  void initState() {
    super.initState();
    _loadSavedData();
  }

  Future<void> _syncWidgetPrefs(SharedPreferences prefs, double distKm) async {
    final hasHome = homeLat != null && homeLng != null;
    final isMusafir = hasHome && distKm >= safarThresholdKm && stayLessThan15Days;
    await prefs.setString(
      'widget_status',
      !hasHome ? 'বাড়ি সেট করুন' : (isMusafir ? 'মুসাফির (কসর)' : 'মুকিম (পূর্ণ)'),
    );
    await prefs.setString(
      'widget_distance',
      hasHome ? '${distKm.toStringAsFixed(2)} কিমি' : '-- কিমি',
    );
  }

  Future<void> _loadSavedData() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      homeLat = prefs.getDouble('home_lat');
      homeLng = prefs.getDouble('home_lng');
      stayLessThan15Days = prefs.getBool('stay_less_15') ?? true;
      if (homeLat == null || homeLng == null) {
        statusMessage = 'বাড়ি সেট করা নেই — বাড়িতে থাকলে সেট করুন';
      }
    });
    if (homeLat != null && homeLng != null) {
      await _calculateDistance();
    } else {
      await _syncWidgetPrefs(prefs, 0.0);
    }
  }

  Future<bool> _ensureLocationPermission() async {
    final enabled = await Geolocator.isLocationServiceEnabled();
    if (!enabled) {
      setState(() => statusMessage = 'ফোনের Location চালু করুন');
      return false;
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      setState(() => statusMessage = 'লোকেশন পারমিশন প্রয়োজন');
      return false;
    }
    return true;
  }

  Future<void> _setHomeLocation() async {
    if (!await _ensureLocationPermission()) return;
    setState(() {
      loading = true;
      statusMessage = 'বাড়ির লোকেশন সেভ হচ্ছে...';
    });
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('home_lat', pos.latitude);
      await prefs.setDouble('home_lng', pos.longitude);
      setState(() {
        homeLat = pos.latitude;
        homeLng = pos.longitude;
        currentLat = pos.latitude;
        currentLng = pos.longitude;
        roadDistanceKm = 0.0;
        statusMessage = 'ওয়াতনে আসলি (বাড়ি) সেভ হয়েছে';
      });
      await _syncWidgetPrefs(prefs, 0.0);
    } catch (_) {
      setState(() => statusMessage = 'লোকেশন আনা যায়নি');
    } finally {
      setState(() => loading = false);
    }
  }

  Future<void> _clearHomeLocation() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('home_lat');
    await prefs.remove('home_lng');
    setState(() {
      homeLat = null;
      homeLng = null;
      roadDistanceKm = null;
      statusMessage = 'বাড়ির লোকেশন রিসেট হয়েছে';
    });
    await _syncWidgetPrefs(prefs, 0.0);
  }

  Future<void> _calculateDistance() async {
    if (homeLat == null || homeLng == null) {
      setState(() => statusMessage = 'আগে বাড়ির ঠিকানা (ওয়াতনে আসলি) সেট করুন');
      return;
    }
    if (!await _ensureLocationPermission()) return;

    setState(() {
      loading = true;
      statusMessage = 'সড়কপথের দূরত্ব হিসাব হচ্ছে...';
    });

    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
      currentLat = pos.latitude;
      currentLng = pos.longitude;

      final url = Uri.parse(
        'https://router.project-osrm.org/route/v1/driving/$homeLng,$homeLat;${pos.longitude},${pos.latitude}?overview=false',
      );
      final res = await http.get(url);
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final routes = data['routes'] as List<dynamic>?;
        if (routes != null && routes.isNotEmpty) {
          final meters = (routes[0]['distance'] as num).toDouble();
          final distKm = meters / 1000.0;
          final prefs = await SharedPreferences.getInstance();
          setState(() {
            roadDistanceKm = distKm;
            statusMessage = 'আপডেট সম্পন্ন';
          });
          await _syncWidgetPrefs(prefs, distKm);
          return;
        }
      }
      setState(() => statusMessage = 'রুট ডাটা পাওয়া যায়নি');
    } catch (_) {
      setState(() => statusMessage = 'ইন্টারনেট সংযোগ চেক করুন');
    } finally {
      setState(() => loading = false);
    }
  }

  Future<void> _toggleStayIntent(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('stay_less_15', value);
    setState(() => stayLessThan15Days = value);
    await _syncWidgetPrefs(prefs, roadDistanceKm ?? 0.0);
  }

  @override
  Widget build(BuildContext context) {
    final hasHome = homeLat != null && homeLng != null;
    final dist = roadDistanceKm ?? 0;
    final isMusafir =
        hasHome && roadDistanceKm != null && dist >= safarThresholdKm && stayLessThan15Days;
    final remaining = (78.0 - dist) > 0 ? (78.0 - dist) : 0.0;

    return Scaffold(
      appBar: AppBar(title: const Text('কসর ও মুকিম ট্র্যাকার')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: isMusafir ? const Color(0xFFFEF3C7) : const Color(0xFFDCFCE7),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  Text(
                    !hasHome
                        ? 'বাড়ি সেট করুন'
                        : (roadDistanceKm == null
                            ? 'অপেক্ষমাণ'
                            : (isMusafir ? 'মুসাফির (কসর পড়ুন)' : 'মুকিম (পূর্ণ নামাজ)')),
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    !hasHome
                        ? statusMessage
                        : (isMusafir
                            ? 'যোহর, আসর ও এশার ফরজ ২ রাকাত'
                            : 'নিয়মিত পূর্ণ নামাজ আদায় করুন'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                title: const Text('ওয়াতনে আসলি (বাড়ি)'),
                subtitle: Text(
                  hasHome
                      ? '${homeLat!.toStringAsFixed(4)}, ${homeLng!.toStringAsFixed(4)}'
                      : 'সেভ করা নেই',
                ),
                trailing: hasHome
                    ? TextButton(
                        onPressed: loading ? null : _clearHomeLocation,
                        child: const Text('রিসেট'),
                      )
                    : null,
              ),
            ),
            Card(
              child: ListTile(
                title: const Text('সড়কপথে দূরত্ব'),
                subtitle: Text(statusMessage),
                trailing: Text(
                  roadDistanceKm == null ? '--' : '${dist.toStringAsFixed(2)} কিমি',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ),
            ),
            Card(
              child: ListTile(
                title: const Text('৭৮ কিমি হতে বাকি'),
                trailing: Text(
                  roadDistanceKm == null ? '--' : '${remaining.toStringAsFixed(2)} কিমি',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ),
            ),
            if (currentLat != null && currentLng != null)
              Card(
                child: ListTile(
                  title: const Text('বর্তমান GPS কোঅর্ডিনেট'),
                  subtitle: Text(
                    '${currentLat!.toStringAsFixed(4)}, ${currentLng!.toStringAsFixed(4)}',
                  ),
                ),
              ),
            SwitchListTile(
              title: const Text('গন্তব্যে ১৫ দিনের কম থাকব'),
              value: stayLessThan15Days,
              onChanged: _toggleStayIntent,
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: loading ? null : _setHomeLocation,
                child: const Text('বর্তমান স্থানকে বাড়ি (ওয়াতনে আসলি) সেট করুন'),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: loading ? null : _calculateDistance,
                child: Text(loading ? 'হিসাব হচ্ছে...' : 'এখনকার দূরত্ব আপডেট করুন'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
