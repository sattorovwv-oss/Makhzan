import 'parser.dart' show kHead;

// HTML helpers shared by Lib.ru/Классика (az.lib.ru) pages and EPUB chapters:
// windows-1251 decoding and HTML → plain text understood by parseGutenberg().

const String _cp1251High =
    'ЂЃ‚ѓ„…†‡€‰Љ‹ЊЌЋЏђ‘’“”•–—�™љ›њќћџ ЎўЈ¤Ґ¦§Ё©Є«¬­®Ї°±Ііґµ¶·ё№є»јЅѕї'
    'АБВГДЕЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯабвгдежзийклмнопрстуфхцчшщъыьэюя';

String decodeCp1251(List<int> bytes) {
  final sb = StringBuffer();
  for (final b in bytes) {
    sb.writeCharCode(b < 0x80 ? b : _cp1251High.codeUnitAt(b - 0x80));
  }
  return sb.toString();
}

const _entities = {
  '&nbsp;': ' ',
  '&amp;': '&',
  '&lt;': '<',
  '&gt;': '>',
  '&quot;': '"',
  '&apos;': "'",
  '&laquo;': '«',
  '&raquo;': '»',
  '&mdash;': '—',
  '&ndash;': '–',
  '&hellip;': '…',
  '&rsquo;': '’',
  '&lsquo;': '‘',
  '&rdquo;': '”',
  '&ldquo;': '“',
  '&#39;': "'",
};

String decodeEntities(String s) {
  _entities.forEach((k, v) => s = s.replaceAll(k, v));
  // Latin letters with diacritics (&ecirc; &eacute; &agrave; &ouml; …).
  const marks = {'acute': '́', 'grave': '̀', 'circ': '̂', 'uml': '̈', 'tilde': '̃', 'cedil': '̧', 'ring': '̊'};
  s = s.replaceAllMapped(RegExp(r'&([A-Za-z])(acute|grave|circ|uml|tilde|cedil|ring);'), (m) => '${m[1]}${marks[m[2]]}');
  s = s.replaceAll('&szlig;', 'ß').replaceAll('&aelig;', 'æ').replaceAll('&oelig;', 'œ').replaceAll('&laquo', '«').replaceAll('&raquo', '»');
  s = s.replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'), (m) => String.fromCharCode(int.parse(m[1]!, radix: 16)));
  return s.replaceAllMapped(RegExp(r'&#(\d+);'), (m) => String.fromCharCode(int.parse(m[1]!)));
}

String _dashes(String s) => s
    .replaceAll('­', '')
    .replaceAll(RegExp(r'[ \t]--[ \t]'), ' — ')
    .replaceAll(RegExp(r'^[ \t]*--[ \t]', multiLine: true), '— ')
    .replaceAll(RegExp(r'(?<=\S)--(?=[ \t])'), ' —');

/// Extracts the work's text from an az.lib.ru page.
String libruToPlain(String html) {
  final start = html.indexOf('Собственно произведение');
  if (start >= 0) {
    html = html.substring(html.indexOf('>', start) + 1);
    final end = html.indexOf('<!---------------------------------------------------');
    if (end > 0) html = html.substring(0, end);
  }
  final cut = html.indexOf('Section Ends');
  if (cut > 0) html = html.substring(0, cut);

  // Variant: plain text where every line is its own <dd> and paragraphs are
  // marked by indentation → treat like the <pre> format.
  final ddLines = RegExp(r'<dd>&nbsp;&nbsp;[ \t]{3,}\S').allMatches(html).length > 20;
  if (ddLines) {
    html = html
        .replaceAllMapped(RegExp(r'<h\d[^>]*>([\s\S]*?)</h\d>', caseSensitive: false),
            (m) => '\n\n${m[1]!.replaceAll(RegExp(r'<[^>]+>'), '').trim()}\n\n')
        .replaceAll(RegExp(r'<dd>&nbsp;&nbsp;', caseSensitive: false), '');
  }

  String out;
  if (ddLines || (html.contains('<pre>') && !html.contains('<dd>'))) {
    // Old lib.ru plain-text format.
    out = html.replaceAll(RegExp(r'</?pre>'), '\n').replaceAll(RegExp(r'<[^>]+>'), '');
    out = decodeEntities(out);
    // Prose paragraphs are marked by indentation rather than blank lines.
    final lines = out.split('\n');
    final sb = StringBuffer();
    for (var i = 0; i < lines.length; i++) {
      final l = lines[i];
      final prev = i > 0 ? lines[i - 1] : '';
      final isProse = l.trimRight().length > 62 || prev.trimRight().length > 62;
      if (isProse && RegExp(r'^\s{2,8}\S').hasMatch(l) && prev.trim().isNotEmpty) sb.write('\n');
      sb.writeln(l);
    }
    out = sb.toString();
  } else {
    out = htmlToPlain(html);
  }
  out = _cutNotes(out);
  return _dashes(out.replaceAll(RegExp(r'\{\d+\}'), ''));
}

/// Drops editors' commentary at the end of one lib.ru page (each volume of a
/// multi-volume book has its own), keeping the work itself.
String _cutNotes(String t) {
  final re = RegExp(r'^\s*?(Комментари|КОММЕНТАРИ|Примечани|ПРИМЕЧАНИ|Воспроизводится по изданию)', multiLine: true);
  for (final m in re.allMatches(t)) {
    if (m.start > t.length * 0.5) return t.substring(0, m.start);
  }
  return t;
}

/// Generic HTML → plain text. Headings become explicit [kHead] paragraphs.
String htmlToPlain(String html) {
  var out = html
      .replaceAll(RegExp(r'<(script|style|head)\b[\s\S]*?</\1>', caseSensitive: false), '')
      .replaceAll(RegExp(r'[\r\n]+'), ' ')
      .replaceAllMapped(
          RegExp(r'<h\d[^>]*>((?:(?!<dd>|<h\d)[\s\S]){0,400}?)(?:</h\d>|</p>|</div>)', caseSensitive: false), (m) {
        final h = decodeEntities(m[1]!.replaceAll(RegExp(r'<[^>]+>'), '')).replaceAll(RegExp(r'\s+'), ' ').trim();
        return h.isEmpty ? '\n\n' : '\n\n$kHead$h\n\n';
      })
      .replaceAll(RegExp(r'<dd>', caseSensitive: false), '\n\n')
      .replaceAll(RegExp(r'<(p|div|blockquote|li|tr)\b[^>]*>', caseSensitive: false), '\n\n')
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<[^>]+>'), '');
  out = decodeEntities(out);
  // A heading is its own paragraph; prose lines separated by <br> become
  // separate paragraphs, short lines (verse) stay together.
  final paras = <String>[];
  for (final p in out.split(RegExp(r'\n[ \t]*\n'))) {
    final lines = p.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
    if (lines.isEmpty) continue;
    var rest = lines;
    if (rest.first.startsWith(kHead)) {
      paras.add(rest.first);
      rest = rest.sublist(1);
      if (rest.isEmpty) continue;
    }
    if (rest.any((l) => l.length > 70)) {
      paras.addAll(rest);
    } else {
      paras.add(rest.join('\n'));
    }
  }
  return _dashes(paras.join('\n\n'));
}
