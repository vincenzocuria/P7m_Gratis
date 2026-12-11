import 'dart:async';

import 'package:flutter/material.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import 'app_theme.dart';
import 'piattaforma.dart';

/// P7M Viewer Pro: acquisto unico su Google Play o App Store.
/// Apre i colori d'accento extra; lettura, verifica e salvataggio restano gratuiti.
class ProService {
  ProService._();
  static final ProService instance = ProService._();

  /// ID prodotto IAP: su iOS scoped per evitare conflitti con CategIA che già usa `pro_lifetime`.
  static String get productId => suApple ? 'app.vcuria.p7m_gratis.pro_lifetime' : 'pro_lifetime';

  bool _started = false;

  /// Ascolta gli acquisti e chiede a Google Play quelli già fatti (ripristino automatico).
  Future<void> init() async {
    if (_started) return;
    _started = true;
    try {
      final store = InAppPurchase.instance;
      if (!await store.isAvailable()) return;
      store.purchaseStream.listen(_onPurchases, onError: (_) {});
      // Su iPhone no: lì il ripristino chiede la password dell'Apple ID e Apple lo vuole solo
      // da «Ripristina»; gli acquisti rimasti a metà tornano da soli.
      if (!suApple) await store.restorePurchases();
    } catch (_) {
      // Senza Google Play l'app funziona lo stesso: Pro resta com'è.
    }
  }

  Future<void> _onPurchases(List<PurchaseDetails> purchases) async {
    for (final purchase in purchases) {
      if (purchase.productID != productId) continue;
      if (purchase.status == PurchaseStatus.purchased ||
          purchase.status == PurchaseStatus.restored) {
        await AppSettings.instance.setPro(true);
      }
      if (purchase.pendingCompletePurchase) {
        try {
          await InAppPurchase.instance.completePurchase(purchase);
        } catch (_) {}
      }
    }
  }

  Future<ProductDetails?> loadProduct() async {
    try {
      final store = InAppPurchase.instance;
      if (!await store.isAvailable()) return null;
      final response = await store.queryProductDetails({productId});
      return response.productDetails.isEmpty ? null : response.productDetails.first;
    } catch (_) {
      return null;
    }
  }

  Future<bool> buy(ProductDetails product) async {
    try {
      return await InAppPurchase.instance.buyNonConsumable(
        purchaseParam: PurchaseParam(productDetails: product),
      );
    } catch (_) {
      return false;
    }
  }

  Future<void> restore() async {
    try {
      await InAppPurchase.instance.restorePurchases();
    } catch (_) {}
  }
}

class ProPage extends StatefulWidget {
  const ProPage({super.key});

  @override
  State<ProPage> createState() => _ProPageState();
}

class _ProPageState extends State<ProPage> {
  late final Future<ProductDetails?> _product = ProService.instance.loadProduct();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('P7M Viewer Pro')),
      body: ValueListenableBuilder<bool>(
        valueListenable: AppSettings.instance.pro,
        builder: (context, active, _) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            Card(
              margin: EdgeInsets.zero,
              color: scheme.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    Icon(Icons.workspace_premium_outlined, size: 44, color: scheme.onPrimaryContainer),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Text(
                        active ? 'Pro è attivo. Grazie!' : 'Un solo acquisto, per sempre',
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: scheme.onPrimaryContainer,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            const _Benefit(
              icon: Icons.palette_outlined,
              title: 'Colori d’accento',
              text: 'Scegli fra Verde, Blu, Viola, Mattone, Ambra e Grafite, in tema Chiaro e Scuro.',
            ),
            const _Benefit(
              icon: Icons.favorite_outline,
              title: 'Sostieni lo sviluppo',
              text: 'Aiuti a mantenere l’app senza pubblicità e senza account.',
            ),
            const _Benefit(
              icon: Icons.lock_open_outlined,
              title: 'Tutto il resto resta gratis',
              text: 'Apertura, verifica delle firme, fatture XML, PDF e salvataggio non cambiano.',
            ),
            const SizedBox(height: 16),
            if (!active)
              FutureBuilder<ProductDetails?>(
                future: _product,
                builder: (context, snapshot) {
                  final product = snapshot.data;
                  final waiting = snapshot.connectionState != ConnectionState.done;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      FilledButton.icon(
                        key: const Key('pro_acquista'),
                        onPressed: product == null
                            ? null
                            : () async {
                                final started = await ProService.instance.buy(product);
                                if (!started && context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('Acquisto non avviato. Riprova più tardi.')),
                                  );
                                }
                              },
                        icon: const Icon(Icons.shopping_bag_outlined),
                        label: Text(
                          product != null
                              ? 'Sblocca Pro · ${product.price}'
                              : waiting
                              ? 'Carico il prezzo…'
                              : '$nomeNegozio non è disponibile ora',
                        ),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        key: const Key('pro_ripristina'),
                        onPressed: () async {
                          await ProService.instance.restore();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Controllo gli acquisti su $nomeNegozio…')),
                            );
                          }
                        },
                        icon: const Icon(Icons.restore),
                        label: const Text('Ho già comprato: ripristina'),
                      ),
                    ],
                  );
                },
              ),
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(
                'Il pagamento avviene solo nella finestra di $nomeNegozio. L’app non riceve dati di pagamento.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Benefit extends StatelessWidget {
  const _Benefit({required this.icon, required this.title, required this.text});
  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon),
    title: Text(title),
    subtitle: Text(text),
  );
}