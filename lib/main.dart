import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'data/ads.dart';
import 'data/auth.dart';
import 'data/catalog.dart';
import 'data/sources.dart';
import 'screens/home_screen.dart';
import 'screens/library_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/search_screen.dart';
import 'screens/splash_screen.dart';
import 'state.dart';
import 'theme.dart';
import 'widgets/common.dart';
import 'widgets/cover.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  try {
    await Supabase.initialize(url: AppConfig.supabaseUrl, publishableKey: AppConfig.supabaseAnonKey);
    await AuthService.instance.init();
  } catch (e) {
    debugPrint('Supabase init failed (app continues offline): $e');
  }
  AdsService.instance.init(); // Yandex Mobile Ads (non-blocking)
  final state = AppState();
  await state.load();
  // Re-render the whole app when sign-in / Pro status changes.
  AuthService.instance.addListener(state.touch);
  runApp(AppScope(state: state, child: const MakhzanApp()));
  CatalogService.instance.refresh();
}

class MakhzanApp extends StatelessWidget {
  const MakhzanApp({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final dark = s.theme == 'dark';
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
          .copyWith(statusBarColor: Colors.transparent, systemNavigationBarColor: Colors.transparent),
      child: MaterialApp(
        title: 'Makhzan',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(dark),
        home: const _Root(),
      ),
    );
  }
}

/// Animated splash first, then the app (cross-fade).
class _Root extends StatefulWidget {
  const _Root();
  @override
  State<_Root> createState() => _RootState();
}

class _RootState extends State<_Root> {
  bool _splashDone = false;
  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
        duration: const Duration(milliseconds: 450),
        child: _splashDone
            ? const Shell(key: ValueKey('app'))
            : SplashScreen(key: const ValueKey('splash'), onDone: () => setState(() => _splashDone = true)),
      );
}

class Shell extends StatelessWidget {
  const Shell({super.key});

  static const _tabs = [
    ('home', Icons.auto_stories_outlined, Icons.auto_stories_rounded),
    ('library', Icons.bookmark_border_rounded, Icons.bookmark_rounded),
    ('search', Icons.search_rounded, Icons.search_rounded),
    ('profile', Icons.person_outline_rounded, Icons.person_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Pal.of(context);
    final idx = _tabs.indexWhere((t) => t.$1 == s.tab).clamp(0, 3);
    return PopScope(
      canPop: s.tab == 'home',
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          s.tab = 'home';
          s.save();
        }
      },
      child: Scaffold(
        backgroundColor: p.bg,
        extendBody: true,
        body: Stack(children: [
          IndexedStack(index: idx, children: const [HomeScreen(), LibraryScreen(), SearchScreen(), ProfileScreen()]),
          if (!s.onboarded) const Onboarding(),
        ]),
        bottomNavigationBar: s.onboarded
            ? ClipRect(
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                  child: Container(
                    padding: EdgeInsets.fromLTRB(10, 8, 10, 8 + MediaQuery.of(context).padding.bottom),
                    decoration: BoxDecoration(color: p.bg.withValues(alpha: .84), border: Border(top: BorderSide(color: p.line))),
                    child: Row(children: [
                      for (final t in _tabs)
                        Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              s.tab = t.$1;
                              s.save();
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              margin: const EdgeInsets.symmetric(horizontal: 2),
                              padding: const EdgeInsets.fromLTRB(0, 8, 0, 6),
                              decoration: BoxDecoration(
                                color: s.tab == t.$1 ? p.accentSoft : Colors.transparent,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Column(mainAxisSize: MainAxisSize.min, children: [
                                Badge(
                                  isLabelVisible: t.$1 == 'library' && s.dl.isNotEmpty,
                                  label: Text('${s.dl.length}'),
                                  backgroundColor: p.accent,
                                  textColor: p.onAccent,
                                  child: Icon(s.tab == t.$1 ? t.$3 : t.$2, size: 21, color: s.tab == t.$1 ? p.accent : p.faint),
                                ),
                                const SizedBox(height: 4),
                                Text(s.t(t.$1),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: sans(size: 11, w: FontWeight.w500, color: s.tab == t.$1 ? p.accent : p.faint)),
                              ]),
                            ),
                          ),
                        ),
                    ]),
                  ),
                ),
              )
            : null,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Onboarding (3 slides, language picker on the first)
// ---------------------------------------------------------------------------
class Onboarding extends StatefulWidget {
  const Onboarding({super.key});
  @override
  State<Onboarding> createState() => _OnboardingState();
}

class _OnboardingState extends State<Onboarding> {
  int i = 0;
  bool out = false;

  void _done() {
    final s = AppScope.read(context);
    setState(() => out = true);
    Future.delayed(const Duration(milliseconds: 280), () {
      s.onboarded = true;
      s.save();
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Pal.of(context);
    final b = curatedBooks;
    bk(String id) => b.firstWhere((x) => x.id == id);
    Widget art;
    if (i == 0) {
      art = SizedBox(
        width: 260,
        height: 230,
        child: Stack(alignment: Alignment.center, children: [
          Transform.translate(offset: const Offset(-64, 8), child: Transform.rotate(angle: -.21, child: Transform.scale(scale: .86, child: BookCover(bk('crime'), width: 128)))),
          Transform.translate(offset: const Offset(64, 8), child: Transform.rotate(angle: .21, child: Transform.scale(scale: .86, child: BookCover(bk('pride'), width: 128)))),
          Transform.translate(offset: const Offset(0, -8), child: BookCover(bk('anthology_tg'), width: 128)),
        ]),
      );
    } else if (i == 1) {
      art = SizedBox(
        width: 250,
        height: 250,
        child: Stack(alignment: Alignment.center, children: [
          BookCover(bk('anna'), width: 128),
          Positioned(
            right: 46,
            bottom: 36,
            child: Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(color: p.accent, shape: BoxShape.circle, boxShadow: [BoxShadow(color: p.accent.withValues(alpha: .4), blurRadius: 30)]),
              child: Icon(Icons.check_rounded, size: 26, color: p.onAccent),
            ),
          ),
          Positioned(
            left: 14,
            top: 46,
            child: Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: p.line2)),
              child: Row(children: [
                Icon(Icons.download_rounded, size: 15, color: p.accent),
                const SizedBox(width: 6),
                Text('EPUB · TXT', style: sans(size: 13, w: FontWeight.w600, color: p.text)),
              ]),
            ),
          ),
        ]),
      );
    } else {
      Widget orb(IconData ic) => Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: p.line2)),
            child: Icon(ic, size: 22, color: p.accent),
          );
      art = SizedBox(
        width: 250,
        height: 250,
        child: Stack(alignment: Alignment.center, children: [
          BookCover(bk('rubaiyat'), width: 128),
          Positioned(left: 8, top: 36, child: orb(Icons.headphones_rounded)),
          Positioned(right: 4, top: 78, child: orb(Icons.travel_explore_rounded)),
          Positioned(left: 28, bottom: 22, child: orb(Icons.format_quote_rounded)),
        ]),
      );
    }
    final tt = [('obT1', 'obB1'), ('obT2', 'obB2'), ('obT3', 'obB3')][i];
    return AnimatedOpacity(
      opacity: out ? 0 : 1,
      duration: const Duration(milliseconds: 280),
      child: Material(
        color: p.bg,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(26, 6, 26, 26),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(onPressed: _done, child: Text(s.t('skip'), style: sans(size: 13.5, w: FontWeight.w500, color: p.muted))),
              ),
              Expanded(
                child: Center(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 400),
                    transitionBuilder: (c, a) => FadeTransition(
                      opacity: a,
                      child: SlideTransition(position: Tween(begin: const Offset(0, .05), end: Offset.zero).animate(a), child: c),
                    ),
                    child: KeyedSubtree(key: ValueKey(i), child: art),
                  ),
                ),
              ),
              Text(s.t(tt.$1), style: serif(size: 30, w: FontWeight.w700, color: p.text, height: 1.15)),
              const SizedBox(height: 10),
              Text(s.t(tt.$2), style: sans(size: 15, color: p.muted, height: 1.55)),
              if (i == 0) ...[
                const SizedBox(height: 20),
                Row(children: [
                  for (final k in ['tg', 'ru', 'en'])
                    Expanded(
                      child: GestureDetector(
                        onTap: () {
                          s.ui = k;
                          s.save();
                        },
                        child: Container(
                          height: 46,
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: s.ui == k ? p.accentSoft : p.surface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: s.ui == k ? p.accent : p.line2, width: s.ui == k ? 2 : 1),
                          ),
                          child: Text(langName(k), style: sans(size: 14, w: FontWeight.w600, color: s.ui == k ? p.accent : p.text)),
                        ),
                      ),
                    ),
                ]),
              ],
              const SizedBox(height: 24),
              Row(children: [
                for (var k = 0; k < 3; k++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    width: k == i ? 22 : 7,
                    height: 7,
                    margin: const EdgeInsets.only(right: 6),
                    decoration: BoxDecoration(color: k == i ? p.accent : p.line2, borderRadius: BorderRadius.circular(4)),
                  ),
              ]),
              const SizedBox(height: 18),
              Btn(i < 2 ? s.t('obNext') : s.t('start'), trailing: Icons.arrow_forward_rounded, large: true, expand: true, onTap: () {
                if (i < 2) {
                  setState(() => i++);
                } else {
                  _done();
                }
              }),
            ]),
          ),
        ),
      ),
    );
  }
}
