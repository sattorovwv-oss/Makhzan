import 'package:flutter/material.dart';

import '../data/ads.dart';
import '../data/auth.dart';
import '../data/models.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/cover.dart';
import 'pro_screen.dart';

enum AccessKind { download, rare }

/// Hybrid monetisation gate (Pro + Yandex rewarded ads).
///
///  * Pro users → [action] runs instantly, no ads.
///  * Rare book already unlocked by an ad, or already downloaded → instantly.
///  * Otherwise a choice sheet: "free with an ad" or "without ads (Pro)".
///  * If the ad cannot load (offline, no fill, timeout) the user is NOT blocked.
Future<void> requireAccess(BuildContext context, Book b, AccessKind kind, Future<void> Function() action) async {
  final s = AppScope.read(context);
  if (AuthService.instance.isPro) return action();
  if (kind == AccessKind.rare && (s.unlocked.contains(b.id) || s.dl.containsKey(b.id))) return action();

  final choice = await showSheet<String>(context, (c) => _ChoiceSheet(book: b, kind: kind));
  if (!context.mounted || choice == null) return;

  if (choice == 'pro') {
    if (await openPro(context)) await action();
    return;
  }

  // choice == 'ad'
  toast(context, s.t('adLoading'), icon: Icons.play_circle_outline_rounded);
  final outcome = await AdsService.instance.showRewarded();
  if (!context.mounted) return;
  switch (outcome) {
    case AdOutcome.rewarded:
    case AdOutcome.unavailable:
      if (outcome == AdOutcome.unavailable) toast(context, s.t('adUnavailable'), icon: Icons.card_giftcard_rounded);
      if (kind == AccessKind.rare) {
        s.unlocked.add(b.id);
        s.remember(b);
        s.save();
      }
      await action();
    case AdOutcome.skipped:
      toast(context, s.t('adSkipped'), icon: Icons.info_outline_rounded);
  }
}

class _ChoiceSheet extends StatelessWidget {
  final Book book;
  final AccessKind kind;
  const _ChoiceSheet({required this.book, required this.kind});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Pal.of(context);
    final dl = kind == AccessKind.download;
    Widget option({required IconData icon, required String title, required String sub, required bool gold, required VoidCallback onTap}) => Tap(
          onTap: onTap,
          scale: .98,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: gold ? LinearGradient(colors: [p.accent2, p.accent], begin: Alignment.topLeft, end: Alignment.bottomRight) : null,
              color: gold ? null : p.surface2,
              borderRadius: BorderRadius.circular(18),
              border: gold ? null : Border.all(color: p.line2),
              boxShadow: gold ? [BoxShadow(color: p.accent.withValues(alpha: .3), blurRadius: 18, offset: const Offset(0, 6))] : null,
            ),
            child: Row(children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: gold ? p.onAccent.withValues(alpha: .12) : p.accentSoft,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, color: gold ? p.onAccent : p.accent),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: sans(size: 15, w: FontWeight.w700, color: gold ? p.onAccent : p.text)),
                  const SizedBox(height: 2),
                  Text(sub, style: sans(size: 12.5, color: gold ? p.onAccent.withValues(alpha: .75) : p.muted, height: 1.35)),
                ]),
              ),
              Icon(Icons.chevron_right_rounded, color: gold ? p.onAccent : p.faint),
            ]),
          ),
        );

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        BookCover(book, width: 54),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(dl ? s.t('accessDlTitle') : s.t('accessRareTitle'),
                style: serif(size: 19, w: FontWeight.w700, color: p.text, height: 1.25)),
            const SizedBox(height: 4),
            Text(book.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: sans(size: 13, color: p.muted)),
          ]),
        ),
        const SizedBox(width: 30),
      ]),
      const SizedBox(height: 20),
      option(
        icon: Icons.play_circle_fill_rounded,
        title: dl ? s.t('accessAdDl') : s.t('accessAdOpen'),
        sub: s.t('accessAdSub'),
        gold: false,
        onTap: () => Navigator.pop(context, 'ad'),
      ),
      const SizedBox(height: 10),
      option(
        icon: Icons.workspace_premium_rounded,
        title: s.t('accessPro'),
        sub: s.t('accessProSub'),
        gold: true,
        onTap: () => Navigator.pop(context, 'pro'),
      ),
      const SizedBox(height: 14),
      Text(s.t('accessNote'), textAlign: TextAlign.center, style: sans(size: 11.5, color: p.faint, height: 1.45)),
    ]);
  }
}
