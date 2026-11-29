import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../config.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'sheets.dart';
import 'auth_ui.dart';
import 'shared.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Pal.of(context);
    final tm = s.minsOn(todayKey());
    final wk = s.week();
    final wsum = wk.fold<double>(0, (a, d) => a + d.m);
    final mx = [s.goal.toDouble(), ...wk.map((d) => d.m)].reduce(math.max);
    final pct = tm / s.goal;
    final wd = s.tl('wd');

    Widget mini(Widget v, String k) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(13)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            DefaultTextStyle(style: sans(size: 17, w: FontWeight.w700, color: p.text), child: v),
            const SizedBox(height: 2),
            Text(k, maxLines: 2, style: sans(size: 10.5, color: p.muted, height: 1.25)),
          ]),
        );

    Widget setRow(IconData ic, String label, Widget trailing, {VoidCallback? onTap, bool danger = false, String? sub, bool last = false}) {
      final row = Container(
        constraints: const BoxConstraints(minHeight: 56),
        decoration: BoxDecoration(border: last ? null : Border(bottom: BorderSide(color: p.line))),
        child: Row(children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(10)),
            child: Icon(ic, size: 17, color: danger ? p.danger : p.muted),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: sans(size: 14, color: danger ? p.danger : p.text)),
                if (sub != null) Text(sub, style: sans(size: 11.5, color: p.muted)),
              ]),
            ),
          ),
          trailing,
        ]),
      );
      return onTap == null ? row : InkWell(onTap: onTap, child: row);
    }

    final chev = Icon(Icons.chevron_right_rounded, size: 16, color: p.faint);

    return ListView(padding: EdgeInsets.zero, children: [
      SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
          child: Text(s.t('profile'), style: serif(size: 27, w: FontWeight.w700, color: p.text, height: 1.15)),
        ),
      ),
      const AccountCard(),
      Surface(
        margin: const EdgeInsets.fromLTRB(18, 14, 18, 0),
        padding: const EdgeInsets.all(16),
        child: Row(children: [
          Ring(
            value: pct,
            size: 104,
            stroke: 9,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('${tm.floor()}', style: serif(size: 26, w: FontWeight.w700, color: p.text, height: 1)),
              const SizedBox(height: 4),
              Text('${s.t('min')} / ${s.goal}', style: sans(size: 11, color: p.muted)),
            ]),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s.t('today'), style: sans(size: 15, w: FontWeight.w600, color: p.text)),
              const SizedBox(height: 3),
              Text(pct >= 1 ? s.t('goalDone') : s.t('goalLeft', [math.max(1, (s.goal - tm).ceil())]),
                  style: sans(size: 12, color: p.muted, height: 1.4)),
              const SizedBox(height: 10),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 1.45,
                children: [
                  mini(Row(children: [Icon(Icons.local_fire_department_rounded, size: 15, color: p.accent), const SizedBox(width: 4), Text('${s.streak()}')]),
                      s.t('streak')),
                  mini(Text('${wsum.round()}'), s.t('weekMin')),
                  mini(Text('${s.hl.length}'), s.t('quotes')),
                  mini(Text('${s.prog.length}'), s.t('started')),
                ],
              ),
            ]),
          ),
        ]),
      ),
      Surface(
        margin: const EdgeInsets.fromLTRB(18, 12, 18, 0),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
        child: Column(children: [
          Row(children: [
            Text(s.t('stats').toUpperCase(), style: sans(size: 11.5, w: FontWeight.w600, color: p.muted, spacing: 1.8)),
            const Spacer(),
            Text('${wsum.round()} ${s.t('min')}', style: sans(size: 12.5, color: p.muted)),
          ]),
          const SizedBox(height: 14),
          SizedBox(
            height: 110,
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final d in wk)
                Expanded(
                  child: Column(children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: math.max(.04, d.m / mx)),
                          duration: const Duration(milliseconds: 500),
                          curve: Curves.easeOutCubic,
                          builder: (_, v, _) => FractionallySizedBox(
                            heightFactor: v,
                            child: Container(
                              width: 24,
                              decoration: BoxDecoration(
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(7), bottom: Radius.circular(4)),
                                color: d.m > 0 ? null : p.surface3,
                                gradient: d.m > 0 ? LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [p.accent2, p.accent]) : null,
                                boxShadow: d.today ? [BoxShadow(color: p.accent.withValues(alpha: .45), spreadRadius: 2)] : null,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(wd[d.wd], style: sans(size: 10.5, w: d.today ? FontWeight.w700 : FontWeight.w400, color: d.today ? p.accent : p.faint)),
                  ]),
                ),
            ]),
          ),
          Container(
            margin: const EdgeInsets.only(top: 16),
            padding: const EdgeInsets.only(top: 14),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: p.line))),
            child: Row(children: [
              Icon(Icons.track_changes_rounded, size: 16, color: p.accent),
              const SizedBox(width: 7),
              Expanded(child: Text(s.t('goal'), style: sans(size: 13.5, color: p.text))),
              MiniSeg(
                items: [for (final g in [5, 10, 15, 30]) ('$g', '$g')],
                value: '${s.goal}',
                onChanged: (v) {
                  s.goal = int.parse(v);
                  s.save();
                },
              ),
            ]),
          ),
        ]),
      ),
      H2Row(s.t('settings')),
      Surface(
        margin: const EdgeInsets.symmetric(horizontal: 18),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        child: Column(children: [
          setRow(
              Icons.language_rounded,
              s.t('uiLang'),
              MiniSeg(items: const [('tg', 'Тоҷ'), ('ru', 'Рус'), ('en', 'Eng')], value: s.ui, onChanged: (v) {
                s.ui = v;
                s.save();
              })),
          setRow(
              s.theme == 'dark' ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
              s.t('appTheme'),
              MiniSeg(items: [('dark', s.t('dark')), ('light', s.t('light'))], value: s.theme, onChanged: (v) {
                s.theme = v;
                s.save();
              })),
          setRow(
              Icons.wifi_rounded,
              s.t('wifi'),
              Toggle(
                  on: s.wifiOnly,
                  onChanged: (v) {
                    s.wifiOnly = v;
                    s.save();
                  })),
          setRow(Icons.download_rounded, s.t('clearDl'), chev, onTap: () async {
            if (await confirmSheet(context, q: s.t('clearQ'), body: s.t('clearB'), yes: s.t('clear'))) {
              await s.clearDownloads();
              if (context.mounted) toast(context, s.t('cleared'), icon: Icons.delete_outline_rounded);
            }
          }),
          setRow(Icons.delete_outline_rounded, s.t('resetData'), chev, danger: true, last: true, onTap: () async {
            if (await confirmSheet(context, q: s.t('resetQ'), body: s.t('resetB'), yes: s.t('reset'))) {
              await s.resetAll();
              if (context.mounted) toast(context, s.t('resetDone'));
            }
          }),
        ]),
      ),
      H2Row(s.t('aboutApp')),
      Surface(
        margin: const EdgeInsets.symmetric(horizontal: 18),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        child: Column(children: [
          setRow(Icons.auto_stories_rounded, s.t('brand'), const SizedBox.shrink(), sub: s.t('version')),
          setRow(Icons.cloud_outlined, 'Makhzan Cloud', Text(AppConfig.hasSupabase ? 'Supabase' : 'OFF', style: sans(size: 12, w: FontWeight.w600, color: p.muted)),
              sub: 'Gutendex · Open Library · Internet Archive'),
          setRow(Icons.public_rounded, 'Project Gutenberg', chev, last: true, sub: 'gutenberg.org', onTap: () => openExternal(context, 'https://www.gutenberg.org')),
        ]),
      ),
      const RightsCard(),
      const SizedBox(height: 120),
    ]);
  }
}
