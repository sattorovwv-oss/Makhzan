import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/repo.dart';
import '../data/sources.dart';
import '../l10n.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/cover.dart';
import 'sheets.dart';
import 'shared.dart';

class BookScreen extends StatefulWidget {
  final String bookId;
  const BookScreen({super.key, required this.bookId});
  @override
  State<BookScreen> createState() => _BookScreenState();
}

class _BookScreenState extends State<BookScreen> {
  String tab = 'about';
  List<BookPage>? chapters;

  Book get b => CatalogService.instance.byId(widget.bookId)!;

  @override
  void initState() {
    super.initState();
    chapters = BookRepo.instance.cached(widget.bookId) ?? b.local;
    // Pre-load the text while the user looks at the card → "Read" opens instantly.
    if (chapters == null && b.inApp && b.fmt != Fmt.unknown) {
      BookRepo.instance.load(b).then((c) {
        if (mounted) setState(() => chapters = c);
      }, onError: (_) {});
    }
    // Open Library: resolve the real file in the background so "Read" is instant.
    final book = b;
    if (book.fmt == Fmt.unknown && book.iaId != null) {
      ArchiveOrg.files(book.iaId!).then((f) {
        book.epubUrl = f.epub;
        book.txtUrl = f.txt;
        book.pdfUrl = f.pdf;
        book.fmt = f.epub != null ? Fmt.epub : f.txt != null ? Fmt.txt : f.pdf != null ? Fmt.pdf : Fmt.web;
        if (mounted) setState(() {});
      }).catchError((_) {});
    }
  }

  Future<void> _loadToc() async {
    if (chapters != null || !b.inApp) return;
    try {
      final c = await BookRepo.instance.load(b);
      if (mounted) setState(() => chapters = c);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Pal.of(context);
    final book = b;
    final fav = s.fav.contains(book.id);
    final dl = s.dl.containsKey(book.id);
    final dlp = s.dlProgress[book.id];
    final downloading = s.dlProgress.containsKey(book.id);
    final prog = s.prog[book.id];
    final started = prog != null && prog.page > 0;
    final readLabel = !book.inApp && book.fmt != Fmt.unknown
        ? s.t('readOnline')
        : started
            ? s.t('continueP', [prog.page + 1])
            : s.t('read');

    Widget content;
    if (tab == 'about') {
      content = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (book.descFor(s.ui).isNotEmpty)
          Text(book.descFor(s.ui), style: serif(size: 15, w: FontWeight.w400, color: p.text.withValues(alpha: .9), height: 1.65)),
        const SizedBox(height: 14),
        _meta(p, s.t('source'), book.sourceName),
        if (book.translator != null) _meta(p, s.t('translator'), book.translator!),
        if (book.rating > 0) _meta(p, s.t('rating'), '${ratingLine(s, book)} (${s.t('rs_${book.ratingSrc}')})'),
        if (book.ratingSrc == 'downloads') _meta(p, s.t('rating'), ratingLine(s, book)),
        if (book.cats.isNotEmpty) _meta(p, s.t('section'), book.cats.map((c) => s.t('cat_$c')).join(', ')),
        if (chapters != null) _meta(p, s.t('chapters'), '${chapters!.length}'),
        if (dl) _meta(p, s.t('size'), fmtBytes(s.dl[book.id]!, s.ui)),
        _meta(p, s.t('rights'), book.src == Src.supabase ? 'Makhzan Cloud' : s.t('rightsVal')),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: Btn(s.t('cite'), icon: Icons.format_quote_rounded, kind: BtnKind.ghost, expand: true, onTap: () => showCiteSheet(context, book))),
          const SizedBox(width: 10),
          Expanded(child: Btn(s.t('share'), icon: Icons.ios_share_rounded, kind: BtnKind.ghost, expand: true, onTap: () => shareBook(context, book))),
        ]),
      ]);
    } else if (tab == 'contents') {
      if (chapters == null) {
        _loadToc();
        content = Padding(
          padding: const EdgeInsets.all(30),
          child: Center(
            child: book.inApp
                ? Column(children: [
                    SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.5, color: p.accent)),
                    const SizedBox(height: 12),
                    Text(s.t('loading'), style: sans(size: 13, color: p.muted)),
                  ])
                : Text('—', style: sans(color: p.muted)),
          ),
        );
      } else {
        final cur = s.curPage(book.id);
        final bm = s.bm[book.id] ?? const <int>[];
        content = Column(children: [
          for (var i = 0; i <= chapters!.length; i++)
            InkWell(
              onTap: () => openReader(context, book, page: i),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 2),
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.line))),
                child: Row(children: [
                  Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: i == cur && prog != null ? p.accent : p.surface2, borderRadius: BorderRadius.circular(9)),
                    child: Text('${i + 1}',
                        style: sans(size: 12, w: FontWeight.w600, color: i == cur && prog != null ? p.onAccent : p.muted)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(i == 0 ? s.t('titlePage') : chapters![i - 1].title,
                          maxLines: 2, overflow: TextOverflow.ellipsis, style: sans(size: 14, w: FontWeight.w500, color: p.text)),
                      if (i > 0 && chapters![i - 1].kick.isNotEmpty)
                        Text(chapters![i - 1].kick, maxLines: 1, overflow: TextOverflow.ellipsis, style: sans(size: 11.5, color: p.muted)),
                    ]),
                  ),
                  if (bm.contains(i)) Icon(Icons.bookmark_rounded, size: 14, color: p.accent),
                  Icon(Icons.chevron_right_rounded, size: 16, color: p.faint),
                ]),
              ),
            ),
        ]);
      }
    } else {
      final all = CatalogService.instance.all;
      final sim = all
          .where((x) => x.id != book.id && ((x.col.isNotEmpty && x.col == book.col) || x.cats.any(book.cats.contains) || x.mark == book.mark))
          .take(12)
          .toList();
      content = sim.isEmpty
          ? Text('—', style: sans(color: p.muted))
          : LayoutBuilder(builder: (context, c) {
              final w = (c.maxWidth - 24) / 3;
              return Wrap(spacing: 12, runSpacing: 14, children: [
                for (final x in sim)
                  SizedBox(
                    width: w,
                    child: Tap(
                      onTap: () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => BookScreen(bookId: x.id))),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        BookCover(x, width: w),
                        const SizedBox(height: 6),
                        Text(x.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: serif(size: 12.5, color: p.text, height: 1.25)),
                        Text(x.author, maxLines: 1, overflow: TextOverflow.ellipsis, style: sans(size: 11, color: p.muted)),
                      ]),
                    ),
                  ),
              ]);
            });
    }

    return Scaffold(
      backgroundColor: p.bg,
      body: Stack(children: [
        CustomScrollView(slivers: [
          SliverToBoxAdapter(
            child: Stack(children: [
              Positioned(
                left: -40,
                right: -40,
                top: -60,
                height: 420,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      colors: [Color(book.colors[0]).withValues(alpha: .95), p.bg.withValues(alpha: 0)],
                      radius: .62,
                      center: const Alignment(0, -.1),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(24, MediaQuery.of(context).padding.top + 60, 24, 6),
                child: Column(children: [
                  Hero(tag: 'cover-${book.id}', child: BookCover(book, width: 150)),
                  const SizedBox(height: 22),
                  Text(book.title, textAlign: TextAlign.center, style: serif(size: 23, w: FontWeight.w700, color: p.text, height: 1.2)),
                  const SizedBox(height: 6),
                  Text(book.author, textAlign: TextAlign.center, style: sans(size: 14, color: p.muted)),
                  const SizedBox(height: 12),
                  Wrap(spacing: 6, runSpacing: 6, alignment: WrapAlignment.center, children: [
                    if (book.year != 0) ChipX(book.year > 0 ? '${book.year}' : '${-book.year} BC'),
                    ChipX(langName(book.lang)),
                    ChipX(fmtLabel(book), accent: true),
                    if (book.isRare) ChipX(s.t('rareBadge'), icon: Icons.diamond_outlined, accent: true),
                  ]),
                ]),
              ),
            ]),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
              child: Row(children: [
                Expanded(
                  child: Btn(readLabel,
                      icon: book.inApp || book.fmt == Fmt.unknown ? Icons.menu_book_rounded : Icons.public_rounded,
                      large: true,
                      expand: true,
                      onTap: () => openReader(context, book)),
                ),
                if (book.inApp || book.fmt == Fmt.unknown) ...[
                  const SizedBox(width: 10),
                  GestureDetector(
                    onTap: () => startDownload(context, book),
                    child: Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.line2)),
                      child: downloading
                          ? Padding(
                              padding: const EdgeInsets.all(12),
                              child: CircularProgressIndicator(value: dlp != null && dlp >= 0 ? dlp : null, strokeWidth: 3, color: p.accent, backgroundColor: p.surface3),
                            )
                          : Stack(alignment: Alignment.center, children: [
                              Icon(dl ? Icons.download_done_rounded : Icons.download_rounded, color: dl ? p.accent : p.text),
                            ]),
                    ),
                  ),
                ],
              ]),
            ),
          ),
          SliverToBoxAdapter(
            child: Surface(
              margin: const EdgeInsets.fromLTRB(18, 16, 18, 0),
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 2),
              child: Row(children: [
                _fact(p, book.year == 0 ? '—' : (book.year > 0 ? '${book.year}' : '${-book.year} BC'), s.t('year'), first: true),
                _fact(p, langName(book.lang), s.t('language')),
                _fact(p, book.rating > 0 ? '★ ${book.rating.toStringAsFixed(1)}' : (book.ratingSrc == 'downloads' ? fmtCount(book.ratings, s.ui) : '—'),
                    book.ratingSrc == 'downloads' ? s.t('rs_downloads') : s.t('rating')),
                _fact(p, dl ? fmtBytes(s.dl[book.id]!, s.ui) : fmtLabel(book), dl ? s.t('size') : s.t('format')),
              ]),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
              child: Seg(
                items: [('about', s.t('about')), ('contents', s.t('contents')), ('similar', s.t('similar'))],
                value: tab,
                onChanged: (v) => setState(() => tab = v),
              ),
            ),
          ),
          SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.fromLTRB(18, 16, 18, 40), child: content)),
          SliverToBoxAdapter(child: SizedBox(height: math.max(20, MediaQuery.of(context).padding.bottom))),
        ]),
        Positioned(
          top: MediaQuery.of(context).padding.top + 8,
          left: 16,
          right: 16,
          child: Row(children: [
            IcBtn(Icons.chevron_left_rounded, glass: true, tip: s.t('back'), onTap: () => Navigator.of(context).pop()),
            const Spacer(),
            IcBtn(Icons.ios_share_rounded, glass: true, size: 40, tip: s.t('share'), onTap: () => shareBook(context, book)),
            const SizedBox(width: 8),
            IcBtn(fav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                glass: true, on: fav, tip: s.t('l_fav'), onTap: () => toggleFav(context, book)),
          ]),
        ),
      ]),
    );
  }

  Widget _meta(Pal p, String k, String v) => Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.line))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(k, style: sans(size: 13, color: p.muted)),
          const SizedBox(width: 12),
          Expanded(child: Text(v, textAlign: TextAlign.right, style: sans(size: 13, w: FontWeight.w600, color: p.text))),
        ]),
      );

  Widget _fact(Pal p, String v, String k, {bool first = false}) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(border: first ? null : Border(left: BorderSide(color: p.line))),
          child: Column(children: [
            Text(v, maxLines: 1, overflow: TextOverflow.ellipsis, style: sans(size: 13.5, w: FontWeight.w600, color: p.text)),
            const SizedBox(height: 2),
            Text(k, maxLines: 1, overflow: TextOverflow.ellipsis, style: sans(size: 11, color: p.muted)),
          ]),
        ),
      );
}
