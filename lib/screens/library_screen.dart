import 'package:flutter/material.dart';

import '../data/models.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'sheets.dart';
import 'shared.dart';

class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Pal.of(context);
    final tab = s.libTab;
    final dls = s.dl.keys.map(s.book).whereType<Book>().toList();
    final used = s.dl.values.fold<int>(0, (a, b) => a + b);
    final readingIds = s.prog.keys.toList()..sort((a, b) => s.prog[b]!.ts.compareTo(s.prog[a]!.ts));
    final reading = readingIds.map(s.book).whereType<Book>().toList();
    final favs = s.fav.map(s.book).whereType<Book>().toList();
    final counts = {'reading': reading.length, 'dl': dls.length, 'fav': favs.length, 'notes': s.hl.length};

    Widget empty(IconData ic, String k, {bool btn = true}) => EmptyState(
          icon: ic,
          title: s.t(k),
          action: btn
              ? Btn(s.t('openCatalog'), small: true, kind: BtnKind.ghost, onTap: () {
                  s.tab = 'home';
                  s.save();
                })
              : null,
        );

    final slivers = <Widget>[];
    if (tab == 'reading') {
      slivers.add(reading.isEmpty
          ? SliverToBoxAdapter(child: empty(Icons.menu_book_outlined, 'eReading'))
          : SliverPadding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
              sliver: SliverList.separated(
                itemCount: reading.length,
                separatorBuilder: (_, _) => const SizedBox(height: 9),
                itemBuilder: (_, i) {
                  final b = reading[i];
                  final pr = s.prog[b.id]!;
                  final n = pr.total == 0 ? 1 : pr.total;
                  final pct = (pr.page + 1) / n;
                  return RowCard(
                    b,
                    extra: Row(children: [
                      Icon(Icons.bookmark_border_rounded, size: 12, color: p.accent),
                      const SizedBox(width: 4),
                      Text(s.t('pageOf', [pr.page + 1, n]), style: sans(size: 11.5, w: FontWeight.w500, color: p.accent)),
                    ]),
                    trailing: Column(mainAxisSize: MainAxisSize.min, children: [
                      Ring(value: pct, size: 40, stroke: 3.5, child: Text('${(pct * 100).round()}%', style: sans(size: 10, w: FontWeight.w700, color: p.text))),
                      const SizedBox(height: 8),
                      Btn(s.t('read'), small: true, onTap: () => openReader(context, b)),
                    ]),
                  );
                },
              ),
            ));
    } else if (tab == 'dl') {
      slivers.add(SliverToBoxAdapter(
        child: Surface(
          margin: const EdgeInsets.fromLTRB(18, 12, 18, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Text(s.t('storage'), style: sans(size: 13, color: p.muted)),
              const Spacer(),
              Text(s.t('storageUsed', [fmtBytes(used, s.ui)]), style: sans(size: 13, w: FontWeight.w600, color: p.text)),
            ]),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: Container(
                height: 8,
                color: p.surface3,
                child: Row(children: [
                  for (final b in dls)
                    Expanded(
                      flex: (s.dl[b.id]! ~/ 1024).clamp(1, 1 << 30),
                      child: Container(margin: const EdgeInsets.only(right: 2), color: Color(b.ink)),
                    ),
                  if (dls.isEmpty) const Spacer(),
                ]),
              ),
            ),
            const SizedBox(height: 9),
            Wrap(spacing: 10, runSpacing: 4, children: [
              for (final b in dls)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(width: 8, height: 8, decoration: BoxDecoration(color: Color(b.ink), borderRadius: BorderRadius.circular(2))),
                  const SizedBox(width: 5),
                  Text(b.mark.toUpperCase(), style: sans(size: 11, color: p.muted, spacing: .6)),
                ]),
            ]),
          ]),
        ),
      ));
      slivers.add(dls.isEmpty
          ? SliverToBoxAdapter(child: empty(Icons.download_rounded, 'eDl'))
          : SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              sliver: SliverList.separated(
                itemCount: dls.length,
                separatorBuilder: (_, _) => const SizedBox(height: 9),
                itemBuilder: (_, i) {
                  final b = dls[i];
                  return RowCard(
                    b,
                    extra: Row(children: [
                      Icon(Icons.check_rounded, size: 12, color: p.accent),
                      const SizedBox(width: 4),
                      Text('${fmtBytes(s.dl[b.id]!, s.ui)} · ${fmtLabel(b)}', style: sans(size: 11.5, w: FontWeight.w500, color: p.accent)),
                    ]),
                    trailing: IcBtn(Icons.delete_outline_rounded, size: 38, tip: s.t('removeDl'), onTap: () async {
                      await s.removeDownload(b.id);
                      if (context.mounted) toast(context, s.t('dlRemoved'), icon: Icons.delete_outline_rounded);
                    }),
                  );
                },
              ),
            ));
    } else if (tab == 'fav') {
      slivers.add(favs.isEmpty
          ? SliverToBoxAdapter(child: empty(Icons.favorite_border_rounded, 'eFav'))
          : SliverPadding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: .47),
                delegate: SliverChildBuilderDelegate((_, i) => GridCard(favs[i]), childCount: favs.length),
              ),
            ));
    } else {
      final hs = [...s.hl]..sort((a, b) => b.ts.compareTo(a.ts));
      if (hs.isEmpty) {
        slivers.add(SliverToBoxAdapter(child: empty(Icons.format_quote_rounded, 'eNotes', btn: false)));
      } else {
        slivers.add(SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
            child: Row(children: [
              Text('${s.t('quotes')}: ${hs.length}', style: sans(size: 12.5, color: p.muted)),
              const Spacer(),
              Btn(s.t('export'), icon: Icons.ios_share_rounded, small: true, kind: BtnKind.ghost, onTap: () => showExportSheet(context)),
            ]),
          ),
        ));
        slivers.add(SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          sliver: SliverList.separated(
            itemCount: hs.length,
            separatorBuilder: (_, _) => const SizedBox(height: 9),
            itemBuilder: (_, i) => QuoteCard(hs[i]),
          ),
        ));
      }
    }

    return CustomScrollView(slivers: [
      SliverToBoxAdapter(
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 4),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(s.t('library'), style: serif(size: 27, w: FontWeight.w700, color: p.text, height: 1.15)),
                  const SizedBox(height: 4),
                  Text(s.t('libSub'), style: sans(size: 12.5, color: p.muted)),
                ]),
              ),
              Container(
                height: 28,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: p.accentSoft,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: p.accent.withValues(alpha: .35)),
                ),
                child: Text(fmtBytes(used, s.ui), style: sans(size: 12, w: FontWeight.w700, color: p.accent)),
              ),
            ]),
          ),
        ),
      ),
      SliverToBoxAdapter(
        child: SizedBox(
          height: 50,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 4),
            children: [
              for (final x in [('reading', 'l_reading'), ('dl', 'l_dl'), ('fav', 'l_fav'), ('notes', 'l_notes')])
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: GestureDetector(
                    onTap: () {
                      s.libTab = x.$1;
                      s.touch();
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(horizontal: 13),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: tab == x.$1 ? p.text : p.surface,
                        borderRadius: BorderRadius.circular(11),
                        border: tab == x.$1 ? null : Border.all(color: p.line),
                      ),
                      child: Row(children: [
                        Text(s.t(x.$2),
                            style: sans(size: 13, w: tab == x.$1 ? FontWeight.w600 : FontWeight.w500, color: tab == x.$1 ? p.bg : p.muted)),
                        const SizedBox(width: 6),
                        Text('${counts[x.$1]}', style: sans(size: 11, color: (tab == x.$1 ? p.bg : p.muted).withValues(alpha: .65))),
                      ]),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      ...slivers,
      const SliverToBoxAdapter(child: RightsCard()),
      const SliverToBoxAdapter(child: SizedBox(height: 120)),
    ]);
  }
}
