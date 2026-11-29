import 'models.dart';

// ---------------------------------------------------------------------------
// Gutenberg plain-text parser: .txt  →  reader pages (one per chapter).
// Pure Dart (no Flutter imports) so it runs inside compute() and in tests.
// ---------------------------------------------------------------------------

final _partRe = RegExp(
    r'^(BOOK|Book|PART|Part|VOLUME|Volume|EPILOGUE|Epilogue|ЧАСТЬ|Часть|КНИГА|Книга|ТОМ|Том|ЭПИЛОГ|Эпилог)(?=$|[\s.:,]).{0,60}$');
final _chapRe = RegExp(
    r"^(CHAPTER|Chapter|ГЛАВА|Глава|LETTER|Letter|STAVE|Stave|ADVENTURE|ACT|Act|SCENE|PROLOGUE|Prologue|ПРОЛОГ|Пролог|ПРЕДИСЛОВИЕ|Предисловие|INTRODUCTION|Introduction|((TRANSLATOR|AUTHOR)[’']S )?(PREFACE|Preface|FOREWORD|Foreword))\b.{0,70}$");
final _romanRe = RegExp(r'^([IVXLC]{1,7}\.(\s+.{1,60})?|[IVXLC]{1,7})$');
final _numRe = RegExp(r'^\d{1,3}\.?$');
final _romanWord = RegExp(r'^[IVXLC]+[.:]?$');
final _frontRe = RegExp(r"^(((TRANSLATOR|AUTHOR)[’']S )?(PREFACE|Preface|FOREWORD|Foreword)|INTRODUCTION|Introduction|ПРЕДИСЛОВИЕ|Предисловие|PROLOGUE|Prologue|ПРОЛОГ|Пролог)\b");
final _stopRe = RegExp(r'^(Комментари|КОММЕНТАРИ|Примечани|ПРИМЕЧАНИ|Приложени|ПРИЛОЖЕНИ|Воспроизводится по изданию|Источник текста)');
const kHead = '';
final _editorialRe = RegExp(r'^(Предисловие к (электронному|[^ ]+ том)|Редакционн|От редакции|Указатель|Варианты|Список сокращений)', caseSensitive: false);
final _tocLine = RegExp(r'\s{3,}\d+$');

bool _headLine(String h) {
  h = h.trim();
  if (h.isEmpty || h.length > 70) return false;
  return _partRe.hasMatch(h) || _chapRe.hasMatch(h) || _romanRe.hasMatch(h) || _numRe.hasMatch(h);
}

bool _isHeading(List<String> lines) =>
    lines.isNotEmpty && (lines.first.startsWith(kHead) || (lines.length <= 2 && _headLine(lines.first)));

String _nice(String s) {
  s = s.trim().replaceAll(RegExp(r'[.:\]]+$'), '').replaceAll('_', '');
  final letters = s.replaceAll(RegExp(r'[^A-Za-zА-Яа-яЁё]'), '');
  if (letters.length < 2 || letters != letters.toUpperCase()) return s;
  var first = true;
  return s.split(' ').map((w) {
    if (w.isEmpty) return w;
    if (_romanWord.hasMatch(w)) return w;
    final out = first ? w[0] + w.substring(1).toLowerCase() : w.toLowerCase();
    first = false;
    return out;
  }).join(' ');
}

String _clean(String s) => s
    .replaceAll('_', '')
    .replaceAll(RegExp(r'\[\d+\]'), '')
    .replaceAll(RegExp(r'[ \t]+'), ' ')
    .trim();

int _wc(String s) => RegExp(r'\S+').allMatches(s).length;

/// Removes boilerplate, illustration captions and tables of contents.
List<List<String>> _paragraphs(String raw) {
  var txt = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n').replaceAll('﻿', '');
  final s = RegExp(r'^\*\*\* ?START OF[^\n]*\n', multiLine: true).firstMatch(txt);
  if (s != null) txt = txt.substring(s.end);
  final e = RegExp(r'^\*\*\* ?END OF', multiLine: true).firstMatch(txt);
  if (e != null) txt = txt.substring(0, e.start);

  final paras = txt
      .split(RegExp(r'\n[ \t]*\n'))
      .map((p) => p.split('\n').map((l) => l.trimRight()).where((l) => l.trim().isNotEmpty).toList())
      .where((l) => l.isNotEmpty)
      .toList();

  final out = <List<String>>[];
  for (var i = 0; i < paras.length; i++) {
    final lines = paras[i];
    final first = lines.first.trim();
    if (first.startsWith('[Illustration') || first.startsWith('[Frontispiece')) {
      // Caption may span several paragraphs, up to the closing bracket.
      var j = i;
      while (j < paras.length && !paras[j].join('\n').contains(']')) {
        j++;
      }
      if (j >= paras.length) j = i;
      final last = paras[j].last.trim().replaceAll(']', '');
      if (_headLine(last) && !_headLine(first.replaceAll('[Illustration:', '').trim())) out.add([last]);
      i = j;
      continue;
    }
    if (first.startsWith('Produced by') || first.startsWith('E-text prepared') ||
        first.startsWith('Transcriber') || first.startsWith('[Footnote')) {
      continue;
    }
    // Table of contents: every line is a heading, or ends with a page number.
    if (lines.length > 2 && lines.every((l) => _headLine(l) || _tocLine.hasMatch(l))) continue;
    if (lines.every((l) => _tocLine.hasMatch(l))) continue;
    out.add(lines);
  }
  return out;
}

/// Splits a Gutenberg .txt into reader pages (chapters).
List<BookPage> parseGutenberg(String raw) {
  final paras = _paragraphs(raw);
  final chapters = <_Ch>[];
  var cur = _Ch('', '');
  String part = '';

  for (var i = 0; i < paras.length; i++) {
    final lines = paras[i];
    final explicit = lines.first.startsWith(kHead);
    final stopLine = lines.first.replaceAll(kHead, '').trim();
    if (chapters.length >= 2 && i > paras.length * 0.5 && (explicit || _isHeading(lines) || lines.length == 1) && _stopRe.hasMatch(stopLine)) break;
    if (_isHeading(lines)) {
      chapters.add(cur);
      final h1 = _nice(explicit ? lines.join(' ').replaceAll(kHead, '') : lines[0]);
      String? sub = !explicit && lines.length > 1 ? _nice(lines[1]) : null;
      if (!explicit && sub == null && i + 1 < paras.length) {
        final nx = paras[i + 1];
        final t = nx.first.trim();
        if (nx.length == 1 && t.length <= 60 && !_isHeading(nx) &&
            !RegExp(r'^["“‘«—\-\[]').hasMatch(t) &&
            (!RegExp(r'[.?!,;:"”»]$').hasMatch(t) || t == t.toUpperCase())) {
          sub = _nice(t);
          i++;
        }
      }
      final hl = lines[0].replaceAll(kHead, '').trim();
      if (_partRe.hasMatch(hl)) {
        part = sub != null ? '$h1 · $sub' : h1;
        cur = _Ch('', part);
      } else if (_frontRe.hasMatch(hl)) {
        part = '';
        cur = sub != null ? _Ch(h1, sub) : _Ch('', h1);
      } else {
        cur = sub != null ? _Ch(h1, sub) : _Ch(part, h1);
      }
      continue;
    }
    final lens = lines.map((l) => l.trim().length).toList();
    final avg = lens.reduce((a, b) => a + b) / lens.length;
    final indented = lines.where((l) => l.startsWith('  ')).length >= lines.length / 2;
    if (lines.length >= 2 && lens.every((x) => x < 60) && (avg < 48 || indented)) {
      cur.blocks.add(Block.verse(lines.map(_clean).toList()));
    } else {
      final p = _clean(lines.map((l) => l.trim()).join(' '));
      if (p.isNotEmpty) cur.blocks.add(Block.prose(p));
    }
  }
  chapters.add(cur);

  // Merge runs of tiny sections (numbered stanzas, short poems) into pages.
  final merged = <_Ch>[];
  _Ch? group;
  String? groupFirst;
  void flush() {
    if (group != null) {
      merged.add(group!);
      group = null;
    }
  }

  for (final c in chapters) {
    final w = c.words;
    if (w == 0) continue;
    if (w < 150) {
      if (group == null) {
        groupFirst = c.title;
        group = _Ch(c.kick, c.title);
      } else if (c.title.isNotEmpty) {
        group!.title = groupFirst!.isEmpty ? c.title : '$groupFirst – ${c.title}';
        if (groupFirst.isEmpty) groupFirst = c.title;
      }
      if (c.title.isNotEmpty) group!.blocks.add(Block.verse(['— ${c.title} —']));
      group!.blocks.addAll(c.blocks);
      if (group!.words >= 700) flush();
      continue;
    }
    flush();
    merged.add(c);
  }
  flush();
  // Leading title/dedication fragments.
  while (merged.length > 1 && merged.first.words < 150) {
    merged.removeAt(0);
  }
  if (merged.isEmpty) return [];

  // Editors' apparatus of academic editions (lib.ru) is not part of the work.
  merged.removeWhere((c) => _editorialRe.hasMatch(c.title));
  if (merged.isEmpty) return [];
  final hasHeadings = merged.any((c) => c.title.isNotEmpty);
  final out = <BookPage>[];
  var n = 0;
  for (var ci = 0; ci < merged.length; ci++) {
    final c = merged[ci];
    // Untitled front matter (title page, credits) before the first chapter.
    if (hasHeadings && ci == 0 && c.title.isEmpty && merged.length > 1 && c.words < 1500) continue;
    final parts = _split(c.blocks, 2600, 1800);
    for (var k = 0; k < parts.length; k++) {
      n++;
      final title = c.title.isEmpty ? '§ $n' : (parts.length > 1 ? '${c.title} (${k + 1}/${parts.length})' : c.title);
      out.add(BookPage(kick: c.kick, title: title, blocks: parts[k]));
    }
  }
  return out;
}

List<List<Block>> _split(List<Block> blocks, int max, int target) {
  final total = blocks.fold<int>(0, (s, b) => s + _wc(b.text));
  if (total <= max) return [blocks];
  final out = <List<Block>>[];
  var cur = <Block>[];
  var w = 0;
  for (final b in blocks) {
    cur.add(b);
    w += _wc(b.text);
    if (w >= target) {
      out.add(cur);
      cur = [];
      w = 0;
    }
  }
  if (cur.isNotEmpty) {
    if (w < 300 && out.isNotEmpty) {
      out.last.addAll(cur);
    } else {
      out.add(cur);
    }
  }
  return out;
}

class _Ch {
  final String kick;
  String title;
  final List<Block> blocks = [];
  _Ch(this.kick, this.title);
  int get words => blocks.fold(0, (s, b) => s + _wc(b.text));
}
