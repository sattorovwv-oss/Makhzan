import 'package:flutter/material.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import '../data/auth.dart';
import '../data/billing.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'auth_ui.dart';

/// Opens the Pro paywall. Returns true if the user is Pro afterwards.
Future<bool> openPro(BuildContext context) async {
  await Navigator.of(context).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const ProScreen()));
  return AuthService.instance.isPro;
}

/// Gate: runs [action] for Pro users, otherwise shows the paywall.
Future<void> requirePro(BuildContext context, VoidCallback action) async {
  if (AuthService.instance.isPro) return action();
  final s = AppScope.read(context);
  toast(context, s.t('proOnly'), icon: Icons.workspace_premium_rounded);
  if (await openPro(context)) action();
}

class ProScreen extends StatefulWidget {
  const ProScreen({super.key});
  @override
  State<ProScreen> createState() => _ProScreenState();
}

class _ProScreenState extends State<ProScreen> {
  String? selected;

  @override
  void initState() {
    super.initState();
    BillingService.instance.loadProducts();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = Pal.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([BillingService.instance, AuthService.instance]),
      builder: (context, _) {
        final bill = BillingService.instance;
        final auth = AuthService.instance;
        final products = bill.products;
        selected ??= products.isNotEmpty ? products.last.id : null;
        final sel = products.where((x) => x.id == selected).firstOrNull;
        return Scaffold(
          backgroundColor: p.bg,
          body: Stack(children: [
            Positioned(
              top: -120,
              left: -80,
              right: -80,
              height: 420,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(colors: [p.accent.withValues(alpha: .28), p.bg.withValues(alpha: 0)], radius: .7),
                ),
              ),
            ),
            SafeArea(
              child: ListView(padding: const EdgeInsets.fromLTRB(22, 8, 22, 30), children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: IcBtn(Icons.close_rounded, onTap: () => Navigator.of(context).pop(), tip: s.t('close')),
                ),
                const SizedBox(height: 8),
                Center(
                  child: Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(colors: [p.accent2, p.accent], begin: Alignment.topLeft, end: Alignment.bottomRight),
                      boxShadow: [BoxShadow(color: p.accent.withValues(alpha: .45), blurRadius: 40)],
                    ),
                    child: Icon(Icons.workspace_premium_rounded, size: 42, color: p.onAccent),
                  ),
                ),
                const SizedBox(height: 20),
                Text(s.t('proTitle'), textAlign: TextAlign.center, style: serif(size: 30, w: FontWeight.w700, color: p.text)),
                const SizedBox(height: 6),
                Text(s.t('proSub'), textAlign: TextAlign.center, style: sans(size: 15, color: p.muted, height: 1.5)),
                const SizedBox(height: 24),
                for (final (ic, k) in [
                  (Icons.download_for_offline_rounded, 'proF1'),
                  (Icons.diamond_outlined, 'proF2'),
                  (Icons.cloud_done_outlined, 'proF3'),
                  (Icons.favorite_outline_rounded, 'proF4'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(11)),
                        child: Icon(ic, size: 18, color: p.accent),
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: Text(s.t(k), style: sans(size: 14.5, color: p.text))),
                    ]),
                  ),
                const SizedBox(height: 14),
                if (auth.isPro)
                  Surface(
                    child: Row(children: [
                      Icon(Icons.verified_rounded, color: p.accent),
                      const SizedBox(width: 10),
                      Text(s.t('proActive'), style: sans(size: 15, w: FontWeight.w600, color: p.text)),
                    ]),
                  )
                else if (!auth.signedIn) ...[
                  Text(s.t('proNeedSignIn'), textAlign: TextAlign.center, style: sans(size: 13.5, color: p.muted)),
                  const SizedBox(height: 12),
                  const GoogleSignInButton(),
                ] else ...[
                  if (bill.state == BillingState.loading)
                    Center(child: Padding(padding: const EdgeInsets.all(20), child: CircularProgressIndicator(color: p.accent)))
                  else if (products.isEmpty)
                    Surface(
                      child: Row(children: [
                        Icon(Icons.info_outline_rounded, color: p.muted, size: 18),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(bill.state == BillingState.unavailable ? s.t('storeNA') : s.t('productsNA'),
                              style: sans(size: 13, color: p.muted, height: 1.45)),
                        ),
                      ]),
                    )
                  else
                    for (final pd in products) _plan(s, p, pd),
                  const SizedBox(height: 16),
                  Btn(
                    bill.state == BillingState.pending ? s.t('proPending') : s.t('subscribe'),
                    icon: Icons.workspace_premium_rounded,
                    large: true,
                    expand: true,
                    onTap: sel == null || bill.state == BillingState.pending ? null : () => bill.buy(sel),
                  ),
                  if (bill.lastError != null) ...[
                    const SizedBox(height: 10),
                    Text(bill.lastError == 'verify' ? s.t('proVerifyFail') : bill.lastError!,
                        textAlign: TextAlign.center, style: sans(size: 12.5, color: p.danger)),
                  ],
                  TextButton(
                    onPressed: bill.state == BillingState.pending ? null : bill.restore,
                    child: Text(s.t('restore'), style: sans(size: 13.5, w: FontWeight.w600, color: p.accent)),
                  ),
                ],
                const SizedBox(height: 8),
                Text(s.t('proTerms'), textAlign: TextAlign.center, style: sans(size: 11.5, color: p.faint, height: 1.5)),
              ]),
            ),
          ]),
        );
      },
    );
  }

  Widget _plan(AppState s, Pal p, ProductDetails pd) {
    final on = pd.id == selected;
    final yearly = pd.id.contains('year');
    return GestureDetector(
      onTap: () => setState(() => selected = pd.id),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: on ? p.accentSoft : p.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: on ? p.accent : p.line2, width: on ? 2 : 1),
        ),
        child: Row(children: [
          Icon(on ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: on ? p.accent : p.muted),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(yearly ? s.t('yearly') : s.t('monthly'), style: sans(size: 15, w: FontWeight.w600, color: p.text)),
              if (pd.description.isNotEmpty) Text(pd.description, maxLines: 2, style: sans(size: 12, color: p.muted)),
            ]),
          ),
          Text(pd.price, style: serif(size: 17, w: FontWeight.w700, color: p.text)),
        ]),
      ),
    );
  }
}
