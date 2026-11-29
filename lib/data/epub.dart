import 'dart:convert';

import 'package:archive/archive.dart';

import 'libru.dart';
import 'models.dart';
import 'parser.dart';

/// EPUB (zip) → reader pages. Reads the OPF spine in order, converts each
/// XHTML document to plain text and runs the shared chapter parser.
List<BookPage> parseEpub(List<int> bytes) {
  final zip = ZipDecoder().decodeBytes(bytes);
  String read(String name) {
    final f = zip.findFile(name) ?? zip.findFile(Uri.decodeFull(name));
    if (f == null) return '';
    return utf8.decode(f.content, allowMalformed: true);
  }

  final container = read('META-INF/container.xml');
  final opfPath = RegExp(r'full-path="([^"]+)"').firstMatch(container)?[1] ??
      zip.files.firstWhere((f) => f.name.endsWith('.opf'), orElse: () => ArchiveFile.string('x', '')).name;
  final opf = read(opfPath);
  final base = opfPath.contains('/') ? opfPath.substring(0, opfPath.lastIndexOf('/') + 1) : '';

  final manifest = <String, String>{};
  for (final m in RegExp(r'<(?:\w+:)?item\b[^>]*>').allMatches(opf)) {
    final tag = m[0]!;
    final id = RegExp(r'\bid="([^"]+)"').firstMatch(tag)?[1];
    final href = RegExp(r'\bhref="([^"]+)"').firstMatch(tag)?[1];
    final type = RegExp(r'media-type="([^"]+)"').firstMatch(tag)?[1] ?? '';
    if (id != null && href != null && type.contains('html')) manifest[id] = href;
  }
  final spine = RegExp(r'<(?:\w+:)?itemref\b[^>]*idref="([^"]+)"').allMatches(opf).map((m) => m[1]!).toList();
  final docs = (spine.isNotEmpty ? spine : manifest.keys).where(manifest.containsKey).map((id) => manifest[id]!);

  final sb = StringBuffer();
  for (final href in docs) {
    final html = read(_join(base, href.split('#').first));
    if (html.isEmpty) continue;
    final body = RegExp(r'<body[^>]*>([\s\S]*)</body>', caseSensitive: false).firstMatch(html)?[1] ?? html;
    // Skip Gutenberg licence pages.
    if (body.contains('PROJECT GUTENBERG LICENSE') || body.contains('Project Gutenberg License')) continue;
    sb.writeln(htmlToPlain(body));
    sb.writeln();
  }
  return parseGutenberg(sb.toString());
}

String _join(String base, String href) {
  final parts = '$base$href'.split('/');
  final out = <String>[];
  for (final p in parts) {
    if (p == '..') {
      if (out.isNotEmpty) out.removeLast();
    } else if (p != '.' && p.isNotEmpty) {
      out.add(p);
    }
  }
  return out.join('/');
}
