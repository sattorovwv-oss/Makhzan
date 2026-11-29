import 'dart:async';

import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../data/catalog.dart';
import '../data/models.dart';
import '../data/repo.dart';
import '../data/sources.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/cover.dart';
import 'home_screen.dart';
import 'sheets.dart';
import 'shared.dart';

const _popular = ['Достоевский', 'Толстой', 'Хайём', 'Rumi', 'Austen', 'Sherlock', '1866'];

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _Hit {
  final Book b;
  final int page;
  final String before, match, after;
  _Hit(this.b, this.page, this.before, this.match, this.after);
}

class _SearchScreenState extends State<SearchScreen> {
  final ctrl = TextEditingController();
  final focus = FocusNode();
  Timer? _deb;
  String _remoteQ = '';
  List<Book> remote = [];
  bool remoteLoading = false;
  List<_Hit> hits = [];
  final SpeechToText _stt = SpeechToText();
  bool listening = false;

  @override
  void dispose() {
    _deb?.cancel();
    ctrl.dispose();
    focus.dispose();
    _stt.stop();
    super.dispose();
  }

  void _onQuery(AppState s, String v) {
    s.q = v;
    s.touch();
    _deb?.cancel();
    _deb = Timer(const Duration(milliseconds: 600), () => _runRemote(s));
  }

  Future<void> _runRemote(AppState s) async {
    final q = s.q.trim();
    if (q == _remoteQ) return;
    _remoteQ = q;
    if (q.length < 2) {
      setState(() {
        remote = [];
        hits = [];
      });
      return;
    }
    setState(() => remoteLoading = true);
    final lang = s.sf.lang;
    final results = await CatalogService.instance.searchRemote(q, lang: lang);
    final h = q.length >= 3 ? await _textHits(s, q) : <_Hit>[];
    if (!mounted || _remoteQ != q) return;
    setState(() {
      remote = results;
      hits = h;
      remoteLoading = false;
    });
  }

  /// Full-text search inside downloaded books.
  Future<List<_Hit>> _textHits(AppState s, String q) async {
    final nq = norm(q);
    final out = <_Hit>[];
    for (final id in s.dl.keys) {
      final b = s.book(id);
      if (b == null) continue;
      final pages = await BookRepo.instance.diskPages(id);
      if (pages == null) continue;
      for (var pi = 0; pi < pages.length && out.length < 12; pi++) {
        for (final bl in pages[pi].blocks) {
          final txt = bl.text;
          final i = norm(txt).indexOf(nq);
          if (i < 0) continue;
          final st = (i - 36).clamp(0, txt.length);
          final en = (i + q.length + 60).clamp(0, txt.length);
          out.add(_Hit(b, pi + 1, '${st > 0 ? '…' : ''}${txt.substring(st, i)}', txt.substring(i, i + q.length),
              '${txt.substring(i + q.length, en)}${en < txt.length ? '…' : ''}'));
          break;
        }
      }
    }
    return out;
  }

  Future<void> _voice(AppState s) async {
    if (listening) {
      await _stt.stop();
      setState(() => listening = false);
      return;
    }
    final ok = await _stt.initialize(onError: (_) {
      if (mounted) setState(() => listening = false);
    }, onStatus: (st) {
      if ((st == 'done' || st == 'notListening') && mounted) {
        setState(() => listening = false);
        if (s.q.trim().isNotEmpty) s.addRecent(s.q);
      }
    });
    if (!ok) {
      if (mounted) toast(context, s.t('voiceNA'), icon: Icons.mic_off_rounded);
      return;
    }
    setState(() => listening = true);
    if (mounted) toast(context, s.t('listening'), icon: Icons.mic_rounded);
    await _stt.listen(
      localeId: s.ui == 'en' ? 'en_US' : 'ru_RU',
      onResult: (r) {
        ctrl.text = r.recognizedWords;
        _onQuery(s, r.recognizedWords);
      },
    );
  }

  List<Book> _base(AppState s) {
    final svc = CatalogService.instance;
    final col = s.sf.col;
    if (col == 'cloud') return svc.supabase;
    if (col == 'gutendex') return svc.gutendex;
    if (col.startsWith('ol_')) return svc.olCollections[col] ?? const [];
    return CatalogService.dedupe([...svc.all, ...svc.olCollections.values.expand((e) => e)]);
  }

  List<Book> _local(AppState s) {
    final f = s.sf.copy();
    final remoteCol = f.col == 'cloud' || f.col == 'gutendex' || f.col.startsWith('ol_');
    if (remoteCol) f.col = 'all';
    final q = norm(s.q.trim());
    return filterBooks(_base(s), f).where((b) {
      if (q.isEmpty) return true;
      final hay = norm([b.title, b.author, b.year, langName(b.lang), b.kw, b.cats.map((c) => s.t('cat_$c')).join(' ')].join(' '));
      return hay.contains(q);
    }).toList();
  }

  String _filterLabel(AppState s, String k, String v) => switch (k) {
        'lang' => langName(v),
        'era' => s.t('e_$v'),
        'cat' => s.t('cat_$v'),
        _ => s.t('col_$v'),
      };

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Pal.of(context);
    if (ctrl.text != s.q) ctrl.text = s.q;
    final active = s.sf.toMap().entries.where((e) => e.value != 'all').toList();
    final q = norm(s.q.trim());
    final idle = q.isEmpty && active.isEmpty;

    return ListenableBuilder(
      listenable: CatalogService.instance,
      builder: (context, _) {
        final local = idle ? const <Book>[] : sortBooks(_local(s), s.sort);
        final localIds = local.map((b) => b.id).toSet();
        final rem = q.isEmpty ? const <Book>[] : filterBooks(remote, s.sf.copy()..col = 'all').where((b) => !localIds.contains(b.id)).toList();
        return CustomScrollView(slivers: [
          SliverToBoxAdapter(
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 2),
                child: Text(s.t('searchT'), style: serif(size: 27, w: FontWeight.w700, color: p.text, height: 1.15)),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
              child: Row(children: [
                Expanded(
                  child: Container(
                    height: 46,
                    padding: const EdgeInsets.only(left: 12, right: 6),
                    decoration: BoxDecoration(
                      color: p.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: p.accent.withValues(alpha: .5), width: 1.5),
                    ),
                    child: Row(children: [
                      Icon(Icons.search_rounded, size: 18, color: p.muted),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: ctrl,
                          focusNode: focus,
                          textInputAction: TextInputAction.search,
                          style: sans(size: 14.5, color: p.text),
                          decoration: InputDecoration(
                            isDense: true,
                            border: InputBorder.none,
                            hintText: s.t('searchPh'),
                            hintStyle: sans(size: 14.5, color: p.faint),
                          ),
                          onChanged: (v) => _onQuery(s, v),
                          onSubmitted: (v) {
                            s.addRecent(v);
                            _deb?.cancel();
                            _runRemote(s);
                          },
                        ),
                      ),
                      if (s.q.isNotEmpty)
                        GestureDetector(
                          onTap: () {
                            ctrl.clear();
                            _onQuery(s, '');
                            focus.requestFocus();
                          },
                          child: Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(color: p.surface2, shape: BoxShape.circle),
                            child: Icon(Icons.close_rounded, size: 15, color: p.muted),
                          ),
                        ),
                    ]),
                  ),
                ),
                const SizedBox(width: 8),
                _sq(p, Icons.mic_none_rounded, () => _voice(s), on: listening),
                const SizedBox(width: 8),
                Stack(children: [
                  _sq(p, Icons.tune_rounded, () => showFiltersSheet(context, (f) => filterBooks(_base(s), f))),
                  if (active.isNotEmpty)
                    Positioned(top: 10, right: 11, child: Container(width: 8, height: 8, decoration: BoxDecoration(color: p.accent, shape: BoxShape.circle))),
                ]),
              ]),
            ),
          ),
          if (active.isNotEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
                child: Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final e in active)
                    GestureDetector(
                      onTap: () {
                        s.sf.set(e.key, 'all');
                        s.save();
                      },
                      child: Container(
                        height: 28,
                        padding: const EdgeInsets.only(left: 10, right: 6),
                        decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(9)),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Text(_filterLabel(s, e.key, e.value), style: sans(size: 12, w: FontWeight.w600, color: p.accent)),
                          const SizedBox(width: 4),
                          Icon(Icons.close_rounded, size: 13, color: p.accent),
                        ]),
                      ),
                    ),
                ]),
              ),
            ),
          if (idle) ..._idle(s, p) else ..._results(s, p, local, rem, q),
          const SliverToBoxAdapter(child: SizedBox(height: 120)),
        ]);
      },
    );
  }

  Widget _sq(Pal p, IconData ic, VoidCallback onTap, {bool on = false}) => GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: on ? p.accent : p.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: p.line),
            boxShadow: on ? [BoxShadow(color: p.accent.withValues(alpha: .5), blurRadius: 14)] : null,
          ),
          child: Icon(ic, size: 19, color: on ? p.onAccent : p.text),
        ),
      );

  Widget _qchip(Pal p, IconData ic, String text, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(11), border: Border.all(color: p.line)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(ic, size: 14, color: p.faint),
            const SizedBox(width: 6),
            Text(text, style: sans(size: 13, color: p.text)),
          ]),
        ),
      );

  void _setQ(AppState s, String v) {
    ctrl.text = v;
    s.addRecent(v);
    _onQuery(s, v);
    _deb?.cancel();
    _runRemote(s);
  }

  List<Widget> _idle(AppState s, Pal p) => [
        if (s.recent.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: H2Row(s.t('recent'),
                trailing: GestureDetector(
                  onTap: () {
                    s.recent = [];
                    s.save();
                  },
                  child: Text(s.t('clear'), style: sans(size: 12.5, w: FontWeight.w600, color: p.accent)),
                )),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Wrap(spacing: 8, runSpacing: 8, children: [for (final r in s.recent) _qchip(p, Icons.history_rounded, r, () => _setQ(s, r))]),
            ),
          ),
        ],
        SliverToBoxAdapter(child: H2Row(s.t('popular'))),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Wrap(spacing: 8, runSpacing: 8, children: [for (final r in _popular) _qchip(p, Icons.search_rounded, r, () => _setQ(s, r))]),
          ),
        ),
        SliverToBoxAdapter(child: H2Row(s.t('browse'))),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 10, crossAxisSpacing: 10, mainAxisExtent: 64),
            delegate: SliverChildBuilderDelegate((context, i) {
              final c = cats[i];
              final n = CatalogService.instance.all.where((b) => b.cats.contains(c.$1)).length;
              return Surface(
                radius: 16,
                padding: const EdgeInsets.all(12),
                onTap: () => openCollection(s, cat: c.$1),
                child: Row(children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(12)),
                    child: Icon(c.$2, size: 18, color: p.accent),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text(s.t('cat_${c.$1}'), maxLines: 1, overflow: TextOverflow.ellipsis, style: sans(size: 13.5, w: FontWeight.w600, color: p.text)),
                      Text(s.t('booksN', [n]), style: sans(size: 11.5, color: p.muted)),
                    ]),
                  ),
                ]),
              );
            }, childCount: cats.length),
          ),
        ),
        SliverToBoxAdapter(child: H2Row(s.t('collections'))),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final k in ['russian', 'persian', 'world', 'wisdom'])
                _qchip(p, Icons.collections_bookmark_outlined, s.t('col_$k'), () => openCollection(s, col: k)),
              for (final k in CatalogService.instance.olCollections.keys)
                _qchip(p, Icons.public_rounded, s.t('col_$k'), () => openCollection(s, col: k)),
            ]),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 22, 18, 0),
            child: Text('${curatedBooks.length}+ · Supabase · Gutendex · Open Library', style: sans(size: 11.5, color: p.faint)),
          ),
        ),
      ];

  List<Widget> _results(AppState s, Pal p, List<Book> local, List<Book> rem, String q) {
    final nothing = local.isEmpty && rem.isEmpty && hits.isEmpty && !remoteLoading;
    return [
      if (nothing)
        SliverToBoxAdapter(
          child: EmptyState(
            icon: Icons.search_off_rounded,
            title: s.t('nothing'),
            hint: s.t('nothingHint'),
            action: s.sf.any
                ? Btn(s.t('reset'), small: true, kind: BtnKind.ghost, onTap: () {
                    s.sf = SearchFilters();
                    s.save();
                  })
                : null,
          ),
        ),
      if (local.isNotEmpty) ...[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
            child: Text(s.t('found', [local.length]), style: sans(size: 12, color: p.muted)),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          sliver: SliverList.separated(
            itemCount: local.length,
            separatorBuilder: (_, _) => const SizedBox(height: 9),
            itemBuilder: (_, i) => RowCard(local[i], q: q, onTap: () {
              if (s.q.trim().isNotEmpty) s.addRecent(s.q);
              openBook(context, local[i]);
            }),
          ),
        ),
      ],
      if (q.length >= 2)
        SliverToBoxAdapter(
          child: H2Row(s.t('globalResults'),
              trailing: remoteLoading
                  ? SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: p.accent))
                  : Text('${rem.length}', style: sans(size: 12.5, w: FontWeight.w600, color: p.accent))),
        ),
      if (remoteLoading && rem.isEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Text(s.t('searching'), style: sans(size: 13, color: p.muted)),
          ),
        ),
      if (rem.isNotEmpty)
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          sliver: SliverList.separated(
            itemCount: rem.length,
            separatorBuilder: (_, _) => const SizedBox(height: 9),
            itemBuilder: (_, i) {
              final b = rem[i];
              return RowCard(b, q: q, onTap: () {
                s.addRecent(s.q);
                openBook(context, b);
              },
                  extra: Wrap(spacing: 6, runSpacing: 4, children: [
                    ChipX(b.src == Src.supabase ? 'Cloud' : b.src == Src.gutendex ? 'Gutenberg' : 'Open Library', accent: true),
                    if (b.rating > 0) ChipX('★ ${b.rating.toStringAsFixed(1)}'),
                    if (b.src == Src.openlibrary && b.kw == 'public') ChipX('EPUB/TXT', icon: Icons.check_rounded),
                    if (b.src == Src.openlibrary && b.kw != 'public') ChipX(s.t('readOnline'), icon: Icons.public_rounded),
                  ]));
            },
          ),
        ),
      if (hits.isNotEmpty) ...[
        SliverToBoxAdapter(
          child: H2Row(s.t('inText'), trailing: Text('${hits.length}', style: sans(size: 12.5, w: FontWeight.w600, color: p.accent))),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          sliver: SliverList.separated(
            itemCount: hits.length,
            separatorBuilder: (_, _) => const SizedBox(height: 9),
            itemBuilder: (_, i) {
              final h = hits[i];
              return Surface(
                radius: 16,
                padding: const EdgeInsets.all(12),
                onTap: () {
                  s.addRecent(s.q);
                  openReader(context, h.b, page: h.page);
                },
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  BookCover(h.b, width: 46),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(h.b.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: serif(size: 14.5, color: p.text)),
                      Text(s.t('pageOf', [h.page + 1, s.prog[h.b.id]?.total ?? h.page + 1]), style: sans(size: 12, color: p.muted)),
                      const SizedBox(height: 6),
                      Text.rich(
                        TextSpan(style: serif(size: 13, w: FontWeight.w400, color: p.muted, height: 1.5), children: [
                          TextSpan(text: h.before),
                          TextSpan(text: h.match, style: TextStyle(backgroundColor: p.accent.withValues(alpha: .3), color: p.text)),
                          TextSpan(text: h.after),
                        ]),
                      ),
                    ]),
                  ),
                ]),
              );
            },
          ),
        ),
      ] else if (q.length >= 3 && s.dl.isNotEmpty == false)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
            child: Text(s.t('inTextHint'), style: sans(size: 12, color: p.faint)),
          ),
        ),
    ];
  }
}
