import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/auth.dart';
import '../data/models.dart';
import '../data/repo.dart';
import '../data/sources.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/cover.dart';
import 'book_screen.dart';
import 'pro_screen.dart';
import 'reader_screen.dart';

// ---------------------------------------------------------------------------
// Navigation / actions
// ---------------------------------------------------------------------------
void openBook(BuildContext context, Book b) {
  CatalogService.instance.register(b);
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => BookScreen(bookId: b.id)));
}

Future<void> openExternal(BuildContext context, String url) async {
  final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) toast(context, url, icon: Icons.link_rounded);
}

/// Opens the 3D reader. Books that only have a PDF / web reader are opened
/// externally (after checking archive.org for real files).
Future<void> openReader(BuildContext context, Book b, {int? page}) async {
  final s = AppScope.read(context);
  if (b.isRare && !AuthService.instance.isPro) {
    return requirePro(context, () => openReader(context, b, page: page));
  }
  CatalogService.instance.register(b);
  s.remember(b);
  if (b.fmt == Fmt.pdf && b.pdfUrl != null) {
    toast(context, s.t('pdfOnly'), icon: Icons.picture_as_pdf_outlined);
    return openExternal(context, b.pdfUrl!);
  }
  if (b.fmt == Fmt.web) {
    toast(context, s.t('webOnly'), icon: Icons.public_rounded);
    return openExternal(context, b.url);
  }
  if (b.fmt == Fmt.unknown && b.iaId != null) {
    toast(context, s.t('checking'), icon: Icons.manage_search_rounded);
    try {
      final f = await ArchiveOrg.files(b.iaId!);
      b.epubUrl = f.epub;
      b.txtUrl = f.txt;
      b.pdfUrl = f.pdf;
      b.fmt = f.epub != null ? Fmt.epub : f.txt != null ? Fmt.txt : f.pdf != null ? Fmt.pdf : Fmt.web;
      s.remember(b);
      s.touch();
    } catch (_) {
      if (context.mounted) toast(context, s.t('dlFail'), icon: Icons.wifi_off_rounded);
      return;
    }
    if (!context.mounted) return;
    if (!b.inApp) return openReader(context, b, page: page);
  }
  if (page != null) {
    final total = s.prog[b.id]?.total ?? 0;
    s.setPage(b.id, page, total);
  } else if (!s.prog.containsKey(b.id)) {
    s.setPage(b.id, 0, 0);
  } else {
    s.setPage(b.id, s.curPage(b.id), s.prog[b.id]!.total);
  }
  await Navigator.of(context).push(BookOpenRoute(book: b));
}

Future<void> startDownload(BuildContext context, Book b) async {
  final s = AppScope.read(context);
  if (s.dlProgress.containsKey(b.id)) return;
  if (s.dl.containsKey(b.id)) {
    await s.removeDownload(b.id);
    if (context.mounted) toast(context, s.t('dlRemoved'), icon: Icons.delete_outline_rounded);
    return;
  }
  if (!AuthService.instance.isPro) {
    return requirePro(context, () => startDownload(context, b));
  }
  if (s.wifiOnly) {
    final c = await Connectivity().checkConnectivity();
    if (!c.contains(ConnectivityResult.wifi) && !c.contains(ConnectivityResult.ethernet)) {
      if (context.mounted) toast(context, s.t('wifi'), icon: Icons.wifi_rounded);
      return;
    }
  }
  try {
    final ok = await s.startDownload(b);
    if (!context.mounted) return;
    toast(context, ok ? s.t('dlDone') : s.t('dlFail'), icon: ok ? Icons.download_done_rounded : Icons.wifi_off_rounded);
  } on ExternalOnly catch (e) {
    if (!context.mounted) return;
    toast(context, b.fmt == Fmt.pdf ? s.t('pdfOnly') : s.t('webOnly'), icon: Icons.public_rounded);
    openExternal(context, e.url);
  }
}

void toggleFav(BuildContext context, Book b) {
  final s = AppScope.read(context);
  CatalogService.instance.register(b);
  final on = s.toggleFav(b.id);
  toast(context, on ? s.t('favAdd') : s.t('favRemove'), icon: on ? Icons.favorite_rounded : Icons.favorite_border_rounded);
}

String q1(AppState s, String x) => s.ui == 'en' ? '“$x”' : '«$x»';

void shareBook(BuildContext context, Book b) {
  final s = AppScope.read(context);
  SharePlus.instance.share(ShareParams(text: '${q1(s, b.title)} — ${b.author}${b.year > 0 ? ', ${b.year}' : ''}\n${b.url}', subject: b.title));
}

// ---------------------------------------------------------------------------
// Cards
// ---------------------------------------------------------------------------
class GridCard extends StatelessWidget {
  final Book b;
  const GridCard(this.b, {super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Pal.of(context);
    final fav = s.fav.contains(b.id);
    final dl = s.dl.containsKey(b.id);
    return Tap(
      onTap: () => openBook(context, b),
      scale: .98,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: p.line)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Stack(children: [
            LayoutBuilder(builder: (_, c) => BookCover(b, width: c.maxWidth)),
            if (dl)
              Positioned(
                top: 7,
                left: 7,
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(color: p.accent, shape: BoxShape.circle, boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 8)]),
                  child: Icon(Icons.check_rounded, size: 14, color: p.onAccent),
                ),
              ),
            Positioned(
              top: 5,
              right: 5,
              child: GestureDetector(
                onTap: () => toggleFav(context, b),
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(color: Colors.black.withValues(alpha: .42), shape: BoxShape.circle),
                  child: Icon(fav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                      size: 16, color: fav ? const Color(0xFFFF8A76) : Colors.white),
                ),
              ),
            ),
          ]),
          const SizedBox(height: 11),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Text(b.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: serif(size: 14, color: p.text, height: 1.25)),
          ),
          const SizedBox(height: 3),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Text(b.author, maxLines: 1, overflow: TextOverflow.ellipsis, style: sans(size: 12, color: p.muted)),
          ),
          const Spacer(),
          const SizedBox(height: 8),
          Row(children: [
            Flexible(child: ChipX(langName(b.lang))),
            const Spacer(),
            if (b.rating > 0) ChipX('★ ${b.rating.toStringAsFixed(1)}', accent: true) else ChipX(fmtLabel(b), accent: true),
          ]),
        ]),
      ),
    );
  }
}

class RowCard extends StatelessWidget {
  final Book b;
  final String q;
  final Widget? trailing;
  final Widget? extra;
  final VoidCallback? onTap;
  const RowCard(this.b, {super.key, this.q = '', this.trailing, this.extra, this.onTap});
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Pal.of(context);
    final dl = s.dl.containsKey(b.id);
    return Tap(
      onTap: onTap ?? () => openBook(context, b),
      scale: .98,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.line)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          BookCover(b, width: 46, shadow: true),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              HighlightText(b.title, q, style: serif(size: 14.5, color: p.text, height: 1.25), maxLines: 1),
              const SizedBox(height: 2),
              HighlightText('${b.author}${b.year != 0 ? ' · ${b.year > 0 ? b.year : '${-b.year} BC'}' : ''}', q,
                  style: sans(size: 12, color: p.muted), maxLines: 1),
              const SizedBox(height: 7),
              ?extra,
              if (extra == null)
                Wrap(spacing: 6, runSpacing: 4, children: [
                  ChipX(langName(b.lang)),
                  ChipX(fmtLabel(b), accent: true),
                  if (b.rating > 0) ChipX('★ ${b.rating.toStringAsFixed(1)}'),
                  if (dl) ChipX(s.t('downloaded'), icon: Icons.check_rounded),
                ]),
            ]),
          ),
          trailing ?? Icon(Icons.chevron_right_rounded, size: 20, color: p.faint),
        ]),
      ),
    );
  }
}

/// Highlights the search query inside [text] (normalised Tajik/Russian letters).
class HighlightText extends StatelessWidget {
  final String text;
  final String q;
  final TextStyle style;
  final int? maxLines;
  const HighlightText(this.text, this.q, {super.key, required this.style, this.maxLines});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final i = q.isEmpty ? -1 : norm(text).indexOf(q);
    if (i < 0) return Text(text, style: style, maxLines: maxLines, overflow: TextOverflow.ellipsis);
    return Text.rich(
      TextSpan(style: style, children: [
        TextSpan(text: text.substring(0, i)),
        TextSpan(text: text.substring(i, i + q.length), style: TextStyle(backgroundColor: p.accent.withValues(alpha: .3))),
        TextSpan(text: text.substring(i + q.length)),
      ]),
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
    );
  }
}

const _nm = {'ӣ': 'и', 'ӯ': 'у', 'ҳ': 'х', 'қ': 'к', 'ғ': 'г', 'ҷ': 'ч', 'ё': 'е', 'ō': 'o', 'ū': 'u', 'ā': 'a', 'é': 'e', 'ë': 'e'};

/// Lower-case + fold Tajik/Russian/latin diacritics so search is forgiving.
/// Keeps string length unchanged (1:1 char mapping).
String norm(String s) {
  final l = s.toLowerCase();
  final sb = StringBuffer();
  for (final ch in l.split('')) {
    sb.write(_nm[ch] ?? ch);
  }
  return sb.toString();
}

class RightsCard extends StatelessWidget {
  const RightsCard({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Pal.of(context);
    return Surface(
      margin: const EdgeInsets.fromLTRB(18, 26, 18, 0),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.info_outline_rounded, size: 18, color: p.accent),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(s.t('rightsT'), style: sans(size: 13, w: FontWeight.w600, color: p.text)),
            const SizedBox(height: 3),
            Text('${s.t('rightsB')} Open Library · Internet Archive · Lib.ru/Классика.', style: sans(size: 12.5, color: p.muted, height: 1.5)),
          ]),
        ),
      ]),
    );
  }
}
