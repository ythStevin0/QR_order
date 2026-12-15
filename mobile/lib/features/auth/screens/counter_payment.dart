import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/network/api_client.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../customer/models/customer_models.dart';

class CounterPayment extends StatefulWidget {
  final CustomerOrderModel order;
  const CounterPayment({super.key, required this.order});

  @override
  State<CounterPayment> createState() => _CounterPaymentState();
}

class _CounterPaymentState extends State<CounterPayment> {
  bool _cash = true;
  bool _saving = false;
  String _bank = '', _approval = '', _lastFour = '', _card = 'DEBIT';
  int _amount = 0;
  String? _error;

  Future<void> _pay() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final method = _cash ? 'cash' : 'edc';
      await ApiClient().dio.post(
        '/orders/${widget.order.id}/payment/$method',
        data: _cash
            ? {'tenderedAmount': _amount}
            : {
                'bankName': _bank,
                'approvalCode': _approval,
                'maskedCardNumber': 'XXXX-XXXX-XXXX-$_lastFour',
                'cardType': _card,
              },
      );
      if (mounted) Navigator.pop(context, true);
    } on DioException {
      if (!mounted) return;
      setState(() {
        _error = 'Pembayaran belum dapat dikonfirmasi. Segarkan pesanan sebelum mencoba lagi.';
        _saving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final change = _amount - widget.order.total;
    final valid = _cash
        ? change >= 0
        : _bank.isNotEmpty && _approval.isNotEmpty && _lastFour.length == 4;
    return PopScope(
      canPop: !_saving,
      child: AlertDialog(
        scrollable: true,
        title: Text('Tagihan ${formatRupiah(widget.order.total)}'),
        content: AbsorbPointer(
          absorbing: _saving,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: true, label: Text('Tunai')),
                  ButtonSegment(value: false, label: Text('EDC')),
                ],
                selected: {_cash},
                onSelectionChanged: (v) => setState(() {
                  _cash = v.first;
                  _amount = 0;
                  _bank = _approval = _lastFour = '';
                }),
              ),
              if (_cash) ...[
                TextField(
                  key: const ValueKey('cash'),
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(12),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Uang diterima (Rp)',
                  ),
                  onChanged: (v) =>
                      setState(() => _amount = int.tryParse(v) ?? 0),
                ),
                const SizedBox(height: 10),
                Text(
                  change < 0
                      ? 'Kurang ${formatRupiah(-change)}'
                      : 'Kembalian ${formatRupiah(change)}',
                ),
              ] else ...[
                DropdownButton<String>(
                  value: _card,
                  isExpanded: true,
                  items: const [
                    DropdownMenuItem(value: 'DEBIT', child: Text('Debit')),
                    DropdownMenuItem(value: 'CREDIT', child: Text('Kredit')),
                  ],
                  onChanged: (value) => setState(() => _card = value!),
                ),
                TextField(
                  decoration: const InputDecoration(labelText: 'Bank'),
                  maxLength: 50,
                  onChanged: (v) => setState(() => _bank = v.trim()),
                ),
                TextField(
                  decoration: const InputDecoration(
                    labelText: 'Kode persetujuan EDC',
                  ),
                  maxLength: 50,
                  onChanged: (v) => setState(() => _approval = v.trim()),
                ),
                TextField(
                  decoration: const InputDecoration(
                    labelText: '4 digit terakhir kartu',
                  ),
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(4),
                  ],
                  onChanged: (v) => setState(() => _lastFour = v),
                ),
              ],
              if (_error != null)
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: valid && !_saving ? _pay : null,
            child: Text(_saving ? 'Menyimpan…' : 'Konfirmasi lunas'),
          ),
        ],
      ),
    );
  }
}
