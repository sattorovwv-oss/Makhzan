import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../data/auth.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';

Future<void> signInFlow(BuildContext context) async {
  final s = AppScope.read(context);
  try {
    await AuthService.instance.signInWithGoogle();
    if (!AuthService.instance.signedIn) return; // browser flow finishes via deep link
    final name = AuthService.instance.profile?.fullName ?? '';
    if (context.mounted) toast(context, s.t('welcome', [name.isEmpty ? s.t('reader') : name.split(' ').first]), icon: Icons.waving_hand_rounded);
  } on AuthException catch (e) {
    if (!context.mounted) return;
    debugPrint('Google sign-in failed: $e');
    if (e.code == 'network') {
      toast(context, s.t('authNetwork'), icon: Icons.wifi_off_rounded);
      return;
    }
    // Native sign-in did not finish ("cancelled" is also what Android reports
    // when the app's OAuth client / SHA-1 is not set up) → offer the browser.
    final go = await showSheet<bool>(context, (c) {
      final p = Pal.of(c);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SheetTitle(s.t('authRetryTitle'), sub: s.t('authRetrySub')),
        const SizedBox(height: 20),
        Btn(s.t('authBrowser'), icon: Icons.open_in_browser_rounded, large: true, expand: true, onTap: () => Navigator.pop(c, true)),
        const SizedBox(height: 10),
        TextButton(
          onPressed: () => Navigator.pop(c, false),
          child: Text(s.t('cancel'), style: sans(size: 14, w: FontWeight.w600, color: p.muted)),
        ),
      ]);
    });
    if (go != true || !context.mounted) return;
    try {
      await AuthService.instance.signInWithBrowser();
    } catch (err) {
      if (context.mounted) toast(context, s.t('authFail'), icon: Icons.error_outline_rounded);
    }
  }
}

class GoogleSignInButton extends StatelessWidget {
  const GoogleSignInButton({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return ListenableBuilder(
      listenable: AuthService.instance,
      builder: (context, _) {
        final busy = AuthService.instance.busy;
        return Tap(
          onTap: busy ? null : () => signInFlow(context),
          child: Container(
            height: 52,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .25), blurRadius: 16, offset: const Offset(0, 6))],
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              if (busy)
                const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: Color(0xFF4285F4)))
              else
                const _GLogo(),
              const SizedBox(width: 12),
              Text(s.t('signInGoogle'), style: sans(size: 15, w: FontWeight.w600, color: const Color(0xFF1F1F1F))),
            ]),
          ),
        );
      },
    );
  }
}

/// The four-colour "G" mark drawn with arcs (no asset needed).
class _GLogo extends StatelessWidget {
  const _GLogo();
  @override
  Widget build(BuildContext context) => SizedBox(width: 22, height: 22, child: CustomPaint(painter: _GPainter()));
}

class _GPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final w = s.width * .2;
    final r = Rect.fromLTWH(w / 2, w / 2, s.width - w, s.height - w);
    Paint p(int color) => Paint()
      ..color = Color(color)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w;
    const d = 3.14159265 / 180;
    c.drawArc(r, -40 * d, -95 * d, false, p(0xFFEA4335)); // red (top)
    c.drawArc(r, -135 * d, -90 * d, false, p(0xFFFBBC05)); // yellow (left)
    c.drawArc(r, 135 * d, -90 * d, false, p(0xFF34A853)); // green (bottom)
    c.drawArc(r, 45 * d, -45 * d, false, p(0xFF4285F4)); // blue (right)
    c.drawLine(Offset(s.width / 2, s.height / 2), Offset(s.width - w / 2, s.height / 2), p(0xFF4285F4)..strokeCap = StrokeCap.butt);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Profile header: Google account (name, avatar, e-mail, Pro status) or sign-in.
class AccountCard extends StatelessWidget {
  const AccountCard({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Pal.of(context);
    return ListenableBuilder(
      listenable: AuthService.instance,
      builder: (context, _) {
        final auth = AuthService.instance;
        final pr = auth.profile;
        if (!auth.signedIn) {
          return Surface(
            margin: const EdgeInsets.fromLTRB(18, 14, 18, 0),
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                _avatar(p, null, s.t('guestTitle')),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(s.t('guestTitle'), style: serif(size: 22, w: FontWeight.w700, color: p.text)),
                    const SizedBox(height: 4),
                    Text(s.t('signInHint'), style: sans(size: 12.5, color: p.muted, height: 1.4)),
                  ]),
                ),
              ]),
              const SizedBox(height: 16),
              const GoogleSignInButton(),
            ]),
          );
        }
        final name = (pr?.fullName.isNotEmpty ?? false) ? pr!.fullName : s.t('reader');
        final email = pr?.email ?? auth.user?.email ?? '';
        return Surface(
          margin: const EdgeInsets.fromLTRB(18, 14, 18, 0),
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              _avatar(p, pr?.avatarUrl, name),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: serif(size: 21, w: FontWeight.w700, color: p.text)),
                  const SizedBox(height: 2),
                  Text(email, maxLines: 1, overflow: TextOverflow.ellipsis, style: sans(size: 12.5, color: p.muted)),
                ]),
              ),
            ]),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                child: Btn(s.t('signOut'), icon: Icons.logout_rounded, small: true, kind: BtnKind.ghost, expand: true, onTap: () async {
                  await auth.signOut();
                  if (context.mounted) toast(context, s.t('signedOut'), icon: Icons.logout_rounded);
                }),
              ),
            ]),
          ]),
        );
      },
    );
  }

  Widget _avatar(Pal p, String? url, String name) {
    final letter = Container(
      width: 58,
      height: 58,
      alignment: Alignment.center,
      decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [p.accent2, p.accent])),
      child: Text(name.isEmpty ? '?' : name.characters.first.toUpperCase(), style: serif(size: 23, w: FontWeight.w700, color: p.onAccent)),
    );
    if (url == null || url.isEmpty) return letter;
    return Container(
      width: 58,
      height: 58,
      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: p.accent, width: 2)),
      child: ClipOval(
        child: CachedNetworkImage(imageUrl: url, fit: BoxFit.cover, placeholder: (_, _) => letter, errorWidget: (_, _, _) => letter),
      ),
    );
  }
}
