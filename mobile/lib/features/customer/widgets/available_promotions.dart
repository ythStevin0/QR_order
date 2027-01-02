import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/network/api_client.dart';
import '../../../core/utils/currency_formatter.dart';
import '../providers/customer_provider.dart';

final availablePromotionsProvider = FutureProvider.autoDispose((ref) async {
  final outlet = ref.watch(customerProvider.select((s) => s.outletId));
  final response = await ApiClient().dio.get('/outlets/$outlet/promotions');
  return (response.data['data'] as List).cast<Map<String, dynamic>>();
}, retry: (count, error) => null);

class AvailablePromotions extends ConsumerWidget {
  const AvailablePromotions({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final offers = ref.watch(availablePromotionsProvider).asData?.value;
    if (offers == null || offers.isEmpty) return const SizedBox.shrink();
    final menu = ref.watch(customerProvider.select((s) => s.menuItems));
    final color = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Material(
        color: color.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        child: ExpansionTile(
          shape: const Border(),
          collapsedShape: const Border(),
          leading: const Icon(Icons.local_offer_outlined),
          title: Text(
            offers.length == 1
                ? '${offers.first['name']} · ${offers.first['percentOff']}%'
                : '${offers.length} promo tersedia',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
          subtitle: const Text('Diskon terbaik otomatis di keranjang'),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          children: offers.map((offer) {
            final ids = offer['menuIds'] as List;
            final names = menu
                .where((m) => ids.contains(m.id))
                .map((m) => m.name)
                .join(', ');
            final end = DateFormat('dd/MM/yyyy HH:mm')
                .format(DateTime.parse(offer['endsAt']).toLocal());
            return ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                '${offer['name']} · ${offer['percentOff']}% hingga ${formatRupiah(offer['discountCap'])}',
              ),
              subtitle: Text(
                '${ids.isEmpty ? "Semua menu" : names}\nMin. ${formatRupiah(offer['minimum'])} untuk menu promo. Berlaku sampai $end selama kuota tersedia.',
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}
