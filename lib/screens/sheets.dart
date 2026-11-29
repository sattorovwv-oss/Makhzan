import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/catalog.dart';
import '../data/models.dart';
import '../data/sources.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'shared.dart';

// ---------------------------------------------------------------- TOC
void showTocSheet(BuildContext context, Book b, List<BookPage> chapters, void Function(int) onGo) {
  var tab = 'toc';
  showSheet(context, (c) {
    return StatefulBuilder(builder: (c, setSt) {
      final s = AppScope.of(c);
      final p = Pal.of(c);
      final cur = s.curPage(b.id);
      final bm = (s.bm[b.id] ?? const <int>[]).toList()..sort();
      String title(int i) => i == 0 ? s.t('titlePage') : chapters[i - 1].title;
      String sub(int i) => i == 0 ? '' : chapters[i - 1].kick;
      Widget row(int i, {bool mark = false}) => InkWell(
            onTap: () {
              Navigator.pop(c);
              onGo(i);
            },
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 2),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.line))),
              child: Row(children: [
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: i == cur ? p.accent : p.surface2, borderRadius: BorderRadius.circular(9)),
                  child: mark
                      ? Icon(Icons.bookmark_rounded, size: 14, color: i == cur ? p.onAccent : p.accent)
                      : Text('${i + 1}', style: sans(size: 12, w: FontWeight.w600, color: i == cur ? p.onAccent : p.muted)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title(i), maxLines: 2, overflow: TextOverflow.ellipsis, style: sans(size: 14, w: FontWeight.w500, color: p.text)),
                    if (mark || sub(i).isNotEmpty)
                      Text(mark ? s.t('pageOf', [i + 1, chapters.length + 1]) : sub(i),
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: sans(size: 11.5, color: p.muted)),
                  ]),
                ),
                if (!mark && bm.contains(i)) Icon(Icons.bookmark_rounded, size: 14, color: p.accent),
                Icon(Icons.chevron_right_rounded, size: 16, color: p.faint),
              ]),
            ),
          );
      final hs = s.hl.where((h) => h.bid == b.id).toList();
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SheetTitle(b.title),
        const SizedBox(height: 14),
        Seg(
          items: [('toc', s.t('contents')), ('bm', s.t('bookmarks')), ('notes', s.t('notes'))],
          value: tab,
          onChanged: (v) => setSt(() => tab = v),
        ),
        const SizedBox(height: 6),
        if (tab == 'toc')
          for (var i = 0; i <= chapters.length; i++) row(i)
        else if (tab == 'bm')
          if (bm.isEmpty) EmptyState(icon: Icons.bookmark_border_rounded, title: s.t('noBm'), small: true) else for (final i in bm) row(i, mark: true)
        else if (hs.isEmpty)
          EmptyState(icon: Icons.format_quote_rounded, title: s.t('noNotesRd'), small: true)
        else
          for (final h in hs)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: QuoteCard(h, showBook: false, inSheet: true, onGo: () {
                Navigator.pop(c);
                onGo(h.page);
              }),
            ),
      ]);
    });
  });
}

// ---------------------------------------------------------------- appearance
void showAppearanceSheet(BuildContext context) {
  showSheet(context, (c) {
    final s = AppScope.of(c);
    final p = Pal.of(c);
    final r = s.rd;
    void set(VoidCallback f) {
      f();
      s.save();
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SheetTitle(s.t('appearance')),
      const SizedBox(height: 16),
      Row(children: [
        for (final k in ['oled', 'sepia', 'paper'])
          Expanded(
            child: GestureDetector(
              onTap: () => set(() => r.theme = k),
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 4),
                padding: const EdgeInsets.fromLTRB(4, 12, 4, 10),
                decoration: BoxDecoration(
                  color: ReaderPal.all[k]!.bg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: r.theme == k ? p.accent : p.line2, width: r.theme == k ? 2 : 1),
                ),
                child: Column(children: [
                  Text('Aa', style: serif(size: 20, color: ReaderPal.all[k]!.text)),
                  const SizedBox(height: 5),
                  Text(s.t('th_$k'), style: sans(size: 11.5, w: FontWeight.w500, color: ReaderPal.all[k]!.text)),
                ]),
              ),
            ),
          ),
      ]),
      SheetLabel(s.t('fontSize'), value: '${r.size}'),
      Row(children: [
        _stepBtn(p, 'A−', () => set(() => r.size = (r.size - 1).clamp(14, 26))),
        Expanded(
          child: Slider(
            min: 14,
            max: 26,
            divisions: 12,
            value: r.size.toDouble(),
            activeColor: p.accent,
            inactiveColor: p.surface3,
            onChanged: (v) => set(() => r.size = v.round()),
          ),
        ),
        _stepBtn(p, 'A+', () => set(() => r.size = (r.size + 1).clamp(14, 26)), big: true),
      ]),
      SheetLabel(s.t('lineHeight')),
      ChoiceChips(
        items: [('1.5', s.t('lh1')), ('1.7', s.t('lh2')), ('1.9', s.t('lh3'))],
        value: r.lh.toString(),
        onChanged: (v) => set(() => r.lh = double.parse(v)),
      ),
      SheetLabel(s.t('typeface')),
      ChoiceChips(
        serifFirst: true,
        items: [('serif', s.t('f_serif')), ('sans', s.t('f_sans'))],
        value: r.font,
        onChanged: (v) => set(() => r.font = v),
      ),
      SheetLabel(s.t('align')),
      ChoiceChips(
        items: [('justify', s.t('a_justify')), ('left', s.t('a_left'))],
        value: r.align,
        onChanged: (v) => set(() => r.align = v),
      ),
    ]);
  });
}

Widget _stepBtn(Pal p, String t, VoidCallback onTap, {bool big = false}) => GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(12)),
        child: Text(t, style: serif(size: big ? 17 : 13, color: p.text)),
      ),
    );

// ---------------------------------------------------------------- note / highlight
void showNoteSheet(BuildContext context, {required String bid, required int page, required String text, Highlight? existing}) {
  final ctrl = TextEditingController(text: existing?.note ?? '');
  var color = existing?.color ?? 'amber';
  showSheet(context, (c) {
    return StatefulBuilder(builder: (c, setSt) {
      final s = AppScope.of(c);
      final p = Pal.of(c);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SheetTitle(existing != null ? s.t('l_notes') : s.t('note')),
        Container(
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(14)),
          child: Text(text, style: serif(size: 15, w: FontWeight.w400, style: FontStyle.italic, color: p.text, height: 1.55)),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: ctrl,
          minLines: 3,
          maxLines: 6,
          style: sans(size: 14.5, color: p.text, height: 1.5),
          decoration: InputDecoration(
            hintText: s.t('notePh'),
            hintStyle: sans(size: 14.5, color: p.faint),
            filled: true,
            fillColor: p.surface2,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: p.line2)),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: p.line2)),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: p.accent, width: 1.5)),
          ),
        ),
        SheetLabel(s.t('highlight')),
        Row(children: [
          for (final k in kHighlight.keys)
            GestureDetector(
              onTap: () => setSt(() => color = k),
              child: Container(
                width: 34,
                height: 34,
                margin: const EdgeInsets.only(right: 12),
                decoration: BoxDecoration(
                  color: kHighlight[k],
                  shape: BoxShape.circle,
                  border: Border.all(color: p.surface, width: 3),
                  boxShadow: color == k ? [BoxShadow(color: kHighlight[k]!, spreadRadius: 2)] : null,
                ),
              ),
            ),
        ]),
        const SizedBox(height: 22),
        Row(children: [
          if (existing != null)
            Btn(s.t('delete'), icon: Icons.delete_outline_rounded, kind: BtnKind.ghost, onTap: () {
              s.hl.removeWhere((h) => h.id == existing.id);
              s.save();
              Navigator.pop(c);
              toast(context, s.t('hlDeleted'), icon: Icons.delete_outline_rounded);
            })
          else
            Btn(s.t('cancel'), kind: BtnKind.ghost, onTap: () => Navigator.pop(c)),
          const SizedBox(width: 10),
          Expanded(
            child: Btn(s.t('save'), expand: true, onTap: () {
              final note = ctrl.text.trim();
              if (existing != null) {
                existing.note = note;
                existing.color = color;
              } else {
                s.hl.add(Highlight(
                  id: 'h${DateTime.now().millisecondsSinceEpoch}',
                  bid: bid,
                  page: page,
                  text: text,
                  color: color,
                  note: note,
                  ts: DateTime.now().millisecondsSinceEpoch,
                ));
              }
              s.save();
              Navigator.pop(c);
              toast(context, note.isNotEmpty ? s.t('noteSaved') : s.t('hlSaved'), icon: Icons.edit_rounded);
            }),
          ),
        ]),
      ]);
    });
  });
}

class QuoteCard extends StatelessWidget {
  final Highlight h;
  final bool showBook;
  final bool inSheet;
  final VoidCallback? onGo;
  const QuoteCard(this.h, {super.key, this.showBook = true, this.inSheet = false, this.onGo});
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Pal.of(context);
    final b = CatalogService.instance.byId(h.bid);
    if (b == null) return const SizedBox.shrink();
    final total = s.prog[b.id]?.total ?? 0;
    final qc = kHighlight[h.color] ?? kAmber;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
      decoration: BoxDecoration(
        color: inSheet ? p.surface2 : p.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.line),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(width: 3, margin: const EdgeInsets.symmetric(vertical: 3), decoration: BoxDecoration(color: qc, borderRadius: BorderRadius.circular(2))),
            const SizedBox(width: 12),
            Expanded(child: Text(h.text, style: serif(size: 14.5, w: FontWeight.w400, style: FontStyle.italic, color: p.text, height: 1.55))),
          ]),
        ),
        if (h.note.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 9),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(color: inSheet ? p.surface3 : p.surface2, borderRadius: BorderRadius.circular(10)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(padding: const EdgeInsets.only(top: 2), child: Icon(Icons.edit_rounded, size: 13, color: p.accent)),
              const SizedBox(width: 6),
              Expanded(child: Text(h.note, style: sans(size: 13, color: p.text, height: 1.45))),
            ]),
          ),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: Text('${showBook ? '${b.title} · ' : ''}${s.t('pageOf', [h.page + 1, total > 0 ? total : h.page + 1])}',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: sans(size: 11.5, color: p.muted)),
          ),
          _qa(p, Icons.menu_book_rounded, onGo ?? () => openReader(context, b, page: h.page)),
          _qa(p, Icons.copy_rounded, () {
            Clipboard.setData(ClipboardData(text: '${q1(s, h.text)} — ${b.author}, ${q1(s, b.title)}'));
            toast(context, s.t('copied'), icon: Icons.copy_rounded);
          }),
          _qa(p, Icons.edit_outlined, () => showNoteSheet(context, bid: h.bid, page: h.page, text: h.text, existing: h)),
        ]),
      ]),
    );
  }

  Widget _qa(Pal p, IconData ic, VoidCallback onTap) => InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: onTap,
        child: SizedBox(width: 32, height: 32, child: Icon(ic, size: 15, color: p.muted)),
      );
}

// ---------------------------------------------------------------- cite
List<(String, String)> cites(AppState s, Book b) {
  final y = b.year != 0 ? '${b.year}' : 'n.d.';
  final a = b.author.isEmpty ? '' : '${b.author}. ';
  final u = b.url;
  return [
    (s.ui == 'en' ? 'GOST' : 'ГОСТ', '$a${b.title}. — $y. — Текст : электронный // ${b.sourceName}. — URL: $u'),
    ('APA', '${b.author.isEmpty ? '' : '${b.author} '}($y). ${b.title}. ${b.sourceName}. $u'),
    ('MLA', '$a${b.title}. $y. ${b.sourceName}, ${u.replaceFirst(RegExp(r'^https?://'), '')}.'),
  ];
}

void showCiteSheet(BuildContext context, Book b) {
  showSheet(context, (c) {
    final s = AppScope.of(c);
    final p = Pal.of(c);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SheetTitle(s.t('citeTitle'), sub: '${b.title} · ${b.author}'),
      for (final x in cites(s, b))
        Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.line))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Text(x.$1, style: sans(size: 12, w: FontWeight.w700, color: p.accent, spacing: 1.4)),
              const Spacer(),
              Btn(s.t('copy'), icon: Icons.copy_rounded, small: true, kind: BtnKind.ghost, onTap: () {
                Clipboard.setData(ClipboardData(text: x.$2));
                toast(context, s.t('copied'), icon: Icons.copy_rounded);
              }),
            ]),
            const SizedBox(height: 8),
            SelectableText(x.$2, style: sans(size: 13.5, color: p.text, height: 1.55)),
          ]),
        ),
    ]);
  });
}

// ---------------------------------------------------------------- sort
void showSortSheet(BuildContext context) {
  showSheet(context, (c) {
    final s = AppScope.of(c);
    final p = Pal.of(c);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SheetTitle(s.t('sort')),
      const SizedBox(height: 8),
      for (final k in ['featured', 'rating', 'old', 'new', 'title'])
        InkWell(
          onTap: () {
            s.sort = k;
            s.save();
            Navigator.pop(c);
          },
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 4),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.line))),
            child: Row(children: [
              Expanded(child: Text(s.t('s_$k'), style: sans(size: 15, color: p.text))),
              if (s.sort == k) Icon(Icons.check_rounded, color: p.accent, size: 18),
            ]),
          ),
        ),
    ]);
  });
}

// ---------------------------------------------------------------- filters
const cats = [
  ('novel', Icons.auto_stories_outlined),
  ('poetry', Icons.history_edu_rounded),
  ('prose', Icons.menu_book_outlined),
  ('philosophy', Icons.lightbulb_outline_rounded),
  ('adventure', Icons.explore_outlined),
  ('mystery', Icons.nights_stay_outlined),
  ('drama', Icons.theater_comedy_outlined),
];

bool eraOk(int y, String e) =>
    e == 'all' || (e == 'old' && y < 1800) || (e == '19' && y >= 1800 && y < 1900) || (e == '20' && y >= 1900 && y < 2000);

List<Book> filterBooks(List<Book> l, SearchFilters f) => l
    .where((b) =>
        (f.lang == 'all' || b.lang == f.lang) &&
        (f.cat == 'all' || b.cats.contains(f.cat)) &&
        (f.col == 'all' || b.col == f.col) &&
        eraOk(b.year, f.era))
    .toList();

void showFiltersSheet(BuildContext context, List<Book> Function(SearchFilters) count) {
  final s0 = AppScope.read(context);
  final f = s0.sf.copy();
  showSheet(context, (c) {
    return StatefulBuilder(builder: (c, setSt) {
      final s = AppScope.of(c);
      Widget grp(String label, String key, List<(String, String)> opts) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SheetLabel(label),
            ChoiceChips(items: opts, value: f.toMap()[key]!, onChanged: (v) => setSt(() => f.set(key, v))),
          ]);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SheetTitle(s.t('filters')),
        grp(s.t('language'), 'lang', [('all', s.t('all')), ('tg', langName('tg')), ('ru', langName('ru')), ('en', langName('en'))]),
        grp(s.t('era'), 'era', [('all', s.t('e_all')), ('old', s.t('e_old')), ('19', s.t('e_19')), ('20', s.t('e_20'))]),
        grp(s.t('section'), 'cat', [('all', s.t('all')), for (final c in cats) (c.$1, s.t('cat_${c.$1}'))]),
        grp(s.t('collection'), 'col', [('all', s.t('all')), for (final k in ['russian', 'persian', 'world', 'wisdom']) (k, s.t('col_$k'))]),
        const SizedBox(height: 22),
        Row(children: [
          Btn(s.t('reset'), kind: BtnKind.ghost, onTap: () => setSt(() {
                f
                  ..lang = 'all'
                  ..era = 'all'
                  ..cat = 'all'
                  ..col = 'all';
              })),
          const SizedBox(width: 10),
          Expanded(
            child: Btn(s.t('show', [count(f).length]), expand: true, onTap: () {
              s.sf = f;
              s.save();
              Navigator.pop(c);
            }),
          ),
        ]),
      ]);
    });
  });
}

// ---------------------------------------------------------------- notifications
void showNotifSheet(BuildContext context) {
  showSheet(context, (c) {
    final s = AppScope.of(c);
    final p = Pal.of(c);
    final pick = curatedBooks.firstWhere((b) => b.id == 'crime');
    final top = ([...curatedBooks]..sort((a, b) => b.rating.compareTo(a.rating))).first;
    Widget row(IconData ic, String t, String sub, VoidCallback onTap) => InkWell(
          onTap: () {
            Navigator.pop(c);
            onTap();
          },
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 2),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.line))),
            child: Row(children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(12)),
                child: Icon(ic, size: 18, color: p.accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t, style: sans(size: 14, w: FontWeight.w600, color: p.text)),
                  const SizedBox(height: 2),
                  Text(sub, style: sans(size: 12.5, color: p.muted)),
                ]),
              ),
              Icon(Icons.chevron_right_rounded, size: 16, color: p.faint),
            ]),
          ),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SheetTitle(s.t('notifications')),
      const SizedBox(height: 8),
      row(Icons.auto_awesome_rounded, s.t('n1t'), '${q1(s, pick.title)} — ${pick.author}', () => openBook(context, pick)),
      row(Icons.star_rounded, s.t('n2t'), '${q1(s, top.title)} — ★ ${top.rating}', () => openBook(context, top)),
      row(Icons.track_changes_rounded, s.t('n3t'), s.t('n3b', [s.goal]), () {
        s.tab = 'profile';
        s.save();
      }),
    ]);
  });
}

// ---------------------------------------------------------------- confirm
Future<bool> confirmSheet(BuildContext context, {required String q, required String body, required String yes}) async {
  final r = await showSheet<bool>(context, (c) {
    final p = Pal.of(c);
    final s = AppScope.of(c);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        width: 52,
        height: 52,
        margin: const EdgeInsets.only(top: 4, bottom: 14),
        decoration: BoxDecoration(color: p.danger.withValues(alpha: .15), borderRadius: BorderRadius.circular(16)),
        child: Icon(Icons.delete_outline_rounded, color: p.danger, size: 22),
      ),
      SheetTitle(q, sub: body),
      const SizedBox(height: 22),
      Row(children: [
        Expanded(child: Btn(s.t('cancel'), kind: BtnKind.ghost, expand: true, onTap: () => Navigator.pop(c, false))),
        const SizedBox(width: 10),
        Expanded(child: Btn(yes, kind: BtnKind.danger, expand: true, onTap: () => Navigator.pop(c, true))),
      ]),
    ]);
  });
  return r ?? false;
}

// ---------------------------------------------------------------- export quotes
String quotesText(AppState s) {
  final lines = <String>['${s.t('brand')} — ${s.t('l_notes')}', ''];
  final hs = [...s.hl]..sort((a, b) => a.ts.compareTo(b.ts));
  for (final h in hs) {
    final b = CatalogService.instance.byId(h.bid);
    if (b == null) continue;
    lines.add(q1(s, h.text));
    lines.add('— ${b.author}, ${q1(s, b.title)}, ${s.t('pageOf', [h.page + 1, s.prog[b.id]?.total ?? h.page + 1]).toLowerCase()}');
    if (h.note.isNotEmpty) lines.add('✎ ${h.note}');
    lines.add('');
  }
  return lines.join('\n');
}

void showExportSheet(BuildContext context) {
  showSheet(context, (c) {
    final s = AppScope.of(c);
    final p = Pal.of(c);
    final txt = quotesText(s);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SheetTitle(s.t('export'), sub: '${s.t('quotes')}: ${s.hl.length}'),
      Container(
        margin: const EdgeInsets.only(top: 12),
        height: 220,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(14), border: Border.all(color: p.line2)),
        child: SingleChildScrollView(
          child: SelectableText(txt, style: TextStyle(fontFamily: 'monospace', fontSize: 12.5, height: 1.55, color: p.text)),
        ),
      ),
      const SizedBox(height: 22),
      Row(children: [
        Expanded(
          child: Btn(s.t('copy'), icon: Icons.copy_rounded, kind: BtnKind.ghost, expand: true, onTap: () {
            Clipboard.setData(ClipboardData(text: txt));
            toast(context, s.t('copied'), icon: Icons.copy_rounded);
          }),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Btn('.txt', icon: Icons.ios_share_rounded, expand: true, onTap: () async {
            final dir = await getTemporaryDirectory();
            final f = File('${dir.path}/makhzan-quotes.txt');
            await f.writeAsString(txt);
            await SharePlus.instance.share(ShareParams(files: [XFile(f.path, mimeType: 'text/plain')], subject: s.t('l_notes')));
            if (context.mounted) toast(context, s.t('exported'), icon: Icons.download_done_rounded);
          }),
        ),
      ]),
    ]);
  });
}
