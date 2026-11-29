import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../data/models.dart';
import '../theme.dart';

/// Book cover: the real cover image when the source has one, otherwise the
/// prototype's generated cloth cover (gradient, frame, ornament, title).
class BookCover extends StatelessWidget {
  final Book book;
  final double width;
  final bool shadow;
  final bool generatedOnly;
  const BookCover(this.book, {super.key, required this.width, this.shadow = true, this.generatedOnly = false});

  @override
  Widget build(BuildContext context) {
    final h = width * 1.5;
    final r = BorderRadius.only(
      topLeft: Radius.circular(width * .04),
      bottomLeft: Radius.circular(width * .04),
      topRight: Radius.circular(width * .07),
      bottomRight: Radius.circular(width * .07),
    );
    final gen = GeneratedCover(book: book, width: width);
    Widget child = gen;
    if (!generatedOnly && book.coverUrl != null) {
      child = CachedNetworkImage(
        imageUrl: book.coverUrl!,
        httpHeaders: const {'User-Agent': 'Makhzan/1.0'},
        fit: BoxFit.cover,
        width: width,
        height: h,
        fadeInDuration: const Duration(milliseconds: 200),
        placeholder: (_, _) => gen,
        errorWidget: (_, _, _) => gen,
        imageBuilder: (c, img) => Stack(fit: StackFit.expand, children: [
          Image(image: img, fit: BoxFit.cover),
          // spine shading like the generated covers
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [
                Colors.black.withValues(alpha: .35),
                Colors.black.withValues(alpha: .0),
              ], stops: const [0, .08]),
            ),
          ),
        ]),
      );
    }
    return Container(
      width: width,
      height: h,
      decoration: BoxDecoration(
        borderRadius: r,
        boxShadow: shadow
            ? [BoxShadow(color: Colors.black.withValues(alpha: .42), blurRadius: width * .12, offset: Offset(0, width * .06))]
            : null,
      ),
      child: ClipRRect(borderRadius: r, child: child),
    );
  }
}

class GeneratedCover extends StatelessWidget {
  final Book book;
  final double width;
  const GeneratedCover({super.key, required this.book, required this.width});

  @override
  Widget build(BuildContext context) {
    final fs = width / 18; // ~ the prototype's em
    final ink = Color(book.ink);
    return Container(
      width: width,
      height: width * 1.5,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: const Alignment(-.6, -1),
          end: const Alignment(.6, 1),
          colors: [Color(book.colors[0]), Color(book.colors[1])],
        ),
      ),
      child: Stack(children: [
        Positioned.fill(child: CustomPaint(painter: _ClothPainter())),
        // spine
        Positioned(left: 0, top: 0, bottom: 0, width: fs * .5, child: Container(color: Colors.black.withValues(alpha: .28))),
        Positioned(
          left: fs * 1.25,
          top: fs * .9,
          right: fs * .8,
          bottom: fs * .8,
          child: Container(
            decoration: BoxDecoration(
              border: Border.all(color: ink.withValues(alpha: .55), width: math.max(.6, fs * .1)),
              borderRadius: BorderRadius.circular(fs * .3),
            ),
            padding: EdgeInsets.fromLTRB(fs * .6, fs * 1.1, fs * .6, fs * .7),
            child: Column(children: [
              Text(book.mark.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.clip,
                  style: sans(size: fs, w: FontWeight.w600, color: ink, spacing: fs * .18)),
              SizedBox(height: fs),
              SizedBox(
                width: fs * 2.7,
                height: fs * 2.7,
                child: CustomPaint(painter: OrnamentPainter(book.orn, ink)),
              ),
              Expanded(
                child: Center(
                  child: Text(
                    book.title,
                    textAlign: TextAlign.center,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: serif(size: fs * 1.55, color: const Color(0xFFF4EEE2), height: 1.15),
                  ),
                ),
              ),
              Container(
                padding: EdgeInsets.only(top: fs * .6),
                decoration: BoxDecoration(border: Border(top: BorderSide(color: ink.withValues(alpha: .35), width: math.max(.5, fs * .08)))),
                child: DefaultTextStyle(
                  style: TextStyle(fontFamily: 'monospace', fontSize: fs * .85, fontWeight: FontWeight.w600, color: ink.withValues(alpha: .9), letterSpacing: fs * .08),
                  child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    Text(book.year > 0 ? '${book.year}' : (book.year < 0 ? '${-book.year} BC' : '')),
                    Text(book.lang.toUpperCase()),
                  ]),
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _ClothPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()
      ..color = Colors.white.withValues(alpha: .03)
      ..strokeWidth = s.width * .016;
    final step = s.width * .053;
    for (double x = -s.height; x < s.width; x += step) {
      c.drawLine(Offset(x, s.height), Offset(x + s.height, 0), p);
    }
    final g = Paint()
      ..shader = LinearGradient(
        begin: const Alignment(-1, -.2),
        end: const Alignment(1, .2),
        colors: [Colors.transparent, Colors.white.withValues(alpha: .06), Colors.transparent],
        stops: const [.4, .55, .7],
      ).createShader(Offset.zero & s);
    c.drawRect(Offset.zero & s, g);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// The eight cover ornaments of the prototype, drawn on a 40×40 grid.
class OrnamentPainter extends CustomPainter {
  final String kind;
  final Color color;
  OrnamentPainter(this.kind, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 40;
    canvas.save();
    canvas.scale(k);
    final st = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = color;
    switch (kind) {
      case 'mihrab':
        canvas.drawPath(Path()..moveTo(11, 34)..lineTo(11, 18)..arcToPoint(const Offset(29, 18), radius: const Radius.circular(9))..lineTo(29, 34), st);
        canvas.drawPath(Path()..moveTo(16, 34)..lineTo(16, 25)..arcToPoint(const Offset(24, 25), radius: const Radius.circular(4))..lineTo(24, 34), st);
        canvas.drawLine(const Offset(7, 34), const Offset(33, 34), st);
        canvas.drawCircle(const Offset(20, 8), 1.6, fill);
      case 'lines':
        canvas.drawLine(const Offset(7, 15), const Offset(33, 15), st);
        canvas.drawLine(const Offset(11, 20), const Offset(29, 20), st);
        canvas.drawLine(const Offset(15, 25), const Offset(25, 25), st);
        canvas.drawCircle(const Offset(20, 31), 1.6, fill);
      case 'sun':
        canvas.drawCircle(const Offset(20, 20), 6, st);
        for (var i = 0; i < 18; i++) {
          final a = i * math.pi * 2 / 18;
          canvas.drawArc(Rect.fromCircle(center: const Offset(20, 20), radius: 12), a, .18, false, st);
        }
        canvas.drawCircle(const Offset(20, 20), 1.6, fill);
      case 'dome':
        canvas.drawLine(const Offset(8, 33), const Offset(32, 33), st);
        canvas.drawPath(Path()..moveTo(11, 33)..lineTo(11, 22)..lineTo(29, 22)..lineTo(29, 33), st);
        canvas.drawArc(Rect.fromCircle(center: const Offset(20, 22), radius: 9), math.pi, math.pi, false, st);
        canvas.drawLine(const Offset(20, 6), const Offset(20, 13), st);
        canvas.drawPath(Path()..moveTo(17.5, 33)..lineTo(17.5, 27)..lineTo(22.5, 27)..lineTo(22.5, 33), st);
      case 'diamond':
        canvas.drawPath(Path()..moveTo(20, 5)..lineTo(35, 20)..lineTo(20, 35)..lineTo(5, 20)..close(), st);
        canvas.drawPath(Path()..moveTo(20, 12.5)..lineTo(27.5, 20)..lineTo(20, 27.5)..lineTo(12.5, 20)..close(), st);
        canvas.drawCircle(const Offset(20, 20), 1.6, fill);
      case 'compass':
        canvas.drawCircle(const Offset(20, 20), 13, st);
        canvas.drawPath(Path()..moveTo(20, 9)..lineTo(23, 20)..lineTo(20, 31)..lineTo(17, 20)..close(), st);
        canvas.drawLine(const Offset(5, 20), const Offset(9, 20), st);
        canvas.drawLine(const Offset(31, 20), const Offset(35, 20), st);
      case 'star':
        st.strokeWidth = 1.5;
        canvas.drawRect(const Rect.fromLTWH(10, 10, 20, 20), st);
        canvas.drawPath(Path()..moveTo(20, 5.9)..lineTo(34.1, 20)..lineTo(20, 34.1)..lineTo(5.9, 20)..close(), st);
        canvas.drawCircle(const Offset(20, 20), 4, st);
      default: // laurel
        st.strokeWidth = 1.5;
        canvas.drawLine(const Offset(20, 34), const Offset(20, 10), st);
        for (final y in [15.0, 24.0]) {
          final w = y == 15 ? 6.5 : 8.5;
          final h = y == 15 ? 7.0 : 8.5;
          canvas.drawPath(
              Path()
                ..moveTo(20, y)
                ..quadraticBezierTo(20 - w, y - 1, 20 - w, y - h)
                ..quadraticBezierTo(20, y - h + 1, 20, y),
              st);
          canvas.drawPath(
              Path()
                ..moveTo(20, y)
                ..quadraticBezierTo(20 + w, y - 1, 20 + w, y - h)
                ..quadraticBezierTo(20, y - h + 1, 20, y),
              st);
        }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant OrnamentPainter o) => o.kind != kind || o.color != color;
}
