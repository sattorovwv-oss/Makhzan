import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/models.dart';
import '../l10n.dart';
import '../state.dart';
import '../theme.dart';

class Tap extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double scale;
  const Tap({super.key, required this.child, this.onTap, this.scale = .96});
  @override
  State<Tap> createState() => _TapState();
}

class _TapState extends State<Tap> {
  bool _down = false;
  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: widget.onTap == null ? null : (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _down ? widget.scale : 1,
          duration: const Duration(milliseconds: 120),
          child: widget.child,
        ),
      );
}

class Surface extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final double radius;
  final Color? color;
  final VoidCallback? onTap;
  const Surface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.margin = EdgeInsets.zero,
    this.radius = 20,
    this.color,
    this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final box = Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? p.surface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: p.line),
      ),
      child: child,
    );
    return onTap == null ? box : Tap(onTap: onTap, scale: .98, child: box);
  }
}

class IcBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final bool on;
  final bool dot;
  final double size;
  final bool glass;
  final Color? fg;
  final String? tip;
  const IcBtn(this.icon, {super.key, this.onTap, this.on = false, this.dot = false, this.size = 40, this.glass = false, this.fg, this.tip});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Semantics(
      button: true,
      label: tip,
      child: Tap(
        onTap: onTap,
        scale: .9,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: glass ? p.bg.withValues(alpha: .55) : p.surface,
            border: Border.all(color: p.line),
          ),
          child: Stack(alignment: Alignment.center, children: [
            Icon(icon, size: size * .48, color: fg ?? (on ? p.accent : p.text)),
            if (dot)
              Positioned(
                top: size * .22,
                right: size * .24,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(color: p.accent, shape: BoxShape.circle, border: Border.all(color: p.surface, width: 2)),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

enum BtnKind { primary, ghost, danger }

class Btn extends StatelessWidget {
  final String label;
  final IconData? icon;
  final IconData? trailing;
  final VoidCallback? onTap;
  final BtnKind kind;
  final bool small;
  final bool large;
  final bool expand;
  const Btn(this.label,
      {super.key, this.icon, this.trailing, this.onTap, this.kind = BtnKind.primary, this.small = false, this.large = false, this.expand = false});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final bg = switch (kind) { BtnKind.primary => p.accent, BtnKind.ghost => p.surface2, BtnKind.danger => p.danger };
    final fg = switch (kind) { BtnKind.primary => p.onAccent, BtnKind.ghost => p.text, BtnKind.danger => Colors.white };
    final h = small ? 36.0 : large ? 54.0 : 44.0;
    final row = Row(mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
      if (icon != null) ...[Icon(icon, size: small ? 16 : 18, color: fg), if (label.isNotEmpty) const SizedBox(width: 8)],
      if (label.isNotEmpty)
        Flexible(
          child: Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: sans(size: small ? 13 : large ? 15.5 : 14, w: FontWeight.w600, color: fg)),
        ),
      if (trailing != null) ...[const SizedBox(width: 6), Icon(trailing, size: small ? 15 : 17, color: fg)],
    ]);
    return Opacity(
      opacity: onTap == null ? .4 : 1,
      child: Tap(
        onTap: onTap,
        scale: .97,
        child: Container(
          height: h,
          padding: EdgeInsets.symmetric(horizontal: small ? 14 : 18),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(small ? 11 : large ? 16 : 14),
            border: kind == BtnKind.ghost ? Border.all(color: p.line2) : null,
            boxShadow: kind == BtnKind.primary
                ? [BoxShadow(color: p.accent.withValues(alpha: .28), blurRadius: 18, offset: const Offset(0, 6))]
                : null,
          ),
          child: row,
        ),
      ),
    );
  }
}

class ChipX extends StatelessWidget {
  final String text;
  final bool accent;
  final IconData? icon;
  const ChipX(this.text, {super.key, this.accent = false, this.icon});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Container(
      height: 24,
      padding: const EdgeInsets.symmetric(horizontal: 9),
      decoration: BoxDecoration(
        color: accent ? p.accentSoft : p.surface2,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: accent ? p.accent.withValues(alpha: .3) : p.line),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: 12, color: accent ? p.accent : p.muted), const SizedBox(width: 4)],
        Text(text,
            style: sans(size: 11.5, w: accent ? FontWeight.w700 : FontWeight.w500, color: accent ? p.accent : p.muted, spacing: accent ? .4 : 0)),
      ]),
    );
  }
}

/// Segmented control (accent pill on the selected item).
class Seg extends StatelessWidget {
  final List<(String, String)> items; // (value, label)
  final String value;
  final ValueChanged<String> onChanged;
  const Seg({super.key, required this.items, required this.value, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: p.line)),
      child: Row(children: [
        for (final it in items)
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                HapticFeedback.selectionClick();
                onChanged(it.$1);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: value == it.$1 ? p.accent : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: value == it.$1 ? [BoxShadow(color: p.accent.withValues(alpha: .32), blurRadius: 14, offset: const Offset(0, 4))] : null,
                ),
                child: Text(it.$2,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: sans(
                        size: 13,
                        w: value == it.$1 ? FontWeight.w600 : FontWeight.w500,
                        color: value == it.$1 ? p.onAccent : p.muted)),
              ),
            ),
          ),
      ]),
    );
  }
}

/// Small segmented control used in settings rows.
class MiniSeg extends StatelessWidget {
  final List<(String, String)> items;
  final String value;
  final ValueChanged<String> onChanged;
  const MiniSeg({super.key, required this.items, required this.value, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(10)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (final it in items)
          GestureDetector(
            onTap: () => onChanged(it.$1),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              height: 28,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: value == it.$1 ? p.surface : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
                boxShadow: value == it.$1 ? [BoxShadow(color: Colors.black.withValues(alpha: .18), blurRadius: 4, offset: const Offset(0, 1))] : null,
              ),
              child: Text(it.$2,
                  style: sans(size: 12, w: value == it.$1 ? FontWeight.w600 : FontWeight.w500, color: value == it.$1 ? p.text : p.muted)),
            ),
          ),
      ]),
    );
  }
}

class Ring extends StatelessWidget {
  final double value;
  final double size;
  final double stroke;
  final Widget? child;
  final Color? color;
  const Ring({super.key, required this.value, required this.size, required this.stroke, this.child, this.color});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return SizedBox(
      width: size,
      height: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.clamp(0, 1)),
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeOutCubic,
        builder: (_, v, c) => CustomPaint(painter: _RingPainter(v, stroke, p.surface3, color ?? p.accent), child: c),
        child: Center(child: child),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double v, sw;
  final Color bg, fg;
  _RingPainter(this.v, this.sw, this.bg, this.fg);
  @override
  void paint(Canvas c, Size s) {
    final r = Rect.fromLTWH(sw / 2, sw / 2, s.width - sw, s.height - sw);
    c.drawArc(r, 0, math.pi * 2, false, Paint()
      ..color = bg
      ..style = PaintingStyle.stroke
      ..strokeWidth = sw);
    if (v > 0) {
      c.drawArc(r, -math.pi / 2, math.pi * 2 * v, false, Paint()
        ..color = fg
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = sw);
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter o) => o.v != v || o.fg != fg || o.bg != bg;
}

class ProgressBar extends StatelessWidget {
  final double value;
  final double height;
  const ProgressBar(this.value, {super.key, this.height = 4});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: LinearProgressIndicator(value: value.clamp(0, 1), minHeight: height, backgroundColor: p.surface3, color: p.accent),
    );
  }
}

class H2Row extends StatelessWidget {
  final String title;
  final Widget? trailing;
  final EdgeInsets padding;
  const H2Row(this.title, {super.key, this.trailing, this.padding = const EdgeInsets.fromLTRB(18, 26, 18, 12)});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Padding(
      padding: padding,
      child: Row(children: [
        Expanded(
          child: Text(title.toUpperCase(),
              maxLines: 1, overflow: TextOverflow.ellipsis, style: sans(size: 11.5, w: FontWeight.w600, color: p.muted, spacing: 1.8)),
        ),
        ?trailing,
      ]),
    );
  }
}

class Eyebrow extends StatelessWidget {
  final String text;
  final bool dot;
  const Eyebrow(this.text, {super.key, this.dot = true});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      if (dot) ...[Container(width: 6, height: 6, decoration: BoxDecoration(color: p.accent, shape: BoxShape.circle)), const SizedBox(width: 7)],
      Flexible(
        child: Text(text.toUpperCase(),
            maxLines: 1, overflow: TextOverflow.ellipsis, style: sans(size: 10.5, w: FontWeight.w700, color: p.accent, spacing: 1.5)),
      ),
    ]);
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? hint;
  final Widget? action;
  final bool small;
  const EmptyState({super.key, required this.icon, required this.title, this.hint, this.action, this.small = false});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 30, vertical: small ? 26 : 40),
      child: Column(children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: p.line)),
          child: Icon(icon, size: 26, color: p.accent),
        ),
        const SizedBox(height: 14),
        Text(title, textAlign: TextAlign.center, style: sans(size: 15, w: FontWeight.w600, color: p.text)),
        if (hint != null) ...[
          const SizedBox(height: 6),
          Text(hint!, textAlign: TextAlign.center, style: sans(size: 13, color: p.muted, height: 1.5)),
        ],
        if (action != null) ...[const SizedBox(height: 14), action!],
      ]),
    );
  }
}

class Toggle extends StatelessWidget {
  final bool on;
  final ValueChanged<bool> onChanged;
  const Toggle({super.key, required this.on, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        onChanged(!on);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 48,
        height: 29,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: on ? p.accent : p.surface3, borderRadius: BorderRadius.circular(15)),
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutBack,
          alignment: on ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: 23,
            height: 23,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .3), blurRadius: 6, offset: const Offset(0, 2))],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Toasts
// ---------------------------------------------------------------------------
OverlayEntry? _toastEntry;

void toast(BuildContext context, String msg, {IconData icon = Icons.check_rounded}) {
  HapticFeedback.selectionClick();
  _toastEntry?.remove();
  final overlay = Overlay.of(context, rootOverlay: true);
  late OverlayEntry e;
  e = OverlayEntry(
    builder: (_) => _Toast(msg: msg, icon: icon, onDone: () {
      if (_toastEntry == e) {
        e.remove();
        _toastEntry = null;
      }
    }),
  );
  _toastEntry = e;
  overlay.insert(e);
}

class _Toast extends StatefulWidget {
  final String msg;
  final IconData icon;
  final VoidCallback onDone;
  const _Toast({required this.msg, required this.icon, required this.onDone});
  @override
  State<_Toast> createState() => _ToastState();
}

class _ToastState extends State<_Toast> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 280))..forward();
  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 2300), () async {
      if (!mounted) return;
      await c.reverse();
      widget.onDone();
    });
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).padding.bottom + 110;
    return Positioned(
      left: 24,
      right: 24,
      bottom: bottom,
      child: IgnorePointer(
        child: FadeTransition(
          opacity: c,
          child: SlideTransition(
            position: Tween(begin: const Offset(0, .4), end: Offset.zero).animate(CurvedAnimation(parent: c, curve: Curves.easeOutCubic)),
            child: Center(
              child: Material(
                color: Colors.transparent,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1F232C),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.white.withValues(alpha: .07)),
                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .4), blurRadius: 30, offset: const Offset(0, 12))],
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(widget.icon, size: 17, color: kAmber),
                    const SizedBox(width: 9),
                    Flexible(child: Text(widget.msg, style: sans(size: 13.5, w: FontWeight.w500, color: const Color(0xFFF2EDE3)))),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Bottom sheets
// ---------------------------------------------------------------------------
Future<T?> showSheet<T>(BuildContext context, Widget Function(BuildContext) builder) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: false,
    barrierColor: Colors.black.withValues(alpha: .52),
    constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * .86),
    builder: (c) => SheetFrame(child: builder(c)),
  );
}

class SheetFrame extends StatelessWidget {
  final Widget child;
  const SheetFrame({super.key, required this.child});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Stack(children: [
        SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 30),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Center(
              child: Container(
                  width: 38, height: 5, margin: const EdgeInsets.only(bottom: 14), decoration: BoxDecoration(color: p.line2, borderRadius: BorderRadius.circular(3))),
            ),
            child,
          ]),
        ),
        Positioned(
          top: 14,
          right: 14,
          child: GestureDetector(
            onTap: () => Navigator.of(context).pop(),
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(color: p.surface2, shape: BoxShape.circle),
              child: Icon(Icons.close_rounded, size: 17, color: p.muted),
            ),
          ),
        ),
      ]),
    );
  }
}

class SheetTitle extends StatelessWidget {
  final String title;
  final String? sub;
  const SheetTitle(this.title, {super.key, this.sub});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Padding(
      padding: const EdgeInsets.only(right: 40),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: serif(size: 19, w: FontWeight.w700, color: p.text, height: 1.25)),
        if (sub != null) ...[const SizedBox(height: 4), Text(sub!, style: sans(size: 13, color: p.muted, height: 1.5))],
      ]),
    );
  }
}

class SheetLabel extends StatelessWidget {
  final String text;
  final String? value;
  const SheetLabel(this.text, {super.key, this.value});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 10),
      child: Row(children: [
        Text(text.toUpperCase(), style: sans(size: 11, w: FontWeight.w600, color: p.muted, spacing: 1.5)),
        if (value != null) ...[const SizedBox(width: 6), Text(value!, style: sans(size: 12, w: FontWeight.w600, color: p.accent))],
      ]),
    );
  }
}

class ChoiceChips extends StatelessWidget {
  final List<(String, String)> items;
  final String value;
  final ValueChanged<String> onChanged;
  final bool serifFirst;
  const ChoiceChips({super.key, required this.items, required this.value, required this.onChanged, this.serifFirst = false});
  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (var i = 0; i < items.length; i++)
        GestureDetector(
          onTap: () => onChanged(items[i].$1),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: value == items[i].$1 ? p.accentSoft : p.surface2,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: value == items[i].$1 ? p.accent : p.line, width: value == items[i].$1 ? 1.5 : 1),
            ),
            child: Text(items[i].$2,
                style: (serifFirst && i == 0 ? serif(size: 13.5, w: FontWeight.w500) : sans(size: 13.5, w: FontWeight.w500)).copyWith(
                    color: value == items[i].$1 ? p.accent : p.text, fontWeight: value == items[i].$1 ? FontWeight.w600 : FontWeight.w500)),
          ),
        ),
    ]);
  }
}

// ---------------------------------------------------------------------------
// Book helpers shared by screens
// ---------------------------------------------------------------------------
String langName(String l) => langNames[l] ?? l.toUpperCase();

String fmtLabel(Book b) => switch (b.fmt) {
      Fmt.epub => 'EPUB',
      Fmt.pdf => 'PDF',
      Fmt.web => 'WEB',
      Fmt.txt => 'TXT',
      Fmt.libru => 'TXT',
      Fmt.gutenberg => 'TXT',
      Fmt.local => 'TXT',
      Fmt.unknown => 'IA',
    };

String ratingLine(AppState s, Book b) {
  if (b.ratingSrc == 'downloads') return s.t('downloadsN', [fmtCount(b.ratings, s.ui)]);
  if (b.rating <= 0) return '';
  final r = b.rating.toStringAsFixed(2);
  return '★ ${s.ui == 'en' ? r : r.replaceAll('.', ',')}${b.ratings > 0 ? ' · ${s.t('ratingsN', [fmtCount(b.ratings, s.ui)])}' : ''}';
}

String fmtBytes(int bytes, String ui) {
  final mb = bytes / 1048576;
  final s = mb < 0.1 ? '0.1' : mb.toStringAsFixed(1);
  return '${ui == 'en' ? s : s.replaceAll('.', ',')} ${ui == 'en' ? 'MB' : 'МБ'}';
}
