import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../state.dart';

/// Animated splash (port of mahzan_splash_animation_v2.html):
/// the book grows from its spine, pages open, the arch is drawn, "M" pops in,
/// letters fly out, "Махзан" drops in letter by letter, the tagline fades in
/// and the loading bar fills. When it finishes, [onDone] opens the app.
class SplashScreen extends StatefulWidget {
  final VoidCallback onDone;
  const SplashScreen({super.key, required this.onDone});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

const _bg = Color(0xFF11151D);
const _gold = Color(0xFFE9BE52);
const _titleGold = Color(0xFFF3D27A);
const _total = 4.6; // seconds — loading bar ends at 4.5 s

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 4600))..forward();
  final _rnd = math.Random();
  late final List<(double, double, double)> _fly = List.generate(12, (_) => (
        _rnd.nextDouble() * 220 - 110, // x
        -40 - _rnd.nextDouble() * 130, // y
        (_rnd.nextDouble() * 90 - 45) * math.pi / 180, // rotation
      ));

  @override
  void initState() {
    super.initState();
    c.addStatusListener((s) {
      if (s == AnimationStatus.completed) widget.onDone();
    });
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  /// Progress 0…1 of an animation that starts at [delay] s and lasts [dur] s.
  double _p(double t, double delay, double dur) => ((t - delay) / dur).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final ui = AppScope.of(context).ui;
    final tagline = switch (ui) {
      'tg' => 'Онлайн хонед. Дар ҳама ҷо.',
      'en' => 'Read online. Anywhere.',
      _ => 'Читай онлайн. Где угодно.',
    };
    return Scaffold(
      backgroundColor: _bg,
      body: GestureDetector(
        // a tap skips the rest of the animation
        onTap: () => c.value < 1 ? c.animateTo(1, duration: const Duration(milliseconds: 250)) : null,
        child: LayoutBuilder(builder: (context, box) {
          // The design is a 270×540 phone frame; scale it to the screen.
          final k = math.min(box.maxWidth / 270, box.maxHeight / 540);
          return Center(
            child: SizedBox(
              width: 270 * k,
              height: 540 * k,
              child: AnimatedBuilder(
                animation: c,
                builder: (context, _) {
                  final t = c.value * _total;
                  return Stack(clipBehavior: Clip.none, children: [
                    // logo (pulses at 2.1 s)
                    Positioned(
                      left: (135 - 90) * k,
                      top: 80 * k,
                      width: 180 * k,
                      height: 180 * k,
                      child: Transform.scale(
                        scale: 1 + .07 * math.sin(math.pi * Curves.easeInOut.transform(_p(t, 2.1, .7))),
                        child: CustomPaint(painter: _LogoPainter(t)),
                      ),
                    ),
                    // flying letters
                    for (var i = 0; i < 12; i++) _flyingLetter(i, t, k),
                    // title
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 290 * k,
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        for (final (i, ch) in 'Махзан'.split('').indexed) _dropLetter(ch, i, t, k),
                      ]),
                    ),
                    // tagline
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 340 * k,
                      child: Opacity(
                        opacity: _p(t, 3.0, .6),
                        child: Transform.translate(
                          offset: Offset(0, 8 * k * (1 - _p(t, 3.0, .6))),
                          child: Text(tagline,
                              textAlign: TextAlign.center,
                              style: GoogleFonts.inter(fontSize: 13 * k, color: const Color(0xFF8A8F9C))),
                        ),
                      ),
                    ),
                    // loading bar
                    Positioned(
                      left: (135 - 65) * k,
                      top: 410 * k,
                      width: 130 * k,
                      height: 3 * k,
                      child: Opacity(
                        opacity: _p(t, 3.1, .4),
                        child: Transform.translate(
                          offset: Offset(0, 8 * k * (1 - _p(t, 3.1, .4))),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(2 * k),
                            child: Container(
                              color: const Color(0xFF262B36),
                              alignment: Alignment.centerLeft,
                              child: FractionallySizedBox(
                                widthFactor: Curves.easeInOut.transform(_p(t, 3.3, 1.2)),
                                child: Container(color: _gold),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ]);
                },
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _flyingLetter(int i, double t, double k) {
    const letters = 'МАХЗНКИТБЯЁД';
    final p = Curves.easeOut.transform(_p(t, 1.6 + i * .08, 1.5));
    if (p <= 0 || p >= 1) return const SizedBox.shrink();
    final (x, y, r) = _fly[i];
    final opacity = p < .25 ? p / .25 * .9 : .9 * (1 - (p - .25) / .75);
    return Positioned(
      left: 135 * k,
      top: 190 * k,
      child: Opacity(
        opacity: opacity.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(x * k * p, y * k * p),
          child: Transform.rotate(
            angle: r * p,
            child: Transform.scale(
              scale: .4 + .9 * p,
              child: Text(letters[i], style: GoogleFonts.lora(fontSize: 18 * k, color: _gold)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _dropLetter(String ch, int i, double t, double k) {
    final raw = _p(t, 2.4 + i * .09, .55);
    final p = const Cubic(.3, 1.5, .5, 1).transform(raw);
    return Opacity(
      opacity: raw.clamp(0.0, 1.0),
      child: Transform.translate(
        offset: Offset(0, -26 * k * (1 - p)),
        child: Transform.rotate(
          angle: -14 * math.pi / 180 * (1 - p),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 1 * k),
            child: Text(ch, style: GoogleFonts.lora(fontSize: 34 * k, color: _titleGold, letterSpacing: 2 * k)),
          ),
        ),
      ),
    );
  }
}

/// The logo drawn stroke by stroke on a 200×200 grid (same paths as the SVG).
class _LogoPainter extends CustomPainter {
  final double t;
  _LogoPainter(this.t);

  double _p(double delay, double dur) => ((t - delay) / dur).clamp(0.0, 1.0);

  Paint _stroke(double w) => Paint()
    ..color = _gold
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  /// Draws the first [frac] of [path] (stroke-dashoffset animation).
  void _draw(Canvas c, Path path, double w, double frac) {
    if (frac <= 0) return;
    final out = Path();
    for (final m in path.computeMetrics()) {
      out.addPath(m.extractPath(0, m.length * frac), Offset.zero);
    }
    c.drawPath(out, _stroke(w));
  }

  static Path _half() => Path()
    ..moveTo(100, 145)
    ..cubicTo(86, 134, 68, 130, 47, 130)
    ..lineTo(65, 99)
    ..lineTo(73, 99)
    ..moveTo(100, 141)
    ..cubicTo(88, 131, 72, 126, 56, 125)
    ..lineTo(71, 97)
    ..lineTo(79, 97)
    ..moveTo(100, 137)
    ..cubicTo(90, 128, 77, 123, 64, 121)
    ..lineTo(76, 94)
    ..cubicTo(80, 94, 84, 95, 88, 97);

  static Path _mirror(Path p) => p.transform((Matrix4.identity()
        ..translateByDouble(200, 0, 0, 1)
        ..scaleByDouble(-1, 1, 1, 1))
      .storage);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 200);
    final out = Curves.easeOut;

    // spine
    _draw(canvas, Path()..moveTo(100, 145)..lineTo(100, 120), 2.5, out.transform(_p(.1, .4)));
    _draw(canvas, Path()..moveTo(90, 148)..quadraticBezierTo(100, 157, 110, 148), 4, out.transform(_p(.2, .6)));
    _draw(canvas, Path()..moveTo(90, 148)..lineTo(58, 148)..lineTo(58, 135), 4, out.transform(_p(.5, .8)));
    _draw(canvas, Path()..moveTo(110, 148)..lineTo(142, 148)..lineTo(142, 135), 4, out.transform(_p(.5, .8)));

    // pages open from the spine (scaleX with overshoot)
    final open = const Cubic(.3, 1.4, .5, 1).transform(_p(.35, .9));
    if (open > 0) {
      canvas.save();
      canvas.translate(100, 145);
      canvas.scale(open, 1);
      canvas.translate(-100, -145);
      canvas.drawPath(_half(), _stroke(3));
      canvas.drawPath(_mirror(_half()), _stroke(3));
      canvas.restore();
    }

    // arch
    final arch = Path()..moveTo(100, 48)..cubicTo(72, 60, 58, 70, 58, 86)..lineTo(58, 100);
    _draw(canvas, arch, 5, out.transform(_p(.9, .9)));
    _draw(canvas, _mirror(arch), 5, out.transform(_p(.9, .9)));
    final inner = Path()..moveTo(100, 60)..cubicTo(80, 67, 69, 74, 69, 86)..lineTo(69, 96);
    _draw(canvas, inner, 2.5, out.transform(_p(1.1, .8)));
    _draw(canvas, _mirror(inner), 2.5, out.transform(_p(1.1, .8)));

    // "M" pops in
    final mRaw = _p(1.4, .6);
    if (mRaw > 0) {
      final m = const Cubic(.3, 1.6, .5, 1).transform(mRaw);
      final tp = TextPainter(
        text: TextSpan(text: 'M', style: GoogleFonts.lora(fontSize: 46, color: _gold.withValues(alpha: mRaw), fontWeight: FontWeight.w500)),
        textDirection: TextDirection.ltr,
      )..layout();
      canvas.save();
      canvas.translate(100, 117 - tp.height * .78 / 2 + 12 * (1 - m));
      canvas.scale(.3 + .7 * m);
      tp.paint(canvas, Offset(-tp.width / 2, -tp.height * .4));
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LogoPainter o) => o.t != t;
}
