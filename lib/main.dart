import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  runApp(const QasrTrackerApp());
}

enum AppLang { bn, en, ar }

enum MosqueThemeId { emerald, sandstone, midnight }

class MosqueThemeSpec {
  final MosqueThemeId id;
  final String key;
  final String bn;
  final String en;
  final String ar;
  final Color primary;
  final Color secondary;
  final Color accent;
  final Color textSub;

  const MosqueThemeSpec({
    required this.id,
    required this.key,
    required this.bn,
    required this.en,
    required this.ar,
    required this.primary,
    required this.secondary,
    required this.accent,
    required this.textSub,
  });

  String label(AppLang lang) {
    switch (lang) {
      case AppLang.bn:
        return bn;
      case AppLang.en:
        return en;
      case AppLang.ar:
        return ar;
    }
  }
}

const List<MosqueThemeSpec> kThemes = [
  MosqueThemeSpec(
    id: MosqueThemeId.emerald,
    key: 'emerald',
    bn: 'এমারেল্ড গম্বুজ',
    en: 'Emerald Dome',
    ar: 'قبة زمردية',
    primary: Color(0xFF0B5D56),
    secondary: Color(0xFF137A70),
    accent: Color(0xFFA7F3D0),
    textSub: Color(0xFFE6F4F1),
  ),
  MosqueThemeSpec(
    id: MosqueThemeId.sandstone,
    key: 'sandstone',
    bn: 'স্যান্ডস্টোন মেহরাব',
    en: 'Sandstone Mihrab',
    ar: 'محراب رملي',
    primary: Color(0xFF7C4A21),
    secondary: Color(0xFFB45309),
    accent: Color(0xFFFDE68A),
    textSub: Color(0xFFFEF3C7),
  ),
  MosqueThemeSpec(
    id: MosqueThemeId.midnight,
    key: 'midnight',
    bn: 'মিডনাইট স্থাপত্য',
    en: 'Midnight Mashrabiya',
    ar: 'مشربية ليلية',
    primary: Color(0xFF0F2942),
    secondary: Color(0xFF1E4D6B),
    accent: Color(0xFF93C5FD),
    textSub: Color(0xFFDBEAFE),
  ),
];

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
  MosqueThemeId _themeId = MosqueThemeId.emerald;

  MosqueThemeSpec get _spec =>
      kThemes.firstWhere((t) => t.id == _themeId, orElse: () => kThemes.first);

  @override
  Widget build(BuildContext context) {
    final isRtl = _lang == AppLang.ar;
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'কসর ও মুকিম',
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF4F7F6),
        colorScheme: ColorScheme.fromSeed(
          seedColor: _spec.primary,
          surface: Colors.white,
        ),
      ),
      builder: (context, child) {
        return Directionality(
          textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
          child: child!,
        );
      },
      home: TrackerHomePage(
        lang: _lang,
        themeId: _themeId,
        onLangChanged: (lang) => setState(() => _lang = lang),
        onThemeChanged: (id) => setState(() => _themeId = id),
      ),
    );
  }
}

class TrackerHomePage extends StatefulWidget {
  final AppLang lang;
  final MosqueThemeId themeId;
  final ValueChanged<AppLang> onLangChanged;
  final ValueChanged<MosqueThemeId> onThemeChanged;

  const TrackerHomePage({
    super.key,
    required this.lang,
    required this.themeId,
    required this.onLangChanged,
    required this.onThemeChanged,
  });

  @override
  State<TrackerHomePage> createState() => _TrackerHomePageState();
}

class _TrackerHomePageState extends State<TrackerHomePage> {
  double? homeLat;
  double? homeLng;
  String? homeLabel;
  double? roadDistanceKm;
  bool stayLessThan15Days = true;
  bool loading = false;
  String regionCode = 'BD';
  String statusKey = 'need_home';

  MosqueThemeSpec get _theme =>
      kThemes.firstWhere((t) => t.id == widget.themeId, orElse: () => kThemes.first);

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
      'region': {'bn': 'দেশ / রিজিওন', 'en': 'Region', 'ar': 'المنطقة'},
      'theme': {'bn': 'ইসলামিক থিম', 'en': 'Islamic Theme', 'ar': 'السمة الإسلامية'},
      'under_15': {
        'bn': 'গন্তব্যে ১৫ দিনের কম থাকব',
        'en': 'Staying less than 15 days',
        'ar': 'إقامة أقل من ١٥ يوماً',
      },
      'set_home_gps': {
        'bn': 'বর্তমান স্থানকে বাড়ি সেট করুন',
        'en': 'Set Current Location as Home',
        'ar': 'تعيين الموقع الحالي كوطن',
      },
      'paste_maps': {
        'bn': 'Google Maps লিংক/কপি থেকে বাড়ি সেট করুন',
        'en': 'Set Home from Copied Maps Link',
        'ar': 'تعيين الوطن من رابط خرائط منسوخ',
      },
      'maps_guide': {
        'bn': 'Google Maps-এ পিন ধরে Share বা কোঅর্ডিনেট কপি করুন, তারপর এই বাটনে চাপুন।',
        'en': 'Pin in Google Maps, share or copy coordinates, then tap here.',
        'ar': 'حدّد الموقع في خرائط جوجل وانسخ الرابط أو الإحداثيات ثم اضغط هنا.',
      },
      'bad_link': {
        'bn': 'ক্লিপবোর্ডে lat,lng লিংক পাওয়া যায়নি',
        'en': 'No valid lat,lng found in clipboard',
        'ar': 'لم يتم العثور على إحداثيات صالحة',
      },
      'update': {'bn': 'দূরত্ব আপডেট করুন', 'en': 'Update Distance', 'ar': 'تحديث المسافة'},
      'updating': {'bn': 'আপডেট হচ্ছে...', 'en': 'Updating...', 'ar': 'جاري التحديث...'},
      'loc_off': {'bn': 'Location চালু করুন', 'en': 'Enable Location', 'ar': 'فعّل الموقع'},
      'perm_denied': {'bn': 'পারমিশন প্রয়োজন', 'en': 'Permission required', 'ar': 'يلزم الإذن'},
      'net_err': {'bn': 'ইন্টারনেট চেক করুন', 'en': 'Check internet', 'ar': 'تحقق من الإنترنت'},
      'done': {'bn': 'আপডেট সম্পন্ন', 'en': 'Updated', 'ar': 'تم التحديث'},
      'km': {'bn': 'কিমি', 'en': 'km', 'ar': 'كم'},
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
    await prefs.setString(
      'widget_status',
      !hasHome ? _t('need_home') : (isMusafir ? _t('musafir') : _t('mukim')),
    );
    await prefs.setString('widget_distance', hasHome ? _fmtDist(distKm) : '--');
    await prefs.setString('widget_theme', _theme.key);
  }

  Future<void> _loadSaved() async {
    final prefs = await SharedPreferences.getInstance();
    final savedTheme = prefs.getString('widget_theme') ?? 'emerald';
    final matched = kThemes.firstWhere((t) => t.key == savedTheme, orElse: () => kThemes.first);
    widget.onThemeChanged(matched.id);

    setState(() {
      homeLat = prefs.getDouble('home_lat');
      homeLng = prefs.getDouble('home_lng');
      homeLabel = prefs.getString('home_label');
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

  Future<void> _saveHome(double lat, double lng, String label) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('home_lat', lat);
    await prefs.setDouble('home_lng', lng);
    await prefs.setString('home_label', label);
    setState(() {
      homeLat = lat;
      homeLng = lng;
      homeLabel = label;
      roadDistanceKm = null;
      statusKey = 'done';
    });
    await _syncWidget(prefs, 0);
    await _updateDistance();
  }

  (double, double)? _parseLatLng(String raw) {
    final patterns = [
      RegExp(r'@(-?\d+\.\d+),\s*(-?\d+\.\d+)'),
      RegExp(r'[?&](?:q|query|ll)=(-?\d+\.\d+),\s*(-?\d+\.\d+)'),
      RegExp(r'(-?\d{1,2}\.\d+)\s*,\s*(-?\d{1,3}\.\d+)'),
    ];
    for (final r in patterns) {
      final m = r.firstMatch(raw);
      if (m != null) {
        final lat = double.tryParse(m.group(1)!);
        final lng = double.tryParse(m.group(2)!);
        if (lat != null && lng != null && lat.abs() <= 90 && lng.abs() <= 180) {
          return (lat, lng);
        }
      }
    }
    return null;
  }

  Future<void> _setHomeFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.textPlain);
    final text = data?.text?.trim() ?? '';
    final parsed = _parseLatLng(text);
    if (parsed == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_t('bad_link'))));
      return;
    }
    await _saveHome(
      parsed.$1,
      parsed.$2,
      'Maps (${parsed.$1.toStringAsFixed(4)}, ${parsed.$2.toStringAsFixed(4)})',
    );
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

  Future<void> _setHomeGps() async {
    if (!await _ensurePerm()) return;
    setState(() {
      loading = true;
      statusKey = 'updating';
    });
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
      await _saveHome(
        pos.latitude,
        pos.longitude,
        'GPS (${pos.latitude.toStringAsFixed(4)}, ${pos.longitude.toStringAsFixed(4)})',
      );
    } catch (_) {
      setState(() {
        loading = false;
        statusKey = 'net_err';
      });
    }
  }

  Future<void> _clearHome() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('home_lat');
    await prefs.remove('home_lng');
    await prefs.remove('home_label');
    setState(() {
      homeLat = null;
      homeLng = null;
      homeLabel = null;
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
    final spec = _theme;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: spec.primary,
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
      body: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(painter: _MosqueBackdropPainter(spec.primary.withValues(alpha: 0.06))),
          ),
          ListView(
            padding: const EdgeInsets.all(16),
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: isMusafir
                          ? [const Color(0xFF78350F), const Color(0xFFB45309)]
                          : [spec.primary, spec.secondary],
                    ),
                  ),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _MosqueSilhouettePainter(spec.accent.withValues(alpha: 0.16)),
                        ),
                      ),
                      Column(
                        children: [
                          Text(
                            !hasHome ? _t('need_home') : (isMusafir ? _t('musafir') : _t('mukim')),
                            style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            !hasHome ? _t(statusKey) : (isMusafir ? _t('qasr_hint') : _t('mukim_hint')),
                            style: TextStyle(color: spec.textSub, fontSize: 13),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 18),
                          Text(
                            hasHome ? _fmtDist(dist) : '--',
                            style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 4),
                          Text(_t('distance'), style: TextStyle(color: spec.textSub, fontSize: 12)),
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
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              _CardBox(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.mosque_outlined, color: spec.primary),
                        const SizedBox(width: 10),
                        Text(_t('theme'), style: const TextStyle(fontWeight: FontWeight.w600)),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: kThemes.map((t) {
                        final selected = t.id == widget.themeId;
                        return Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () async {
                                widget.onThemeChanged(t.id);
                                final prefs = await SharedPreferences.getInstance();
                                await _syncWidget(prefs, roadDistanceKm ?? 0);
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                                decoration: BoxDecoration(
                                  color: t.primary,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: selected ? Colors.amber : Colors.transparent,
                                    width: 2.5,
                                  ),
                                ),
                                child: Text(
                                  t.label(widget.lang),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              _CardBox(
                child: Row(
                  children: [
                    Icon(Icons.public, color: spec.primary),
                    const SizedBox(width: 10),
                    Expanded(child: Text(_t('region'), overflow: TextOverflow.ellipsis)),
                    const SizedBox(width: 8),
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
                    Icon(Icons.home_outlined, color: spec.primary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_t('home'), style: const TextStyle(fontWeight: FontWeight.w600)),
                          Text(
                            hasHome
                                ? (homeLabel ?? '${homeLat!.toStringAsFixed(4)}, ${homeLng!.toStringAsFixed(4)}')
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
                onPressed: loading ? null : _setHomeGps,
                icon: const Icon(Icons.my_location),
                label: Text(_t('set_home_gps')),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: loading ? null : _setHomeFromClipboard,
                icon: const Icon(Icons.content_paste_go),
                label: Text(_t('paste_maps')),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _t('maps_guide'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11, color: Colors.black54),
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: loading ? null : _updateDistance,
                icon: const Icon(Icons.sync),
                label: Text(loading ? _t('updating') : _t('update')),
                style: FilledButton.styleFrom(
                  backgroundColor: spec.primary,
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
        color: Colors.white.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8E6)),
      ),
      child: child,
    );
  }
}

class _MosqueSilhouettePainter extends CustomPainter {
  final Color color;
  _MosqueSilhouettePainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final baseY = size.height;

    final dome = Path()
      ..moveTo(0, baseY)
      ..lineTo(0, baseY * 0.65)
      ..quadraticBezierTo(size.width * 0.25, baseY * 0.22, size.width * 0.5, baseY * 0.22)
      ..quadraticBezierTo(size.width * 0.75, baseY * 0.22, size.width, baseY * 0.65)
      ..lineTo(size.width, baseY)
      ..close();
    canvas.drawPath(dome, paint);

    canvas.drawRect(Rect.fromLTWH(size.width * 0.08, baseY * 0.28, 10, baseY * 0.72), paint);
    canvas.drawRect(Rect.fromLTWH(size.width * 0.90, baseY * 0.28, 10, baseY * 0.72), paint);
  }

  @override
  bool shouldRepaint(covariant _MosqueSilhouettePainter oldDelegate) => oldDelegate.color != color;
}

class _MosqueBackdropPainter extends CustomPainter {
  final Color color;
  _MosqueBackdropPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    const step = 96.0;
    for (double y = 0; y < size.height + step; y += step) {
      for (double x = 0; x < size.width + step; x += step) {
        final rect = Rect.fromLTWH(x + 12, y + 18, step - 24, step - 24);
        canvas.drawArc(rect, math.pi, math.pi, false, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MosqueBackdropPainter oldDelegate) => oldDelegate.color != color;
}
