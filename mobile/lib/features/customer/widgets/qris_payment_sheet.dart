import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/qr_code_matrix.dart';
import '../models/customer_models.dart';
import '../providers/customer_provider.dart';

class QrisPaymentSheet extends ConsumerStatefulWidget {
  final CustomerOrderModel order;
  final CustomerPaymentModel payment;

  const QrisPaymentSheet({
    super.key,
    required this.order,
    required this.payment,
  });

  @override
  ConsumerState<QrisPaymentSheet> createState() => _QrisPaymentSheetState();
}

class _QrisPaymentSheetState extends ConsumerState<QrisPaymentSheet> {
  Timer? _countdownTimer;
  Timer? _pollTimer;
  int _secondsLeft = 15 * 60;
  bool _isSimulating = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _updateCountdown();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _updateCountdown();
    });
    _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) async {
      await _checkOrderStatus();
    });
  }

  void _updateCountdown() {
    final expiresAt = widget.payment.expiresAt;
    if (expiresAt == null) {
      if (_secondsLeft > 0 && mounted) {
        setState(() => _secondsLeft -= 1);
      }
      return;
    }
    final diff = expiresAt.difference(DateTime.now()).inSeconds;
    if (mounted) {
      setState(() => _secondsLeft = diff > 0 ? diff : 0);
    }
  }

  Future<void> _checkOrderStatus() async {
    try {
      final latest = await ref
          .read(customerApiServiceProvider)
          .getOrderById(widget.order.id);
      if (latest.status == 'CANCELLED' && mounted) {
        ref.read(customerApiServiceProvider).finishCheckout();
        Navigator.of(context).pop();
      } else if (latest.status != 'PENDING_PAYMENT' && mounted) {
        Navigator.of(context).pop(latest);
      }
    } catch (_) {
      // Ignore transient poll errors
    }
  }

  Future<void> _simulatePayment() async {
    setState(() {
      _isSimulating = true;
      _errorText = null;
    });
    try {
      final api = ref.read(customerApiServiceProvider);
      await api.simulateQrisWebhook(widget.order.id, widget.payment.reference);
      final latest = await api.getOrderById(widget.order.id);
      if (mounted) {
        Navigator.of(context).pop(latest);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSimulating = false;
          _errorText = 'Gagal simulasi webhook: $e';
        });
      }
    }
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _pollTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mins = (_secondsLeft ~/ 60).toString().padLeft(2, '0');
    final secs = (_secondsLeft % 60).toString().padLeft(2, '0');
    final isExpired = _secondsLeft <= 0;

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: AppTheme.primaryOrangeLight,
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.qr_code_2_rounded,
                    size: 16,
                    color: AppTheme.primaryOrange,
                  ),
                  SizedBox(width: 6),
                  Text(
                    'QRIS Pembayaran Instan',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.primaryOrange,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Total Pembayaran',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
            Text(
              formatRupiah(widget.payment.amount),
              style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.grey.shade200, width: 1.5),
              ),
              child: isExpired
                  ? const Padding(
                      padding: EdgeInsets.all(32),
                      child: Column(
                        children: [
                          Icon(
                            Icons.timer_off_rounded,
                            size: 40,
                            color: Colors.red,
                          ),
                          SizedBox(height: 8),
                          Text(
                            'QRIS Kedaluwarsa',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    )
                  : widget.payment.qrImageUrl != null
                  ? Image.network(
                      widget.payment.qrImageUrl!,
                      width: 176,
                      height: 176,
                    )
                  : RealQrCodeWidget(data: widget.payment.qrString, size: 176),
            ),
            const SizedBox(height: 8),
            Text(
              'Ref: ${widget.payment.reference}',
              style: TextStyle(
                fontSize: 11,
                fontFamily: 'monospace',
                color: Colors.grey.shade500,
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: Colors.amber.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.amber.shade200),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.schedule_rounded,
                    size: 16,
                    color: Colors.amber.shade800,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Berlaku $mins:$secs',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Colors.amber.shade900,
                    ),
                  ),
                ],
              ),
            ),
            if (_errorText != null) ...[
              const SizedBox(height: 10),
              Text(
                _errorText!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, color: Colors.red),
              ),
            ],
            const SizedBox(height: 16),
            if (widget.payment.simulation)
              SizedBox(
                width: double.infinity,
                height: 46,
                child: ElevatedButton.icon(
                  onPressed: (_isSimulating || isExpired)
                      ? null
                      : _simulatePayment,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF16A34A),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: _isSimulating
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.auto_awesome_rounded, size: 18),
                  label: Text(
                    _isSimulating
                        ? 'Memproses Webhook...'
                        : 'Simulasi Bayar Berhasil (Mode Demo)',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class OrderStatusTrackerSheet extends ConsumerWidget {
  const OrderStatusTrackerSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final order = ref.watch(customerProvider).activeOrder;
    if (order == null) {
      return const SizedBox.shrink();
    }

    final steps = [
      ('PAID', 'Lunas', 'Pesanan diterima & masuk antrean dapur'),
      ('PREPARING', 'Sedang Dimasak', 'Koki sedang menyiapkan hidangan Anda'),
      (
        'READY',
        'Siap Saji',
        order.orderType == 'TAKE_AWAY'
            ? 'Silakan ambil di konter kasir'
            : 'Pesanan segera diantar ke Meja ${order.tableNumber ?? "-"}',
      ),
      ('COMPLETED', 'Selesai', 'Pesanan telah diterima pelanggan'),
    ];

    int currentIdx = switch (order.status) {
      'PAID' => 0,
      'PREPARING' => 1,
      'READY' => 2,
      'COMPLETED' => 3,
      _ => -1,
    };

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.primaryOrange,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        order.orderType == 'TAKE_AWAY'
                            ? 'Antrean Take Away'
                            : 'Pesanan Makan di Tempat',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        order.orderType == 'TAKE_AWAY'
                            ? '#${order.queueNumber ?? "-"} • ${order.customerName ?? "Tamu"}'
                            : 'Meja ${order.tableNumber ?? "-"}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    onPressed: () => ref
                        .read(customerProvider.notifier)
                        .refreshActiveOrder(),
                    icon: const Icon(
                      Icons.refresh_rounded,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            ...List.generate(steps.length, (i) {
              final (_, title, desc) = steps[i];
              final isDone = currentIdx > i;
              final isCurrent = currentIdx == i;
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isCurrent
                            ? AppTheme.primaryOrange
                            : isDone
                            ? const Color(0xFF16A34A)
                            : Colors.grey.shade300,
                      ),
                      child: Icon(
                        isDone || isCurrent
                            ? Icons.check_rounded
                            : Icons.circle,
                        size: isDone || isCurrent ? 16 : 8,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: isCurrent
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: isCurrent ? AppTheme.primaryOrange : null,
                            ),
                          ),
                          Text(
                            desc,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
            const Divider(),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Total Dibayar',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  formatRupiah(order.total),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: AppTheme.primaryOrange,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
