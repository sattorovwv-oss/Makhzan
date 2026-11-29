import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';
import 'catalog.dart';
import 'models.dart';

/// One merged catalog over all sources:
///   1. Supabase (your own books, always first)
///   2. built-in curated classics (Gutenberg / Lib.ru / embedded)
///   3. Gutendex (Project Gutenberg API) — silently skipped if it fails
///   4. Open Library (global search and collections, has_fulltext=true)
class CatalogService extends ChangeNotifier {
  CatalogService._();
  static final CatalogService instance = CatalogService._();

  final Map<String, Book> _registry = {for (final b in curatedBooks) b.id: b};
  List<Book> supabase = [];
  List<Book> gutendex = [];
  final Map<String, List<Book>> olCollections = {};
  bool loading = false;

  Book? byId(String id) => _registry[id];
  void register(Book b) => _registry.putIfAbsent(b.id, () => b);
  void _regAll(Iterable<Book> l) {
    for (final b in l) {
      _registry[b.id] = b;
    }
  }

  /// Everything for the home screen, Supabase first, without duplicates.
  List<Book> get all => dedupe([...supabase, ...curatedBooks, ...gutendex]);

  static const olCollectionQueries = {
    'ol_ru': 'language:rus subject:fiction',
    'ol_classics': 'subject:classics',
    'ol_poetry': 'subject:poetry',
  };

  Future<void> refresh() async {
    if (loading) return;
    loading = true;
    notifyListeners();
    await Future.wait([
      SupabaseSource.list().then((l) {
        supabase = l;
        _regAll(l);
        notifyListeners();
      }),
      GutendexSource.popular().then((l) {
        gutendex = l;
        _regAll(l);
        notifyListeners();
      }),
      for (final e in olCollectionQueries.entries)
        OpenLibrarySource.search(e.value, limit: 60, publicOnly: true, sort: 'rating').then((l) {
          if (l.isNotEmpty) olCollections[e.key] = l;
          _regAll(l);
          notifyListeners();
        }),
    ]);
    loading = false;
    notifyListeners();
  }

  /// "Millions of books online": Gutendex + Open Library for one language.
  final Map<String, List<Book>> online = {};
  final Set<String> _onlineLoading = {};
  bool onlineLoading(String lang) => _onlineLoading.contains(lang);

  Future<void> loadOnline(String lang) async {
    if (online.containsKey(lang) || _onlineLoading.contains(lang)) return;
    _onlineLoading.add(lang);
    notifyListeners();
    final ol = switch (lang) {
      'tg' => 'language:tgk',
      'ru' => 'language:rus subject:fiction',
      'en' => 'language:eng subject:classics',
      _ => 'subject:classics',
    };
    final res = await Future.wait([
      GutendexSource.byLang(lang),
      OpenLibrarySource.search(ol, limit: 80, publicOnly: true, sort: lang == 'tg' ? null : 'rating'),
    ]);
    final l = dedupe([...res[0], ...res[1]]);
    _regAll(l);
    online[lang] = l;
    _onlineLoading.remove(lang);
    notifyListeners();
  }

  /// Remote search across Supabase, Gutendex and Open Library.
  Future<List<Book>> searchRemote(String q, {String lang = 'all'}) async {
    q = q.trim();
    if (q.length < 2) return [];
    final res = await Future.wait([
      SupabaseSource.search(q),
      GutendexSource.search(q, lang: lang),
      OpenLibrarySource.search(q, limit: 80, lang: lang, publicOnly: true),
    ]);
    final out = dedupe([...res[0], ...res[1], ...res[2]]);
    _regAll(out);
    return out;
  }

  static String _key(Book b) {
    String n(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-zа-яё0-9]'), '');
    final t = n(b.title);
    return '${t.length > 24 ? t.substring(0, 24) : t}|${n(b.mark)}';
  }

  static List<Book> dedupe(List<Book> l) {
    final seen = <String>{};
    final ids = <String>{};
    return [
      for (final b in l)
        if (ids.add(b.id) && seen.add(_key(b))) b
    ];
  }
}

Future<dynamic> _getJson(String url, {Map<String, String>? headers, Duration timeout = const Duration(seconds: 12)}) async {
  final r = await http
      .get(Uri.parse(url), headers: {'User-Agent': AppConfig.userAgent, 'Accept': 'application/json', ...?headers})
      .timeout(timeout);
  if (r.statusCode != 200) throw http.ClientException('HTTP ${r.statusCode}', Uri.parse(url));
  return jsonDecode(utf8.decode(r.bodyBytes));
}

// ---------------------------------------------------------------------------
// Supabase — table `books`: id, title, author, lang, genre, cover_url,
// file_url, file_format, is_rare. Any failure (no table yet, offline, RLS)
// returns an empty list; the UI then shows a placeholder.
// ---------------------------------------------------------------------------
class SupabaseSource {
  static const _cols = 'id, title, author, lang, genre, cover_url, file_url, file_format, is_rare';
  static bool lastFailed = false;

  static SupabaseClient? get _db {
    if (!AppConfig.hasSupabase) return null;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  static Future<List<Book>> list() async {
    final db = _db;
    if (db == null) return [];
    try {
      final rows = await db.from(AppConfig.booksTable).select(_cols).order('is_rare', ascending: false).limit(300).timeout(const Duration(seconds: 10));
      lastFailed = false;
      return rows.map(_book).whereType<Book>().toList();
    } catch (e) {
      lastFailed = true;
      debugPrint('Supabase books unavailable: $e');
      return [];
    }
  }

  static Future<List<Book>> search(String q) async {
    final db = _db;
    if (db == null) return [];
    try {
      final s = q.replaceAll(RegExp(r'[,()%*]'), ' ').trim();
      final rows = await db
          .from(AppConfig.booksTable)
          .select(_cols)
          .or('title.ilike.%$s%,author.ilike.%$s%')
          .limit(50)
          .timeout(const Duration(seconds: 10));
      return rows.map(_book).whereType<Book>().toList();
    } catch (e) {
      debugPrint('Supabase search failed: $e');
      return [];
    }
  }

  static Book? _book(Map<String, dynamic> m) {
    final title = (m['title'] ?? '').toString().trim();
    if (title.isEmpty) return null;
    String? str(String k) {
      final v = m[k]?.toString().trim();
      return v == null || v.isEmpty ? null : v;
    }

    final lang = (str('lang') ?? 'ru').toLowerCase();
    final url = str('file_url');
    var fmt = (str('file_format') ?? '').toLowerCase();
    if (fmt.isEmpty && url != null) {
      final u = url.toLowerCase().split('?').first;
      fmt = u.endsWith('.epub') ? 'epub' : u.endsWith('.pdf') ? 'pdf' : u.endsWith('.txt') ? 'txt' : '';
    }
    final isEpub = fmt.contains('epub');
    final isPdf = fmt.contains('pdf');
    final isTxt = fmt.contains('txt') || fmt.contains('text');
    final genre = (str('genre') ?? '').toLowerCase();
    return Book(
      id: 'sb_${m['id'] ?? title.hashCode}',
      src: Src.supabase,
      fmt: url == null ? Fmt.web : (isEpub ? Fmt.epub : isPdf ? Fmt.pdf : isTxt ? Fmt.txt : Fmt.epub),
      title: title,
      author: str('author') ?? '',
      year: 0,
      lang: lang.startsWith('ru') ? 'ru' : (lang.startsWith('tg') || lang.startsWith('tj') || lang.startsWith('taj')) ? 'tg' : 'en',
      coverUrl: str('cover_url'),
      epubUrl: isEpub || (!isPdf && !isTxt) ? url : null,
      txtUrl: isTxt ? url : null,
      pdfUrl: isPdf ? url : null,
      cats: genre.isEmpty ? const [] : [_genre(genre)],
      ratingSrc: '',
      isRare: m['is_rare'] == true,
      kw: genre,
      col: 'cloud',
    );
  }

  static String _genre(String g) {
    final c = _cats(g);
    return c.isNotEmpty ? c.first : 'novel';
  }
}

// ---------------------------------------------------------------------------
// Gutendex — Project Gutenberg JSON API. 5 s timeout; any failure (e.g. 503)
// returns an empty list so the UI never hangs or shows an error.
// ---------------------------------------------------------------------------
class GutendexSource {
  static const _base = 'https://gutendex.com/books/';

  static Future<List<Book>> popular() => _query('languages=ru,en&mime_type=application%2Fepub%2Bzip&sort=popular');

  static Future<List<Book>> byLang(String lang) =>
      _query('languages=${lang == 'all' ? 'ru,en,tg' : lang}&mime_type=application%2Fepub%2Bzip&sort=popular');

  static Future<List<Book>> search(String q, {String lang = 'all'}) {
    final langs = (lang == 'ru' || lang == 'en' || lang == 'tg') ? lang : 'ru,en,tg';
    return _query('languages=$langs&mime_type=application%2Fepub%2Bzip&search=${Uri.encodeQueryComponent(q)}');
  }

  static Future<List<Book>> _query(String qs) async {
    try {
      final j = await _getJson('$_base?$qs', timeout: const Duration(seconds: 5));
      final out = <Book>[];
      for (final r in (j['results'] as List)) {
        final b = _book(r as Map<String, dynamic>);
        if (b != null) out.add(b);
      }
      return out;
    } catch (e) {
      debugPrint('Gutendex unavailable, skipped: $e');
      return [];
    }
  }

  static Book? _book(Map<String, dynamic> r) {
    final formats = (r['formats'] as Map?)?.cast<String, dynamic>() ?? {};
    String? fmt(String prefix) {
      for (final e in formats.entries) {
        if (e.key.startsWith(prefix) && !e.value.toString().endsWith('.zip')) return e.value.toString();
      }
      return null;
    }

    final epub = fmt('application/epub+zip');
    final cover = fmt('image/jpeg');
    if (epub == null || cover == null) return null; // required by spec
    final id = r['id'] as int;
    final authors = (r['authors'] as List? ?? []).map((a) => _flipName(a['name'].toString())).toList();
    final langs = (r['languages'] as List? ?? []).cast<String>();
    final summaries = (r['summaries'] as List? ?? []).cast<String>();
    final birth = (r['authors'] as List? ?? []).map((a) => a['death_year']).whereType<int>().firstOrNull;
    final subjects = (r['subjects'] as List? ?? []).cast<String>().join(' ').toLowerCase();
    return Book(
      id: 'gd_$id',
      src: Src.gutendex,
      gid: id,
      epubUrl: epub,
      coverUrl: cover,
      title: r['title'].toString().split(RegExp(r'[:;]')).first.trim(),
      author: authors.join(', '),
      year: birth ?? 0,
      lang: langs.contains('ru') ? 'ru' : langs.contains('tg') ? 'tg' : 'en',
      cats: _cats(subjects),
      ratings: (r['download_count'] as num?)?.toInt() ?? 0,
      ratingSrc: 'downloads',
      desc: summaries.isNotEmpty ? {'en': summaries.first} : const {},
    );
  }
}

// ---------------------------------------------------------------------------
// Open Library search + Internet Archive files
// ---------------------------------------------------------------------------
class OpenLibrarySource {
  static const _fields =
      'key,title,author_name,first_publish_year,cover_i,ia,ebook_access,language,ratings_average,ratings_count,subject,first_sentence';

  static Future<List<Book>> search(String q,
      {int limit = 30, String lang = 'all', bool publicOnly = false, String? sort}) async {
    try {
      var query = q;
      if (lang == 'ru') query += ' language:rus';
      if (lang == 'en') query += ' language:eng';
      if (lang == 'tg') query += ' language:tgk';
      final url = 'https://openlibrary.org/search.json?q=${Uri.encodeQueryComponent(query)}'
          '&has_fulltext=true&limit=$limit&fields=$_fields${sort != null ? '&sort=$sort' : ''}';
      final j = await _getJson(url, timeout: const Duration(seconds: 12));
      final out = <Book>[];
      for (final d in (j['docs'] as List)) {
        final m = d as Map<String, dynamic>;
        if (publicOnly && m['ebook_access'] != 'public') continue;
        final b = _book(m);
        if (b != null) out.add(b);
      }
      return out;
    } catch (e) {
      debugPrint('Open Library search failed: $e');
      return [];
    }
  }

  static Book? _book(Map<String, dynamic> m) {
    final ia = (m['ia'] as List?)?.cast<String>() ?? const [];
    if (ia.isEmpty) return null;
    final key = m['key'].toString().split('/').last;
    final langs = (m['language'] as List?)?.cast<String>() ?? const [];
    final cover = m['cover_i'];
    final fs = m['first_sentence'];
    final subjects = ((m['subject'] as List?)?.cast<String>() ?? const []).take(30).join(' ').toLowerCase();
    return Book(
      id: 'ol_$key',
      src: Src.openlibrary,
      iaId: ia.first,
      coverUrl: cover != null ? 'https://covers.openlibrary.org/b/id/$cover-L.jpg' : null,
      webUrl: 'https://archive.org/details/${ia.first}',
      title: m['title'].toString(),
      author: ((m['author_name'] as List?)?.cast<String>() ?? const []).take(2).join(', '),
      year: (m['first_publish_year'] as num?)?.toInt() ?? 0,
      lang: langs.contains('rus') ? 'ru' : langs.contains('tgk') ? 'tg' : 'en',
      cats: _cats(subjects),
      rating: (m['ratings_average'] as num?)?.toDouble() ?? 0,
      ratings: (m['ratings_count'] as num?)?.toInt() ?? 0,
      ratingSrc: 'openlibrary',
      kw: m['ebook_access']?.toString() ?? '',
      desc: fs is List && fs.isNotEmpty ? {'en': '“${fs.first}”'} : const {},
    );
  }
}

/// Result of checking an Internet Archive item for real, downloadable files.
class IaFiles {
  final String? epub, txt, pdf;
  const IaFiles({this.epub, this.txt, this.pdf});
  bool get any => epub != null || txt != null || pdf != null;
}

class ArchiveOrg {
  static final Map<String, IaFiles> _cache = {};

  /// Checks https://archive.org/metadata/{id} and returns only files that are
  /// public (not lending-protected / encrypted), so only working files open.
  static Future<IaFiles> files(String ia) async {
    final c = _cache[ia];
    if (c != null) return c;
    final j = await _getJson('https://archive.org/metadata/$ia', timeout: const Duration(seconds: 15));
    final meta = (j['metadata'] as Map?) ?? {};
    final restricted = '${meta['access-restricted-item']}' == 'true' || j['is_dark'] == true;
    String? epub, txt, pdf;
    if (!restricted) {
      for (final f in (j['files'] as List? ?? [])) {
        final m = f as Map<String, dynamic>;
        final name = m['name'].toString();
        final lower = name.toLowerCase();
        if (m['private'] == 'true' || m['private'] == true || lower.contains('encrypted') || lower.contains('_lcp')) {
          continue;
        }
        final url = 'https://archive.org/download/$ia/${Uri.encodeComponent(name).replaceAll('%2F', '/')}';
        if (lower.endsWith('.epub')) {
          epub ??= url;
        } else if (lower.endsWith('_djvu.txt')) {
          txt ??= url;
        } else if (lower.endsWith('.pdf') && !lower.endsWith('_text.pdf')) {
          pdf ??= url;
        } else if (lower.endsWith('_text.pdf')) {
          pdf ??= url;
        }
      }
    }
    return _cache[ia] = IaFiles(epub: epub, txt: txt, pdf: pdf);
  }
}

String _flipName(String n) {
  final p = n.split(', ');
  if (p.length == 2) return '${p[1].replaceAll(RegExp(r'\s*\(.*\)'), '')} ${p[0]}';
  return n;
}

List<String> _cats(String s) {
  final out = <String>[];
  if (RegExp(r'poetry|poems|verse|поэзи|стих').hasMatch(s)) out.add('poetry');
  if (RegExp(r'philosoph|ethics|stoic|философ').hasMatch(s)) out.add('philosophy');
  if (RegExp(r'detective|mystery|horror|gothic|vampire|детектив').hasMatch(s)) out.add('mystery');
  if (RegExp(r'adventure|sea stories|pirates|приключ').hasMatch(s)) out.add('adventure');
  if (RegExp(r'drama|plays|tragedy|comedy|пьес').hasMatch(s)) out.add('drama');
  if (RegExp(r'short stories|novella|рассказ').hasMatch(s)) out.add('prose');
  if (out.isEmpty && RegExp(r'fiction|novel|роман').hasMatch(s)) out.add('novel');
  return out;
}
