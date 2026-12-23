import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  runApp(const QasrTrackerApp());
}

enum AppLang { bn, en, ar }

class RegionPreset {
  final String code;
  final String labelBn;
  final String labelEn;
  final String labelAr;
  final double thresholdKm;
  final bool useMiles;

  const RegionPreset({
    required this.code,
    required this.labelBn,
    required this.labelEn,
    required this.labelAr,
    required this.thresholdKm,
    this.useMiles = false,
  });

  String label(AppLang lang) {
    switch (lang) {
      case AppLang.bn:
        return labelBn;
      case AppLang.en:
        return labelEn;
      case AppLang.ar:
        return labelAr;
    }
  }
}

const List<RegionPreset> kRegions = [
  RegionPreset(code: 'BD', labelBn: 'বাংলাদেশ', labelEn: 'Bangladesh', labelAr: 'بنغلاديش', thresholdKm: 77.25),
  RegionPreset(code: 'SA', labelBn: 'সৌদি আরব', labelEn: 'Saudi Arabia', labelAr: 'السعودية', thresholdKm: 77.25),
  RegionPreset(code: 'AE', labelBn: 'সংযুক্ত আরব আমিরাত', labelEn: 'UAE', labelAr: 'الإمارات', thresholdKm: 77.25),
  RegionPreset(code: 'GB', labelBn: 'যুক্তরাজ্য (মাইল)', labelEn: 'United Kingdom (mi)', labelAr: 'المملكة المتحدة', thresholdKm: 77.25, useMiles: true),
];

class QasrTrackerApp extends StatefulWidget {
  const QasrTrackerApp({super.key});

  @override
  State<QasrTrackerApp> createState() => _QasrTrackerAppState();
}

class _QasrTrackerAppState extends State<QasrTrackerApp> {
  AppLang _lang = AppLang.bn;

  void _changeLang(AppLang lang) {
    setState(() => _lang = lang);
  }

  @override
  Widget build(BuildContext context) {
    final isRtl = _lang == AppLang.ar;
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Qasr & Mukim',
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF4F7F6),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0B5D56),
          surface: Colors.white,
        ),
      ),
      builder: (context, child) {
        return Directionality(
          textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
          child: child!,
        );
      },
      home: TrackerHomePage(lang: _lang, onLangChanged: _changeLang),
    );
  }
}

class TrackerHomePage extends StatefulWidget {
  final AppLang lang;
  final ValueChanged<AppLang> onLangChanged;

  const TrackerHomePage({super.key, required this.lang, required this.onLangChanged});

  @override
  State<TrackerHomePage> createState() => _TrackerHomePageState();
}

class _TrackerHomePageState extends State<TrackerHomePage> {
  double? homeLat;
  double? homeLng;
  double? roadDistanceKm;
  bool stayLessThan15Days = true;
  bool loading = false;
  String regionCode = 'BD';
  String statusKey = 'need_home';

  RegionPreset get _region =>
      kRegions.firstWhere((r) => r.code == regionCode, orElse: () => kRegions.first);

  String _t(String key) {
    const map = {
      'title': {'bn': 'কসর ও মুকিম', 'en': 'Qasr & Mukim', 'ar': 'القصر والمقيم'},
      'musafir': {'bn': 'মুসাফির (কসর)', 'en': 'Musafir (Qasr)', 'ar': 'مسافر (قصر)'},
      'mukim': {'bn': 'মুকিম (পূর্ণ)', 'en': 'Mukim (Full)', 'ar': 'مقيم (إتمام)'},
      'need_home': {'bn': 'বাড়ি সেট করুন', 'en': 'Set Home First', 'ar': 'حدد الوطن الأصلي'},
      'qasr_hint': {
        'bn': 'যোহর, আসর ও এশার ফরজ ২ রাকাত',
        'en': 'Dhuhr, Asr & Isha fard: 2 rak‘ah',
        'ar': 'الظهر والعصر والعشاء فرض ركعتان',
      },
      'mukim_hint': {
        'bn': 'নিয়মিত পূর্ণ নামাজ আদায় করুন',
        'en': 'Perform regular full prayers',
        'ar': 'أدِّ الصلاة كاملة كالمعتاد',
      },
      'home': {'bn': 'ওয়াতনে আসলি', 'en': 'Watane Asli (Home)', 'ar': 'الوطن الأصلي'},
      'not_set': {'bn': 'সেভ করা নেই', 'en': 'Not set', 'ar': 'غير محدد'},
      'reset': {'bn': 'রিসেট', 'en': 'Reset', 'ar': 'إعادة'},
      'distance': {'bn': 'সড়কপথে দূরত্ব', 'en': 'Road Distance', 'ar': 'المسافة البرية'},
      'region': {'bn': 'দেশ / রিজিওন', 'en': 'Country / Region', 'ar': 'الدولة / المنطقة'},
      'under_15': {
        'bn': 'গন্তব্যে ১৫ দিনের কম থাকব',
        'en': 'Staying less than 15 days',
        'ar': 'إقامة أقل من ١٥ يوماً',
      },
      'set_home': {
        'bn': 'বর্তমান স্থানকে বাড়ি সেট করুন',
        'en': 'Set Current Location as Home',
        'ar': 'تعيين الموقع الحالي كوطن',
      },
      'update': {'bn': 'দূরত্ব আপডেট করুন', 'en': 'Update Distance', 'ar': 'تحديث المسافة'},
      'updating': {'bn': 'আপডেট হচ্ছে...', 'en': 'Updating...', 'ar': 'جاري التحديث...'},
      'loc_off': {'bn': 'Location চালু করুন', 'en': 'Enable Location', 'ar': 'فعّل الموقع'},
      'perm_denied': {'bn': 'পারমিশন প্রয়োজন', 'en': 'Permission required', 'ar': 'يلزم الإذن'},
      'net_err': {'bn': 'ইন্টারনেট চেক করুন', 'en': 'Check internet', 'ar': 'تحقق من الإنترنت'},
      'done': {'bn': 'আপডেট সম্পন্ন', 'en': 'Updated', 'ar': 'تم التحديث'},
      'km': {'bn': 'কিমি', 'en': 'km', 'en_short': 'km', 'ar': 'كم'},
      'mi': {'bn': 'মাইল', 'en': 'mi', 'ar': 'ميل'},
      'threshold_note': {
        'bn': 'হানাফী মানদণ্ড: ৭৭.২৫ কিমি',
        'en': 'Hanafi reference: 77.25 km',
        'ar': 'المرجع الحنفي: ٧٧.٢٥ كم',
      },
    };
    final entry = map[key];
    if (entry == null) return key;
    if (widget.lang == AppLang.en) return entry['en'] ?? entry['bn']!;
    if (widget.lang == AppLang.ar) return entry['ar'] ?? entry['bn']!;
    return entry['bn']!;
  }

  String _fmtDist(double km) {
    final val = _region.useMiles ? km * 0.621371 : km;
    final unit = _region.useMiles ? _t('mi') : _t('km');
    return '${val.toStringAsFixed(2)} $unit';
  }

  @override
  void initState() {
    super.initState();
    _loadSaved();
  }

  Future<void> _syncWidget(SharedPreferences prefs, double distKm) async {
    final hasHome = homeLat != null && homeLng != null;
    final isMusafir = hasHome && distKm >= _region.thresholdKm && stayLessThan15Days;
    final statusText = !hasHome ? _t('need_home') : (isMusafir ? _t('musafir') : _t('mukim'));
    final distText = hasHome ? _fmtDist(distKm) : '--';
    await prefs.setString('widget_status', statusText);
    await prefs.setString('widget_distance', distText);
  }

  Future<void> _loadSaved() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      homeLat = prefs.getDouble('home_lat');
      homeLng = prefs.getDouble('home_lng');
      stayLessThan15Days = prefs.getBool('stay_less_15') ?? true;
      regionCode = prefs.getString('region_code') ?? 'BD';
      statusKey = (homeLat == null || homeLng == null) ? 'need_home' : 'done';
    });
    if (homeLat != null && homeLng != null) {
      await _updateDistance();
    } else {
      await _syncWidget(prefs, 0);
    }
  }

  Future<bool> _ensurePerm() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      setState(() => statusKey = 'loc_off');
      return false;
    }
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
    if (p == LocationPermission.denied || p == LocationPermission.deniedForever) {
      setState(() => statusKey = 'perm_denied');
      return false;
    }
    return true;
  }

  Future<void> _setHome() async {
    if (!await _ensurePerm()) return;
    setState(() {
      loading = true;
      statusKey = 'updating';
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
        roadDistanceKm = 0;
        statusKey = 'done';
      });
      await _syncWidget(prefs, 0);
    } catch (_) {
      setState(() => statusKey = 'net_err');
    } finally {
      setState(() => loading = false);
    }
  }

  Future<void> _clearHome() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('home_lat');
    await prefs.remove('home_lng');
    setState(() {
      homeLat = null;
      homeLng = null;
      roadDistanceKm = null;
      statusKey = 'need_home';
    });
    await _syncWidget(prefs, 0);
  }

  Future<void> _updateDistance() async {
    if (homeLat == null || homeLng == null) {
      setState(() => statusKey = 'need_home');
      return;
    }
    if (!await _ensurePerm()) return;
    setState(() {
      loading = true;
      statusKey = 'updating';
    });
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
      final url = Uri.parse(
        'https://router.project-osrm.org/route/v1/driving/$homeLng,$homeLat;${pos.longitude},${pos.latitude}?overview=false',
      );
      final res = await http.get(url);
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final routes = data['routes'] as List<dynamic>?;
        if (routes != null && routes.isNotEmpty) {
          final km = (routes[0]['distance'] as num).toDouble() / 1000.0;
          final prefs = await SharedPreferences.getInstance();
          setState(() {
            roadDistanceKm = km;
            statusKey = 'done';
          });
          await _syncWidget(prefs, km);
          return;
        }
      }
      setState(() => statusKey = 'net_err');
    } catch (_) {
      setState(() => statusKey = 'net_err');
    } finally {
      setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasHome = homeLat != null && homeLng != null;
    final dist = roadDistanceKm ?? 0;
    final isMusafir =
        hasHome && roadDistanceKm != null && dist >= _region.thresholdKm && stayLessThan15Days;
    final progress = (dist / _region.thresholdKm).clamp(0.0, 1.0);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B5D56),
        foregroundColor: Colors.white,
        title: Text(_t('title'), style: const TextStyle(fontWeight: FontWeight.w600)),
        actions: [
          PopupMenuButton<AppLang>(
            icon: const Icon(Icons.translate),
            onSelected: (lang) async {
              widget.onLangChanged(lang);
              final prefs = await SharedPreferences.getInstance();
              await _syncWidget(prefs, roadDistanceKm ?? 0);
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: AppLang.bn, child: Text('বাংলা')),
              PopupMenuItem(value: AppLang.en, child: Text('English')),
              PopupMenuItem(value: AppLang.ar, child: Text('العربية')),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isMusafir
                    ? [const Color(0xFF92400E), const Color(0xFFB45309)]
                    : [const Color(0xFF0B5D56), const Color(0xFF137A70)],
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              children: [
                Text(
                  !hasHome ? _t('need_home') : (isMusafir ? _t('musafir') : _t('mukim')),
                  style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Text(
                  !hasHome ? _t(statusKey) : (isMusafir ? _t('qasr_hint') : _t('mukim_hint')),
                  style: const TextStyle(color: Color(0xFFE6F4F1), fontSize: 13),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 18),
                Text(
                  hasHome ? _fmtDist(dist) : '--',
                  style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(_t('distance'), style: const TextStyle(color: Color(0xFFCCE7E3), fontSize: 12)),
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: hasHome ? progress : 0,
                    minHeight: 7,
                    backgroundColor: Colors.white24,
                    valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _CardBox(
            child: Row(
              children: [
                const Icon(Icons.public, color: Color(0xFF0B5D56)),
                const SizedBox(width: 12),
                Expanded(child: Text(_t('region'))),
                DropdownButton<String>(
                  value: regionCode,
                  underline: const SizedBox.shrink(),
                  items: kRegions
                      .map((r) => DropdownMenuItem(value: r.code, child: Text(r.label(widget.lang))))
                      .toList(),
                  onChanged: (val) async {
                    if (val == null) return;
                    final prefs = await SharedPreferences.getInstance();
                    await prefs.setString('region_code', val);
                    setState(() => regionCode = val);
                    await _syncWidget(prefs, roadDistanceKm ?? 0);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          _CardBox(
            child: Row(
              children: [
                const Icon(Icons.home_outlined, color: Color(0xFF0B5D56)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_t('home'), style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text(
                        hasHome
                            ? '${homeLat!.toStringAsFixed(4)}, ${homeLng!.toStringAsFixed(4)}'
                            : _t('not_set'),
                        style: const TextStyle(fontSize: 12, color: Colors.black54),
                      ),
                    ],
                  ),
                ),
                if (hasHome)
                  TextButton(onPressed: loading ? null : _clearHome, child: Text(_t('reset'))),
              ],
            ),
          ),
          const SizedBox(height: 10),
          _CardBox(
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(_t('under_15')),
              value: stayLessThan15Days,
              onChanged: (v) async {
                final prefs = await SharedPreferences.getInstance();
                await prefs.setBool('stay_less_15', v);
                setState(() => stayLessThan15Days = v);
                await _syncWidget(prefs, roadDistanceKm ?? 0);
              },
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: loading ? null : _setHome,
            icon: const Icon(Icons.my_location),
            label: Text(_t('set_home')),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: loading ? null : _updateDistance,
            icon: const Icon(Icons.sync),
            label: Text(loading ? _t('updating') : _t('update')),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF0B5D56),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '${_t('threshold_note')}  •  ${_t(statusKey)}',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: Colors.black54),
          ),
        ],
      ),
    );
  }
}

class _CardBox extends StatelessWidget {
  final Widget child;
  const _CardBox({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8E6)),
      ),
      child: child,
    );
  }
}
