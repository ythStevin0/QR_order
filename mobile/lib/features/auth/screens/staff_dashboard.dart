import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../customer/models/customer_models.dart';
import '../providers/auth_provider.dart';
import 'staff_actions.dart';
import 'counter_payment.dart';
import 'promotion_screen.dart';

class StaffDashboard extends ConsumerStatefulWidget {
  const StaffDashboard({super.key});

  @override
  ConsumerState<StaffDashboard> createState() => _StaffDashboardState();
}

class _StaffDashboardState extends ConsumerState<StaffDashboard> {
  static const _pageSize = 20;
  // A single keyset request can refresh at most 100 rows. Keep deeper history
  // intact until the cashier returns to the newest page via refresh.
  static const _maxRefreshSize = 100;
  final _orders = <CustomerOrderModel>[];
  String? _next;
  String? _error;
  bool _loading = false;
  Timer? _poll;
  CancelToken? _backgroundRequest;

  @override
  void initState() {
    super.initState();
    _load();
    if (ref.read(authProvider).stage == AppFlowStage.cashier) {
      _poll = Timer.periodic(const Duration(seconds: 4), (_) {
        if (_backgroundRequest == null &&
            _orders.length <= _maxRefreshSize &&
            ModalRoute.of(context)?.isCurrent == true &&
            WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
          _load(silent: true);
        }
      });
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    _backgroundRequest?.cancel();
    super.dispose();
  }

  Future<void> _load({String? cursor, bool silent = false}) async {
    if (_loading) return;
    final id = ref.read(authProvider).grant!.outletId;
    _backgroundRequest?.cancel();
    final token = silent ? CancelToken() : null;
    _backgroundRequest = token;
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final result = await ApiClient().dio.get(
        '/orders',
        cancelToken: token,
        queryParameters: {
          'outletId': id,
          'cursor': ?cursor,
          'limit': silent ? _orders.length.clamp(_pageSize, _maxRefreshSize) : _pageSize,
        },
      );
      if (!mounted || token?.isCancelled == true) return;
      final page = result.data['data'] as Map<String, dynamic>;
      final items = (page['data'] as List)
          .map((item) => CustomerOrderModel.fromJson(item))
          .toList();
      if (cursor == null) _orders.clear();
      _orders.addAll(items);
      _next = page['nextCursor'];
      _error = null;
    } on DioException {
      if (token?.isCancelled == true) return;
      _error = 'Tidak dapat memuat pesanan. Periksa koneksi server.';
    } finally {
      if (mounted && token?.isCancelled != true) {
        _backgroundRequest = null;
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _cancelUnpaid(CustomerOrderModel order) async {
    final outlet = ref.read(authProvider).grant!.outletId;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(order.isDineIn ? 'Batalkan pesanan Meja ${order.tableNumber}?' : 'Batalkan pesanan bawa pulang?'),
        content: Text('Kode ${order.id.substring(0, 8).toUpperCase()} • ${formatRupiah(order.total)}\n'
            'Pastikan pelanggan belum membayar.'
            '${order.isDineIn ? " Meja akan tersedia kembali." : ""}'
            '${order.discountAmount > 0 ? " Kuota promo akan dikembalikan." : ""}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Kembali')),
          FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('Batalkan pesanan')),
        ],
      ),
    );
    if (!mounted || confirm != true) return;
    try {
      await ApiClient().dio.post('/outlets/$outlet/unpaid-orders/${order.id}/cancel');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Pesanan dibatalkan.')));
    } on DioException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Pembatalan gagal. Periksa status pembayaran dan koneksi.'),
      ));
    }
    if (mounted) await _load();
  }

  Future<void> _collect(CustomerOrderModel order) async {
    final success = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => CounterPayment(order: order),
    );
    if (!mounted || success != true) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Pembayaran tercatat. Pesanan masuk ke dapur.'),
      ),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final actions = ref.read(authProvider.notifier);
    final admin = auth.stage == AppFlowStage.admin;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          admin ? 'Dashboard Admin' : 'Dashboard Kasir',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: 'QR meja',
            onPressed: actions.openTableSheet,
            icon: const Icon(Icons.qr_code),
          ),
          const StaffActions(),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                Text(
                  auth.session.displayName,
                  style: Theme.of(context).textTheme.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                Text(
                  'Outlet #${auth.grant!.outletId} • ${auth.session.username}',
                ),
                if (admin) ...[
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: actions.openCashier,
                        icon: const Icon(Icons.point_of_sale),
                        label: const Text('Buka Kasir'),
                      ),
                      OutlinedButton.icon(
                        onPressed: actions.openKds,
                        icon: const Icon(Icons.soup_kitchen),
                        label: const Text('Layar Dapur'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => PromotionScreen(outlet: auth.grant!.outletId),
                          ),
                        ),
                        icon: const Icon(Icons.local_offer_outlined),
                        label: const Text('Kelola Promo'),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 20),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Pesanan terbaru',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Segarkan pesanan',
                      onPressed: _loading ? null : _load,
                      icon: const Icon(Icons.refresh),
                    ),
                  ],
                ),
                if (_loading) const LinearProgressIndicator(),
                if (_error != null) Text(_error!),
                if (!_loading && _orders.isEmpty && _error == null)
                  const Padding(
                    padding: EdgeInsets.only(top: 64),
                    child: Center(
                      child: Text('Belum ada pesanan di outlet ini.'),
                    ),
                  ),
                for (final order in _orders)
                  Card(
                    margin: const EdgeInsets.symmetric(vertical: 6),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${order.isDineIn ? "Meja ${order.tableNumber}" : order.customerName ?? "Take Away"} • ${order.id.substring(0, 8).toUpperCase()}',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            order.items
                                .map((i) => '${i.quantity}× ${i.itemName}')
                                .join(', '),
                          ),
                          if (order.discountAmount > 0)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text('Diskon ${order.promotionName}  −${formatRupiah(order.discountAmount)}'),
                            ),
                          const Divider(height: 24),
                          Wrap(
                            spacing: 16,
                            runSpacing: 6,
                            children: [
                              Text(
                                formatRupiah(order.total),
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                order.statusLabel,
                                style: TextStyle(
                                  color: order.status == 'PENDING_PAYMENT'
                                      ? AppTheme.primaryOrange
                                      : null,
                                ),
                              ),
                            ],
                          ),
                          if (!admin && order.status == 'PENDING_PAYMENT') ...[
                            const SizedBox(height: 10),
                            Wrap(spacing: 12, children: [
                              FilledButton(
                                onPressed: _loading ? null : () => _collect(order),
                                child: const Text('Terima pembayaran'),
                              ),
                              if (order.isDineIn || order.discountAmount > 0)
                                TextButton(
                                  onPressed: _loading ? null : () => _cancelUnpaid(order),
                                  child: const Text('Batalkan pesanan'),
                                ),
                            ]),
                          ],
                        ],
                      ),
                    ),
                  ),
                if (_next != null)
                  TextButton(
                    onPressed: _loading ? null : () => _load(cursor: _next),
                    child: const Text('Pesanan sebelumnya'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
