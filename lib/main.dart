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
      title: 'Qasr & Mukim',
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
    return '${val.toStringAsFixed(2)}$unit';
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
      RegExp(r'(-?\d{1,2}\.\d+)\s*
