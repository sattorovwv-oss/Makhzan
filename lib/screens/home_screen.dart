import 'package:flutter/material.dart';

import '../data/catalog.dart';
import '../data/models.dart';
import '../data/sources.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/cover.dart';
import 'sheets.dart';
import 'shared.dart';

List<Book> sortBooks(List<Book> l, String s) {
  final a = [...l];
  switch (s) {
    case 'rating':
      a.sort((x, y) => (y.rating * 1e7 + y.ratings).compareTo(x.rating * 1e7 + x.ratings));
    case 'old':
      a.sort((x, y) => x.year.compareTo(y.year));
    case 'new':
      a.sort((x, y) => y.year.compareTo(x.year));
    case 'title':
      a.sort((x, y) => x.title.toLowerCase().compareTo(y.title.toLowerCase()));
  }
  return a;
}

/// Opens the search tab with a collection / section filter.
void openCollection(AppState s, {String col = 'all', String cat = 'all'}) {
  s.sf = SearchFilters(col: col, cat: cat);
  s.q = '';
  s.tab = 'search';
  s.save();
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final svc = CatalogService.instance;
    return ListenableBuilder(
      listenable: svc,
      builder: (context, _) {
        final p = Pal.of(context);
        final all = svc.all;
        final list = all.where((b) => s.fl == 'all' || b.lang == s.fl).toList();
        final sorted = sortBooks(list, s.sort);
        final pick = list.where((b) => b.featured).firstOrNull ?? (list.isNotEmpty ? list.first : null);
        final ids = s.prog.keys.toList()..sort((a, b) => s.prog[b]!.ts.compareTo(s.prog[a]!.ts));
        final cont = ids.map(s.book).whereType<Book>().where((b) {
          final pr = s.prog[b.id]!;
          return pr.total == 0 || pr.page < pr.total - 1;
        }).firstOrNull;
        final h = DateTime.now().hour;
        final g = h < 5 ? s.t('gn') : h < 12 ? s.t('gm') : h < 18 ? s.t('gd') : h < 23 ? s.t('ge') : s.t('gn');
        final tm = s.minsOn(todayKey()).floor();

        final cols = <(String, String, List<Book>)>[
          if (svc.supabase.isNotEmpty) ('cloud', s.t('col_cloud'), svc.supabase),
          for (final c in ['russian', 'persian', 'world', 'wisdom']) (c, s.t('col_$c'), curatedBooks.where((b) => b.col == c).toList()),
          if (svc.gutendex.isNotEmpty) ('gutendex', s.t('col_gutendex'), svc.gutendex),
          for (final e in svc.olCollections.entries) (e.key, s.t('col_${e.key}'), e.value),
        ];

        return CustomScrollView(slivers: [
          SliverToBoxAdapter(
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 6),
                child: Row(children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: p.accentSoft,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: p.accent.withValues(alpha: .45)),
                    ),
                    child: Icon(Icons.auto_stories_rounded, size: 19, color: p.accent),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(s.t('brand'), style: serif(size: 22, w: FontWeight.w700, color: p.text, height: 1.1)),
                      const SizedBox(height: 3),
                      Text(s.t('appSub').toUpperCase(), style: sans(size: 10.5, w: FontWeight.w500, color: p.muted, spacing: 1.5)),
                    ]),
                  ),
                  IcBtn(Icons.notifications_none_rounded, dot: !s.notifSeen, tip: s.t('notifications'), onTap: () {
                    s.notifSeen = true;
                    s.save();
                    showNotifSheet(context);
                  }),
                  const SizedBox(width: 8),
                  IcBtn(Icons.search_rounded, tip: s.t('search'), onTap: () {
                    s.tab = 'search';
                    s.save();
                  }),
                ]),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Surface(
              margin: const EdgeInsets.fromLTRB(18, 10, 18, 12),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              radius: 16,
              onTap: () {
                s.tab = 'profile';
                s.save();
              },
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(g, style: serif(size: 16, color: p.text)),
                    const SizedBox(height: 2),
                    Text(s.t('todayGoal', [tm, s.goal]), style: sans(size: 12, color: p.muted)),
                  ]),
                ),
                Ring(value: tm / s.goal, size: 40, stroke: 4, child: Icon(Icons.local_fire_department_rounded, size: 16, color: p.accent)),
              ]),
            ),
          ),
          if (cont != null)
            SliverToBoxAdapter(
              child: Surface(
                margin: const EdgeInsets.fromLTRB(18, 0, 18, 4),
                padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
                onTap: () => openReader(context, cont),
                child: Row(children: [
                  BookCover(cont, width: 52),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Eyebrow(s.t('continueReading'), dot: false),
                      const SizedBox(height: 3),
                      Text(cont.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: serif(size: 15.5, color: p.text)),
                      Text(cont.author, maxLines: 1, overflow: TextOverflow.ellipsis, style: sans(size: 12.5, color: p.muted)),
                      const SizedBox(height: 8),
                      Builder(builder: (_) {
                        final pr = s.prog[cont.id]!;
                        final n = pr.total == 0 ? 1 : pr.total;
                        return Column(children: [
                          ProgressBar((pr.page + 1) / n),
                          const SizedBox(height: 5),
                          Row(children: [
                            Text(s.t('pageOf', [pr.page + 1, n]), style: sans(size: 11.5, color: p.muted)),
                            const Spacer(),
                            Text('${((pr.page + 1) / n * 100).round()}%', style: sans(size: 11.5, color: p.muted)),
                          ]),
                        ]);
                      }),
                    ]),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(color: p.accent, shape: BoxShape.circle),
                    child: Icon(Icons.play_arrow_rounded, color: p.onAccent),
                  ),
                ]),
              ),
            ),
          SliverPersistentHeader(
            pinned: true,
            delegate: _StickySeg(
              child: Container(
                color: p.bg,
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 8),
                child: Seg(
                  items: [('all', s.t('all')), ('tg', langName('tg')), ('ru', langName('ru')), ('en', langName('en'))],
                  value: s.fl,
                  onChanged: (v) {
                    s.fl = v;
                    s.save();
                  },
                ),
              ),
            ),
          ),
          if (pick != null) SliverToBoxAdapter(child: _Hero(pick)),
          SliverToBoxAdapter(
            child: H2Row(s.t('rareTitle'),
                trailing: svc.supabase.isEmpty
                    ? null
                    : Text(s.t('booksN', [svc.supabase.length]), style: sans(size: 12.5, w: FontWeight.w600, color: p.accent))),
          ),
          SliverToBoxAdapter(
            child: svc.supabase.isEmpty
                ? (svc.loading ? const _ShelfSkeleton() : const _RarePlaceholder())
                : _Shelf(books: _langOr(svc.supabase, s.fl)),
          ),
          SliverToBoxAdapter(child: _OnlineHeader(lang: s.fl)),
          SliverToBoxAdapter(child: _OnlineShelf(lang: s.fl)),
          SliverToBoxAdapter(child: H2Row(s.t('collections'))),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 196,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 18),
                itemCount: cols.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, i) {
                  final c = cols[i];
                  return Surface(
                    onTap: () => openCollection(s, col: c.$1),
                    padding: const EdgeInsets.all(14),
                    child: SizedBox(
                      width: 176,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        SizedBox(
                          height: 100,
                          child: Stack(clipBehavior: Clip.none, children: [
                            for (final (j, b) in c.$3.take(3).indexed)
                              Positioned(
                                left: 6.0 + j * 46,
                                bottom: j == 1 ? 4 : 0,
                                child: Transform.rotate(
                                  angle: j == 0 ? -.14 : (j == 2 ? .14 : 0),
                                  child: BookCover(b, width: 58),
                                ),
                              ),
                          ]),
                        ),
                        const SizedBox(height: 12),
                        Text(c.$2, maxLines: 2, overflow: TextOverflow.ellipsis, style: sans(size: 14, w: FontWeight.w600, color: p.text, height: 1.3)),
                        const Spacer(),
                        Text(s.t('booksN', [c.$3.length]), style: sans(size: 12, color: p.muted)),
                      ]),
                    ),
                  );
                },
              ),
            ),
          ),
          SliverToBoxAdapter(child: H2Row(s.t('sections'))),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 18),
                itemCount: cats.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, i) => Tap(
                  onTap: () => openCollection(s, cat: cats[i].$1),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.line)),
                    child: Row(children: [
                      Icon(cats[i].$2, size: 16, color: p.accent),
                      const SizedBox(width: 8),
                      Text(s.t('cat_${cats[i].$1}'), style: sans(size: 13, w: FontWeight.w500, color: p.text)),
                    ]),
                  ),
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: H2Row(
              s.t('archive'),
              trailing: Row(children: [
                if (svc.loading)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: p.accent)),
                  ),
                Text(s.t('booksN', [list.length]), style: sans(size: 12.5, w: FontWeight.w600, color: p.accent)),
                const SizedBox(width: 8),
                _miniIc(p, Icons.sort_rounded, () => showSortSheet(context)),
                const SizedBox(width: 6),
                _miniIc(p, s.view == 'grid' ? Icons.view_agenda_outlined : Icons.grid_view_rounded, () {
                  s.view = s.view == 'grid' ? 'list' : 'grid';
                  s.save();
                }),
              ]),
            ),
          ),
          if (s.view == 'grid')
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: .47),
                delegate: SliverChildBuilderDelegate((_, i) => GridCard(sorted[i]), childCount: sorted.length),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              sliver: SliverList.separated(
                itemCount: sorted.length,
                separatorBuilder: (_, _) => const SizedBox(height: 9),
                itemBuilder: (_, i) => RowCard(sorted[i]),
              ),
            ),
          const SliverToBoxAdapter(child: RightsCard()),
          const SliverToBoxAdapter(child: SizedBox(height: 120)),
        ]);
      },
    );
  }

  Widget _miniIc(Pal p, IconData ic, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(10), border: Border.all(color: p.line)),
          child: Icon(ic, size: 17, color: p.muted),
        ),
      );
}

class _Hero extends StatelessWidget {
  final Book b;
  const _Hero(this.b);
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Pal.of(context);
    final started = s.prog.containsKey(b.id);
    return Surface(
      margin: const EdgeInsets.fromLTRB(18, 6, 18, 0),
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Eyebrow(s.t('weekPick'))),
          ChipX('${langName(b.lang)} · ${fmtLabel(b)}'),
        ]),
        const SizedBox(height: 14),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          GestureDetector(onTap: () => openBook(context, b), child: BookCover(b, width: 96)),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(b.title, style: serif(size: 18, w: FontWeight.w700, color: p.text, height: 1.25)),
              const SizedBox(height: 4),
              Text('${b.author}${b.year > 0 ? ' · ${b.year}' : ''}', style: sans(size: 12.5, color: p.muted)),
              if (b.rating > 0) ...[
                const SizedBox(height: 4),
                Text(ratingLine(s, b), style: sans(size: 12, w: FontWeight.w600, color: p.accent)),
              ],
              const SizedBox(height: 8),
              Text(b.descFor(s.ui), maxLines: 3, overflow: TextOverflow.ellipsis, style: sans(size: 12.5, color: p.muted, height: 1.5)),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                Btn(started ? s.t('continue') : s.t('read'), trailing: Icons.arrow_forward_rounded, small: true, onTap: () => openReader(context, b)),
                Btn(s.t('more'), small: true, kind: BtnKind.ghost, onTap: () => openBook(context, b)),
              ]),
            ]),
          ),
        ]),
      ]),
    );
  }
}

class _StickySeg extends SliverPersistentHeaderDelegate {
  final Widget child;
  _StickySeg({required this.child});
  @override
  double get minExtent => 60;
  @override
  double get maxExtent => 60;
  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) => SafeArea(bottom: false, top: false, child: child);
  @override
  bool shouldRebuild(covariant _StickySeg oldDelegate) => true;
}

List<Book> _langOr(List<Book> l, String lang) {
  final f = l.where((b) => lang == 'all' || b.lang == lang).toList();
  return f.isEmpty ? l : f;
}

class _OnlineHeader extends StatelessWidget {
  final String lang;
  const _OnlineHeader({required this.lang});
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Pal.of(context);
    final svc = CatalogService.instance;
    WidgetsBinding.instance.addPostFrameCallback((_) => svc.loadOnline(lang));
    return H2Row(s.t('onlineTitle'),
        trailing: svc.onlineLoading(lang)
            ? SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: p.accent))
            : Text('Gutenberg · Open Library', style: sans(size: 11.5, color: p.faint)));
  }
}

class _OnlineShelf extends StatelessWidget {
  final String lang;
  const _OnlineShelf({required this.lang});
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Pal.of(context);
    final svc = CatalogService.instance;
    final l = svc.online[lang] ?? const <Book>[];
    if (l.isNotEmpty) return _Shelf(books: l);
    if (svc.onlineLoading(lang) || !svc.online.containsKey(lang)) return const _ShelfSkeleton();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Surface(
        child: Row(children: [
          Icon(Icons.cloud_off_rounded, size: 18, color: p.muted),
          const SizedBox(width: 10),
          Expanded(child: Text(s.t('onlineEmpty'), style: sans(size: 13, color: p.muted))),
          GestureDetector(
            onTap: () {
              svc.online.remove(lang);
              svc.loadOnline(lang);
            },
            child: Icon(Icons.refresh_rounded, color: p.accent),
          ),
        ]),
      ),
    );
  }
}

/// Horizontal row of covers with title / author.
class _Shelf extends StatelessWidget {
  final List<Book> books;
  const _Shelf({required this.books});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final s = AppScope.of(context);
    return SizedBox(
      height: 222,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        itemCount: books.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, i) {
          final b = books[i];
          return Tap(
            onTap: () => openBook(context, b),
            child: SizedBox(
              width: 108,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Stack(children: [
                  BookCover(b, width: 108),
                  if (b.isRare)
                    Positioned(
                      top: 6,
                      left: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                        decoration: BoxDecoration(gradient: LinearGradient(colors: [p.accent2, p.accent]), borderRadius: BorderRadius.circular(6)),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.diamond_outlined, size: 10, color: p.onAccent),
                          const SizedBox(width: 3),
                          Text(s.t('rareBadge'), style: sans(size: 9.5, w: FontWeight.w700, color: p.onAccent)),
                        ]),
                      ),
                    ),
                ]),
                const SizedBox(height: 7),
                Text(b.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: serif(size: 12.5, color: p.text, height: 1.25)),
                Text(b.author, maxLines: 1, overflow: TextOverflow.ellipsis, style: sans(size: 11, color: p.muted)),
              ]),
            ),
          );
        },
      ),
    );
  }
}

class _ShelfSkeleton extends StatelessWidget {
  const _ShelfSkeleton();
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return SizedBox(
      height: 222,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        itemCount: 4,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (_, _) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(width: 108, height: 162, decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(8))),
          const SizedBox(height: 8),
          Container(width: 90, height: 10, decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(4))),
          const SizedBox(height: 6),
          Container(width: 60, height: 8, decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(4))),
        ]),
      ),
    );
  }
}

/// Shown while the Supabase `books` table is empty or unreachable.
class _RarePlaceholder extends StatelessWidget {
  const _RarePlaceholder();
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final s = AppScope.of(context);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 18),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.accent.withValues(alpha: .35)),
        gradient: LinearGradient(colors: [p.accentSoft, p.surface], begin: Alignment.topLeft, end: Alignment.bottomRight),
      ),
      child: Row(children: [
        SizedBox(
          width: 74,
          height: 84,
          child: Stack(children: [
            Positioned(left: 0, top: 10, child: Transform.rotate(angle: -.12, child: BookCover(curatedBooks.firstWhere((b) => b.id == 'anthology_tg'), width: 44))),
            Positioned(right: 0, top: 0, child: Transform.rotate(angle: .1, child: BookCover(curatedBooks.firstWhere((b) => b.id == 'masnavi'), width: 44))),
          ]),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(s.t('rareEmpty'), style: serif(size: 15.5, color: p.text)),
            const SizedBox(height: 4),
            Text(s.t('rareEmptyHint'), style: sans(size: 12, color: p.muted, height: 1.45)),
          ]),
        ),
      ]),
    );
  }
}
