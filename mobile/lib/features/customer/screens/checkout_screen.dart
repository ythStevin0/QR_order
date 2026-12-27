import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../auth/providers/auth_provider.dart';
import '../models/customer_models.dart';
import '../providers/customer_provider.dart';
import '../widgets/qris_payment_sheet.dart';

enum _PaymentMethod { qris, cash, edc }

class CheckoutScreen extends ConsumerStatefulWidget {
  const CheckoutScreen({super.key});

  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends ConsumerState<CheckoutScreen> {
  final TextEditingController _nameController = TextEditingController();
  late _PaymentMethod _method;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final state = ref.read(customerProvider);
    _nameController.text = state.customerName;
    _method = state.outletContext?.qrisEnabled == true
        ? _PaymentMethod.qris
        : _PaymentMethod.cash;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _submitCheckout() async {
    final state = ref.read(customerProvider);
    final notifier = ref.read(customerProvider.notifier);
    final api = ref.read(customerApiServiceProvider);

    if (state.cart.isEmpty || _isSubmitting) return;
    if (state.isLoadingMenu || !state.hasValidContext || state.outletContext?.outletIsOpen != true ||
        (_method == _PaymentMethod.qris && state.outletContext?.qrisEnabled != true)) {
      setState(() => _errorMessage = 'Periksa kembali meja dan metode pembayaran sebelum memesan.');
      return;
    }

    if (state.orderType == 'DINE_IN' && state.tableNumber.trim().isEmpty) {
      setState(() {
        _errorMessage =
            'Meja belum terdeteksi. Silakan scan QR meja terlebih dahulu atau pilih Bawa Pulang (Take Away).';
      });
      return;
    }

    final enteredName = _nameController.text.trim();
    if (state.orderType == 'TAKE_AWAY' && enteredName.isEmpty) {
      setState(() {
        _errorMessage =
            'Nama pemesan wajib diisi untuk pesanan Take Away agar antrean bisa dipanggil.';
      });
      return;
    }

    notifier.setCustomerName(enteredName);
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      final createdOrder = await api.createOrder(
        outletId: state.outletId,
        orderType: state.orderType,
        tableNumber: state.orderType == 'DINE_IN' ? state.tableNumber : null,
        customerName: enteredName,
        notes: state.orderNotes,
        items: state.cart,
      );

      CustomerOrderModel? submittedOrder;
      if (_method == _PaymentMethod.qris) {
        final payment = await api.createQrisPayment(createdOrder.id);
        if (payment.orderId != createdOrder.id || payment.amount != createdOrder.total ||
            payment.status != 'PENDING' || payment.qrImageUrl == null) {
          throw Exception('QRIS belum dapat diverifikasi. Periksa status pesanan sebelum membayar.');
        }
        if (!mounted) return;
        submittedOrder = await showModalBottomSheet<CustomerOrderModel>(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (_) => QrisPaymentSheet(
            order: createdOrder,
            payment: payment,
          ),
        );
      } else {
        // Only an authenticated cashier can confirm a counter payment.
        submittedOrder = createdOrder;
      }

      if (!mounted) return;
      if (submittedOrder != null) {
        api.finishCheckout();
        notifier.trackOrder(submittedOrder);
        await _showOrderDoneDialog(submittedOrder);
      } else {
        setState(() {
          _isSubmitting = false;
          _errorMessage =
              'Pembayaran QRIS belum diselesaikan. Anda dapat mencoba konfirmasi ulang.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _errorMessage = e.toString().replaceFirst('Exception: ', '');
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  Future<void> _showOrderDoneDialog(CustomerOrderModel order) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black.withValues(alpha: 0.55),
      builder: (ctx) => Dialog(
        backgroundColor: Theme.of(context).cardColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF3EB),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppTheme.primaryOrange.withValues(alpha: 0.35),
                    width: 2,
                  ),
                ),
                child: const Icon(
                  Icons.celebration_rounded,
                  size: 36,
                  color: AppTheme.primaryOrange,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                order.status == 'PENDING_PAYMENT' ? 'Bayar di kasir' : 'Pesanan Berhasil!',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Semantics(
                container: true,
                child: Text(
                  order.status == 'PENDING_PAYMENT'
                      ? 'Tunjukkan kode ${order.id.substring(0, 8).toUpperCase()} ke kasir untuk membayar ${formatRupiah(order.total)} dengan ${_method == _PaymentMethod.cash ? "tunai" : "kartu EDC"}. Pesanan akan masuk dapur setelah pembayaran dikonfirmasi.'
                      : order.orderType == 'TAKE_AWAY'
                      ? 'Pesanan Anda telah dikonfirmasi dengan Nomor Antrean #${order.queueNumber ?? "-"} dan langsung masuk ke dapur.'
                      : 'Pesanan Meja ${order.tableNumber ?? "-"} telah dikonfirmasi dan langsung masuk ke antrean dapur.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.45,
                    color: Colors.grey.shade600,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: 120,
                height: 42,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryOrange,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'OK',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (!mounted) return;
    ref.read(customerProvider.notifier).setTab(0);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(customerProvider);
    final notifier = ref.read(customerProvider.notifier);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final softFill = isDark ? AppTheme.surfaceDark : AppTheme.inputFillLight;

    return MobileViewportFrame(
      child: Scaffold(
        backgroundColor: isDark ? AppTheme.darkBg : Colors.white,
        body: SafeArea(
          child: Column(
            children: [
              // Top bar matching "Check out" in photo
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Row(
                  children: [
                    InkWell(
                      onTap: () => Navigator.of(context).pop(),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: softFill,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.arrow_back_ios_new_rounded,
                          size: 16,
                        ),
                      ),
                    ),
                    const Expanded(
                      child: Text(
                        'Checkout',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 38),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 20),
                  children: [
                    const Text(
                      'Tipe & Lokasi Pesanan',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 10),
                    // Dine-In Card (locked to scanned QR table, or prompts QR scan)
                    _ContextSelectionCard(
                      selected: state.orderType == 'DINE_IN',
                      icon: Icons.table_restaurant_rounded,
                      title: 'Makan di Tempat (Dine-In)',
                      subtitle: state.tableNumber.isNotEmpty
                          ? 'Meja ${state.tableNumber} • ${state.outletContext?.outletName ?? ""}'
                          : 'Scan barcode/QR di meja untuk memesan Dine-In',
                      onTap: () {
                        if (state.tableNumber.isNotEmpty) {
                          notifier.setOrderContext(
                            orderType: 'DINE_IN',
                            tableNumber: state.tableNumber,
                          );
                        } else {
                          Navigator.of(context).pop();
                          ref.read(authProvider.notifier).openScanQr();
                        }
                      },
                      trailing: InkWell(
                        onTap: () {
                          Navigator.of(context).pop();
                          ref.read(authProvider.notifier).openScanQr();
                        },
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: state.orderType == 'DINE_IN'
                                ? Colors.white.withValues(alpha: 0.25)
                                : AppTheme.primaryOrangeLight,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            state.tableNumber.isNotEmpty
                                ? 'Scan Ulang'
                                : 'Scan QR',
                            style: TextStyle(
                              color: state.orderType == 'DINE_IN'
                                  ? Colors.white
                                  : AppTheme.primaryOrange,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    // Take Away Card
                    _ContextSelectionCard(
                      selected: state.orderType == 'TAKE_AWAY',
                      icon: Icons.shopping_bag_rounded,
                      title: 'Bawa Pulang (Take Away)',
                      subtitle:
                          'Ambil langsung di konter kasir dengan nomor antrean',
                      onTap: () => notifier.setOrderContext(
                        orderType: 'TAKE_AWAY',
                      ),
                    ),
                    if (state.orderType == 'TAKE_AWAY') ...[
                      const SizedBox(height: 12),
                      TextField(
                        controller: _nameController,
                        onChanged: (v) {
                          notifier.setCustomerName(v);
                          if (_errorMessage != null) {
                            setState(() => _errorMessage = null);
                          }
                        },
                        decoration: InputDecoration(
                          labelText: 'Nama Pemesan * (Wajib Take Away)',
                          hintText: 'Masukkan nama Anda untuk dipanggil',
                          prefixIcon: const Icon(Icons.person_outline_rounded),
                          filled: true,
                          fillColor: softFill,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    const Text(
                      'Metode Pembayaran',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (state.outletContext?.qrisEnabled == true) ...[
                      _PaymentRadioCard(
                        selected: _method == _PaymentMethod.qris,
                        icon: Icons.qr_code_2_rounded,
                        title: 'QRIS (e-Wallet & Mobile Banking)',
                        subtitle: 'Pindai QR dan tunggu konfirmasi pembayaran',
                        onTap: () => setState(() => _method = _PaymentMethod.qris),
                      ),
                      const SizedBox(height: 8),
                    ],
                    _PaymentRadioCard(
                      selected: _method == _PaymentMethod.cash,
                      icon: Icons.payments_outlined,
                      title: 'Tunai di Kasir (Cash)',
                      subtitle: 'Bayar tunai langsung melalui kasir outlet',
                      onTap: () => setState(() => _method = _PaymentMethod.cash),
                    ),
                    const SizedBox(height: 8),
                    _PaymentRadioCard(
                      selected: _method == _PaymentMethod.edc,
                      icon: Icons.credit_card_rounded,
                      title: 'Kartu Debit / Kredit (EDC)',
                      subtitle: 'Pembayaran melalui mesin EDC di kasir',
                      onTap: () => setState(() => _method = _PaymentMethod.edc),
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'Ringkasan Pesanan',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: softFill,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Subtotal (${state.totalCartCount} item)',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: Colors.grey.shade700,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                formatRupiah(state.subtotal),
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Pajak & Biaya Layanan',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: Colors.grey.shade700,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                formatRupiah(state.taxAndServiceAmount),
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 10),
                            child: Divider(height: 1),
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Total Pembayaran',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                formatRupiah(state.grandTotal),
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.primaryOrange,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (_errorMessage != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.red.shade200),
                        ),
                        child: Text(
                          _errorMessage!,
                          style: TextStyle(
                            color: Colors.red.shade700,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    SizedBox(
                      height: 50,
                      child: ElevatedButton(
                        onPressed: _isSubmitting ? null : _submitCheckout,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primaryOrange,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: _isSubmitting
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                _method == _PaymentMethod.qris ? 'Konfirmasi Pembayaran' : 'Pesan dan Bayar di Kasir',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ContextSelectionCard extends StatelessWidget {
  final bool selected;
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Widget? trailing;

  const _ContextSelectionCard({
    required this.selected,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? AppTheme.primaryOrange : Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? AppTheme.primaryOrange : Colors.grey.shade300,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: selected
                    ? Colors.white
                    : AppTheme.primaryOrange.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                color: AppTheme.primaryOrange,
                size: 20,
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
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: selected ? Colors.white : null,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: selected
                          ? Colors.white.withValues(alpha: 0.9)
                          : Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

class _PaymentRadioCard extends StatelessWidget {
  final bool selected;
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _PaymentRadioCard({
    required this.selected,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: selected
              ? AppTheme.primaryOrangeLight
              : Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? AppTheme.primaryOrange : Colors.grey.shade300,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              color: selected ? AppTheme.primaryOrange : Colors.grey.shade700,
              size: 22,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              color: selected ? AppTheme.primaryOrange : Colors.grey.shade400,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}
