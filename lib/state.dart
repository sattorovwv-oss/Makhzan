import 'dart:async';
import 'dart:convert';
import 'dart:ui' as dui;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/sources.dart';
import 'data/models.dart';
import 'data/repo.dart';
import 'l10n.dart';

String todayKey([DateTime? d]) {
  d ??= DateTime.now();
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

class ReaderSettings {
  String theme;
  int size;
  double lh;
  String font;
  String align;
  String voice; // 'm' | 'f' — read-aloud voice
  ReaderSettings({this.theme = 'oled', this.size = 18, this.lh = 1.7, this.font = 'serif', this.align = 'justify', this.voice = 'm'});
  Map<String, dynamic> toJson() => {'theme': theme, 'size': size, 'lh': lh, 'font': font, 'align': align, 'voice': voice};
  factory ReaderSettings.fromJson(Map<String, dynamic>? j) => j == null
      ? ReaderSettings()
      : ReaderSettings(
          theme: const ['oled', 'sepia', 'paper'].contains(j['theme']) ? j['theme'] : 'oled',
          size: j['size'] ?? 18,
          lh: (j['lh'] ?? 1.7).toDouble(),
          font: j['font'] ?? 'serif',
          align: j['align'] ?? 'justify',
          voice: j['voice'] == 'f' ? 'f' : 'm',
        );
}

class SearchFilters {
  String lang, era, cat, col;
  SearchFilters({this.lang = 'all', this.era = 'all', this.cat = 'all', this.col = 'all'});
  SearchFilters copy() => SearchFilters(lang: lang, era: era, cat: cat, col: col);
  Map<String, String> toMap() => {'lang': lang, 'era': era, 'cat': cat, 'col': col};
  void set(String k, String v) {
    switch (k) {
      case 'lang':
        lang = v;
      case 'era':
        era = v;
      case 'cat':
        cat = v;
      case 'col':
        col = v;
    }
  }

  bool get any => toMap().values.any((v) => v != 'all');
  factory SearchFilters.fromJson(Map<String, dynamic>? j) => j == null
      ? SearchFilters()
      : SearchFilters(lang: j['lang'] ?? 'all', era: j['era'] ?? 'all', cat: j['cat'] ?? 'all', col: j['col'] ?? 'all');
}

class Progress {
  int page;
  int ts;
  int total;
  Progress(this.page, this.ts, this.total);
  Map<String, dynamic> toJson() => {'page': page, 'ts': ts, 'total': total};
}

/// Whole app state, persisted to SharedPreferences (mirror of the prototype's `S`).
class AppState extends ChangeNotifier {
  static const _key = 'makhzan.v1';
  SharedPreferences? _prefs;

  String ui = 'ru';
  bool onboarded = false;
  String theme = 'dark';
  String tab = 'home';
  String fl = 'all';
  String sort = 'featured';
  String view = 'grid';
  List<String> fav = [];
  Map<String, int> dl = {}; // id -> bytes on disk
  Map<String, Progress> prog = {};
  Map<String, List<int>> bm = {};
  List<Highlight> hl = [];
  ReaderSettings rd = ReaderSettings();
  List<String> recent = [];
  Map<String, double> stats = {};
  int goal = 15;
  bool wifiOnly = false;
  SearchFilters sf = SearchFilters();
  bool notifSeen = false;
  Map<String, Map<String, dynamic>> known = {}; // remote books the user touched
  Set<String> unlocked = {}; // rare books unlocked by watching an ad

  // transient
  String q = '';
  String libTab = 'reading';
  final Map<String, double?> dlProgress = {};

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    final sys = systemLang();
    ui = sys;
    final raw = _prefs!.getString(_key);
    if (raw != null) {
      try {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        ui = j['ui'] ?? sys;
        onboarded = j['onboarded'] ?? false;
        theme = j['theme'] ?? 'dark';
        tab = j['tab'] ?? 'home';
        if (!['home', 'library', 'search', 'profile'].contains(tab)) tab = 'home';
        fl = j['fl'] ?? 'all';
        sort = j['sort'] ?? 'featured';
        view = j['view'] ?? 'grid';
        fav = List<String>.from(j['fav'] ?? []);
        dl = Map<String, int>.from(j['dl'] ?? {});
        prog = (j['prog'] as Map<String, dynamic>? ?? {}).map((k, v) =>
            MapEntry(k, Progress(v['page'] ?? 0, v['ts'] ?? 0, v['total'] ?? 0)));
        bm = (j['bm'] as Map<String, dynamic>? ?? {}).map((k, v) => MapEntry(k, List<int>.from(v)));
        hl = (j['hl'] as List? ?? []).map((e) => Highlight.fromJson(e)).toList();
        rd = ReaderSettings.fromJson(j['rd']);
        recent = List<String>.from(j['recent'] ?? []);
        stats = (j['stats'] as Map<String, dynamic>? ?? {}).map((k, v) => MapEntry(k, (v as num).toDouble()));
        goal = j['goal'] ?? 15;
        wifiOnly = j['wifiOnly'] ?? false;
        sf = SearchFilters.fromJson(j['sf']);
        notifSeen = j['notifSeen'] ?? false;
        unlocked = Set<String>.from(j['unlocked'] ?? const []);
        known = (j['known'] as Map<String, dynamic>? ?? {}).map((k, v) => MapEntry(k, Map<String, dynamic>.from(v)));
      } catch (_) {}
    } else {
      fav = ['pride'];
    }
    if (!T.containsKey(ui)) ui = 'ru';
    for (final j in known.values) {
      try {
        CatalogService.instance.register(Book.fromJson(j));
      } catch (_) {}
    }
    dl.removeWhere((k, _) => book(k) == null);
    // Drop entries whose file was removed by the OS / reinstall.
    for (final id in dl.keys.toList()) {
      if (!await BookRepo.instance.isDownloaded(id)) dl.remove(id);
    }
  }

  static String systemLang() {
    final l = dui.PlatformDispatcher.instance.locale.languageCode;
    return (l == 'tg' || l == 'en') ? l : 'ru';
  }

  Timer? _saveT;
  void save() {
    notifyListeners();
    _saveT?.cancel();
    _saveT = Timer(const Duration(milliseconds: 200), () {
      _prefs?.setString(
          _key,
          jsonEncode({
            'ui': ui,
            'onboarded': onboarded,
            'theme': theme,
            'tab': tab,
            'fl': fl,
            'sort': sort,
            'view': view,
            'fav': fav,
            'dl': dl,
            'prog': prog.map((k, v) => MapEntry(k, v.toJson())),
            'bm': bm,
            'hl': hl.map((e) => e.toJson()).toList(),
            'rd': rd.toJson(),
            'recent': recent,
            'stats': stats,
            'goal': goal,
            'wifiOnly': wifiOnly,
            'sf': sf.toMap(),
            'notifSeen': notifSeen,
            'known': known,
            'unlocked': unlocked.toList(),
          }));
    });
  }

  void touch() => notifyListeners();

  Book? book(String id) => CatalogService.instance.byId(id);

  /// Remembers a remote book so library entries survive restarts.
  void remember(Book b) {
    if (b.src == Src.curated) return;
    known[b.id] = b.toJson();
  }

  /// Translate.
  String t(String k, [List<Object> a = const []]) {
    final v = T[ui]?[k] ?? T['ru']![k];
    if (v == null) return k;
    if (v is Function) return Function.apply(v, a) as String;
    return v.toString();
  }

  List<String> tl(String k) => List<String>.from(T[ui]?[k] ?? T['ru']![k]);

  // ---- reading progress ---------------------------------------------------
  int curPage(String id) => prog[id]?.page ?? 0;

  void setPage(String id, int p, int total) {
    final b = book(id);
    if (b != null) remember(b);
    prog[id] = Progress(p, DateTime.now().millisecondsSinceEpoch, total);
    save();
  }

  double minsOn(String k) => stats[k] ?? 0;

  void addReadingTime(double minutes) {
    final k = todayKey();
    stats[k] = (stats[k] ?? 0) + minutes;
    save();
  }

  int streak() {
    var d = DateTime.now();
    var c = 0;
    if (!(minsOn(todayKey(d)) > 0)) d = d.subtract(const Duration(days: 1));
    while (minsOn(todayKey(d)) > 0) {
      c++;
      d = d.subtract(const Duration(days: 1));
    }
    return c;
  }

  List<({int wd, double m, bool today})> week() {
    final now = DateTime.now();
    return [
      for (var i = 6; i >= 0; i--)
        (() {
          final x = now.subtract(Duration(days: i));
          return (wd: x.weekday - 1, m: minsOn(todayKey(x)), today: i == 0);
        })()
    ];
  }

  // ---- favourites / bookmarks / highlights --------------------------------
  bool toggleFav(String id) {
    final b = book(id);
    if (b != null) remember(b);
    final had = fav.remove(id);
    if (!had) fav.add(id);
    save();
    return !had;
  }

  bool toggleBm(String id, int p) {
    final l = bm.putIfAbsent(id, () => []);
    final had = l.remove(p);
    if (!had) l.add(p);
    save();
    return !had;
  }

  void addRecent(String q) {
    q = q.trim();
    if (q.isEmpty) return;
    recent = [q, ...recent.where((x) => x.toLowerCase() != q.toLowerCase())].take(6).toList();
    save();
  }

  // ---- downloads ----------------------------------------------------------
  Future<bool> startDownload(Book b) async {
    if (dlProgress.containsKey(b.id)) return false;
    dlProgress[b.id] = 0;
    remember(b);
    notifyListeners();
    try {
      await BookRepo.instance.download(b, onProgress: (p) {
        dlProgress[b.id] = p;
        notifyListeners();
      });
      dl[b.id] = await BookRepo.instance.downloadedBytes(b.id);
      remember(b); // fmt may have been resolved
      return true;
    } catch (e) {
      if (e is ExternalOnly) rethrow;
      return false;
    } finally {
      dlProgress.remove(b.id);
      save();
    }
  }

  Future<void> removeDownload(String id) async {
    await BookRepo.instance.remove(id);
    dl.remove(id);
    save();
  }

  Future<void> clearDownloads() async {
    await BookRepo.instance.removeAll();
    dl.clear();
    save();
  }

  Future<void> resetAll() async {
    await BookRepo.instance.removeAll();
    final keepUi = ui, keepTheme = theme;
    ui = keepUi;
    theme = keepTheme;
    onboarded = true;
    notifSeen = true;
    fl = 'all';
    sort = 'featured';
    view = 'grid';
    fav = [];
    dl = {};
    prog = {};
    bm = {};
    hl = [];
    rd = ReaderSettings();
    recent = [];
    stats = {};
    known = {};
    unlocked = {};
    goal = 15;
    sf = SearchFilters();
    save();
  }
}

/// InheritedNotifier giving widgets access to [AppState].
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);
  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
  static AppState read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
