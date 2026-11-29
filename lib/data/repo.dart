import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'dart:typed_data' show BytesBuilder;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../config.dart';
import 'epub.dart';
import 'libru.dart';
import 'models.dart';
import 'parser.dart';
import 'sources.dart';

/// Thrown when a book has no file the in-app reader can show
/// (only a PDF or only a web reader) — the UI opens it externally.
class ExternalOnly implements Exception {
  final String url;
  const ExternalOnly(this.url);
}

/// Loads full book texts from any source, parses them into chapters and
/// keeps them on disk:
///  * downloaded books → app documents dir (kept until the user removes them)
///  * books opened without downloading → cache dir (the OS may clear it)
class BookRepo {
  BookRepo._();
  static final BookRepo instance = BookRepo._();

  final Map<String, List<BookPage>> _mem = {};
  final Map<String, Future<List<BookPage>>> _inflight = {};
  Directory? _docs, _cache;

  static const _gutenbergMirrors = [
    'https://www.gutenberg.org/cache/epub/{id}/pg{id}.txt',
    'https://gutenberg.pglaf.org/cache/epub/{id}/pg{id}.txt',
    'https://aleph.pglaf.org/cache/epub/{id}/pg{id}.txt',
  ];

  Future<Directory> _dir(bool keep) async {
    if (keep) {
      _docs ??= Directory('${(await getApplicationDocumentsDirectory()).path}/books');
      if (!await _docs!.exists()) await _docs!.create(recursive: true);
      return _docs!;
    }
    _cache ??= Directory('${(await getTemporaryDirectory()).path}/books');
    if (!await _cache!.exists()) await _cache!.create(recursive: true);
    return _cache!;
  }

  Future<File> _file(String id, bool keep) async => File('${(await _dir(keep)).path}/${_safe(id)}.json');
  String _safe(String id) => id.replaceAll(RegExp(r'[^A-Za-z0-9_\-]'), '_');

  List<BookPage>? cached(String id) => _mem[id];

  Future<bool> isDownloaded(String id) async => (await _file(id, true)).exists();

  Future<int> downloadedBytes(String id) async {
    final f = await _file(id, true);
    return await f.exists() ? await f.length() : 0;
  }

  /// All downloaded books' pages (for full-text search).
  Future<List<BookPage>?> diskPages(String id) async {
    if (_mem[id] != null) return _mem[id];
    final f = await _file(id, true);
    if (!await f.exists()) return null;
    try {
      return _mem[id] = await compute(_decode, await f.readAsString());
    } catch (_) {
      return null;
    }
  }

  /// The first chapters of a book, fetched in well under a second so the
  /// reader can open immediately while [load] brings the rest. Returns null
  /// when the full text is already local or no quick source exists.
  Future<({List<BookPage> pages, int? total})?> head(Book b) async {
    if (b.local != null || _mem.containsKey(b.id)) return null;
    for (final keep in [true, false]) {
      if (await (await _file(b.id, keep)).exists()) return null; // disk is fast
    }
    try {
      if (b.src == Src.curated) {
        final raw = await _fetchFirst(['${AppConfig.cdnBase}/books/${b.id}.head.json'], null, connectTimeout: 6)
            .timeout(const Duration(seconds: 8));
        final j = jsonDecode(utf8.decode(raw)) as Map<String, dynamic>;
        final pages = (j['pages'] as List).map((e) => BookPage.fromJson(e as Map<String, dynamic>)).toList();
        return pages.isEmpty ? null : (pages: pages, total: j['total'] as int?);
      }
      if (b.fmt == Fmt.gutenberg && b.gid != null) {
        // Only the first ~200 KB of the plain text (HTTP Range).
        final urls = [_csclub(b.gid!), ..._gutenbergMirrors.map((t) => t.replaceAll('{id}', '${b.gid}'))];
        for (final u in urls) {
          try {
            final r = await http
                .get(Uri.parse(u), headers: {'User-Agent': AppConfig.userAgent, 'Range': 'bytes=0-204799'})
                .timeout(const Duration(seconds: 6));
            if (r.statusCode != 206 && r.statusCode != 200) continue;
            var txt = utf8.decode(r.bodyBytes, allowMalformed: true);
            final cut = txt.lastIndexOf('\n\n');
            if (cut > 0 && r.statusCode == 206) txt = txt.substring(0, cut);
            var pages = await compute(parseGutenberg, txt);
            if (r.statusCode == 206 && pages.length > 1) pages = pages.sublist(0, pages.length - 1); // last may be cut
            if (pages.isNotEmpty) return (pages: pages, total: null);
          } catch (_) {}
        }
      }
    } catch (e) {
      debugPrint('head(${b.id}) unavailable: $e');
    }
    return null;
  }

  /// Returns pages of the book, from memory / disk / network.
  Future<List<BookPage>> load(Book b, {void Function(double? p)? onProgress}) {
    if (b.local != null) return SynchronousFuture(b.local!);
    final m = _mem[b.id];
    if (m != null) return SynchronousFuture(m);
    return _inflight[b.id] ??= _load(b, onProgress).whenComplete(() => _inflight.remove(b.id));
  }

  Future<List<BookPage>> _load(Book b, void Function(double? p)? onProgress) async {
    for (final keep in [true, false]) {
      final f = await _file(b.id, keep);
      if (await f.exists()) {
        try {
          final pages = await compute(_decode, await f.readAsString());
          _mem[b.id] = pages;
          return pages;
        } catch (_) {
          await f.delete();
        }
      }
    }
    final pages = await _fetchPages(b, onProgress);
    if (pages.isEmpty) throw const FormatException('empty');
    _mem[b.id] = pages;
    final f = await _file(b.id, false);
    await f.writeAsString(jsonEncode(pages.map((e) => e.toJson()).toList()));
    return pages;
  }

  Future<List<BookPage>> _fetchPages(Book b, void Function(double? p)? onProgress) async {
    // Built-in books: ready-parsed JSON from the CDN (fast), originals as fallback.
    if (b.src == Src.curated && b.local == null) {
      try {
        final raw = await _fetchFirst(['${AppConfig.cdnBase}/books/${b.id}.json'], onProgress, connectTimeout: 8);
        final pages = await compute(_decode, utf8.decode(raw));
        if (pages.isNotEmpty) return pages;
      } catch (e) {
        debugPrint('CDN miss for ${b.id}: $e');
      }
    }
    // Open Library items: find a real file first.
    if (b.fmt == Fmt.unknown && b.iaId != null) {
      final f = await ArchiveOrg.files(b.iaId!);
      b.epubUrl = f.epub;
      b.txtUrl = f.txt;
      b.pdfUrl = f.pdf;
      b.fmt = f.epub != null
          ? Fmt.epub
          : f.txt != null
              ? Fmt.txt
              : f.pdf != null
                  ? Fmt.pdf
                  : Fmt.web;
    }
    switch (b.fmt) {
      case Fmt.gutenberg:
        try {
          final raw = await _fetchFirst(
              [_csclub(b.gid!), ..._gutenbergMirrors.map((t) => t.replaceAll('{id}', '${b.gid}'))], onProgress);
          return compute(parseGutenberg, utf8.decode(raw, allowMalformed: true));
        } catch (e) {
          if (b.epubUrl == null) rethrow;
          final raw = await _fetchFirst([b.epubUrl!], onProgress);
          return compute(parseEpub, raw);
        }
      case Fmt.libru:
        final parts = <String>[];
        final n = b.libru!.length;
        for (var i = 0; i < n; i++) {
          final raw = await _fetchFirst(['http://az.lib.ru/${b.libru![i]}.shtml'],
              (p) => onProgress?.call(p != null && p >= 0 ? (p + i) / n : p));
          parts.add(raw.isEmpty ? '' : libruToPlain(decodeCp1251(raw)));
        }
        return compute(parseGutenberg, parts.join('\n\n'));
      case Fmt.epub:
        final raw = await _fetchFirst([b.epubUrl!], onProgress);
        try {
          final pages = await compute(parseEpub, raw);
          if (pages.isNotEmpty || b.txtUrl == null) return pages;
        } catch (_) {
          if (b.txtUrl == null) rethrow;
        }
        final t = await _fetchFirst([b.txtUrl!], onProgress);
        return compute(parseGutenberg, utf8.decode(t, allowMalformed: true));
      case Fmt.txt:
        final raw = await _fetchFirst([b.txtUrl!], onProgress);
        return compute(parseGutenberg, utf8.decode(raw, allowMalformed: true));
      case Fmt.pdf:
        throw ExternalOnly(b.pdfUrl!);
      case Fmt.web:
      case Fmt.unknown:
        throw ExternalOnly(b.url);
      case Fmt.local:
        return b.local!;
    }
  }

  /// Makes the book available offline.
  Future<void> download(Book b, {void Function(double? p)? onProgress}) async {
    final pages = await load(b, onProgress: onProgress);
    final f = await _file(b.id, true);
    await f.writeAsString(jsonEncode(pages.map((e) => e.toJson()).toList()));
    final c = await _file(b.id, false);
    if (await c.exists()) await c.delete();
  }

  Future<void> remove(String id) async {
    final f = await _file(id, true);
    if (await f.exists()) await f.delete();
    _mem.remove(id);
  }

  Future<void> removeAll() async {
    final d = await _dir(true);
    if (await d.exists()) {
      await for (final e in d.list()) {
        if (e is File) await e.delete();
      }
    }
    _mem.clear();
  }

  /// Downloads the first URL that answers 200, reporting progress.
  Future<Uint8List> _fetchFirst(List<String> urls, void Function(double? p)? onProgress, {int connectTimeout = 20}) async {
    Object? lastErr;
    for (final url in urls) {
      final client = http.Client();
      try {
        final req = http.Request('GET', Uri.parse(url))..headers['User-Agent'] = AppConfig.userAgent;
        final res = await client.send(req).timeout(Duration(seconds: connectTimeout));
        if (res.statusCode != 200) {
          lastErr = HttpException('HTTP ${res.statusCode}');
          continue;
        }
        final total = res.contentLength;
        final bytes = BytesBuilder(copy: false);
        await for (final chunk in res.stream.timeout(const Duration(seconds: 30))) {
          bytes.add(chunk);
          onProgress?.call(total != null && total > 0 ? bytes.length / total : -bytes.length.toDouble());
        }
        return bytes.takeBytes();
      } catch (e) {
        lastErr = e;
      } finally {
        client.close();
      }
    }
    throw lastErr ?? const HttpException('unreachable');
  }
}

/// University of Waterloo Gutenberg mirror (fast, reliable for big files).
String _csclub(int id) {
  final d = '$id';
  final dirs = d.length == 1 ? '0' : d.substring(0, d.length - 1).split('').join('/');
  return 'https://mirror.csclub.uwaterloo.ca/gutenberg/$dirs/$id/$id-0.txt';
}

List<BookPage> _decode(String s) =>
    (jsonDecode(s) as List).map((e) => BookPage.fromJson(e as Map<String, dynamic>)).toList();
