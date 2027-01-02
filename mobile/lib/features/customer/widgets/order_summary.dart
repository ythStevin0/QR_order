import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/currency_formatter.dart';
import '../providers/customer_provider.dart';
import '../services/customer_api_service.dart';

class OrderSummary extends ConsumerWidget {
  const OrderSummary({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final price = ref.watch(quoteProvider);
    final colors = Theme.of(context).colorScheme;
    final count = ref.watch(customerProvider.select((s) => s.totalCartCount));
    final saved = colors.brightness == Brightness.dark
        ? const Color(0xFF8BE0B7)
        : const Color(0xFF07603E);
    Widget line(
      String label,
      String amount, {
      bool promo = false,
      bool total = false,
    }) {
      final style = TextStyle(
        fontSize: total ? 16 : 14,
        color: promo ? saved : colors.onSurface,
        fontWeight: total || promo ? FontWeight.w800 : FontWeight.w500,
      );
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(child: Text(label, style: style)),
            const SizedBox(width: 12),
            Flexible(
              child: Text(amount, style: style, textAlign: TextAlign.end),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
      ),
      child: price.when(
        skipLoadingOnRefresh: false,
        loading: () => const LinearProgressIndicator(
          semanticsLabel: 'Memeriksa harga dan promo',
        ),
        error: (error, _) => Column(
          children: [
            Semantics(
              liveRegion: true,
              child: Text(
                error is CheckoutBusy
                    ? error.toString()
                    : 'Harga belum terkonfirmasi. Periksa menu dan koneksi Anda.',
              ),
            ),
            TextButton(
              onPressed: () => ref.invalidate(quoteProvider),
              child: const Text('Coba lagi'),
            ),
          ],
        ),
        data: (quote) => Column(
          children: [
            line('Subtotal ($count item)', formatRupiah(quote.subtotal)),
            if (quote.discount > 0)
              line(
                'Promo ${quote.promotionName}',
                '−${formatRupiah(quote.discount)}',
                promo: true,
              ),
            line('Pajak', formatRupiah(quote.tax)),
            line('Layanan', formatRupiah(quote.service)),
            const Divider(height: 22),
            line('Total Pembayaran', formatRupiah(quote.total), total: true),
          ],
        ),
      ),
    );
  }
}
