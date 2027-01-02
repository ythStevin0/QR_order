import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../core/network/api_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../customer/models/customer_models.dart';

String _date(DateTime value) =>
    DateFormat('dd/MM/yyyy HH:mm').format(value.toLocal());

class PromotionScreen extends StatefulWidget {
  const PromotionScreen({super.key, required this.outlet});
  final int outlet;

  @override
  State<PromotionScreen> createState() => _PromotionScreenState();
}

class _PromotionScreenState extends State<PromotionScreen> {
  final _api = ApiClient().dio;
  String get _path => '/admin/outlets/${widget.outlet}/promotions';
  List<Map<String, dynamic>> _offers = [];
  List<CustomerMenuItem> _menu = [];
  bool _busy = false;
  bool _hasMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool more = false}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final responses = await Future.wait([
        _api.get(
          _path,
          queryParameters: {if (more) 'before': _offers.last['id']},
        ),
        _api.get('/outlets/${widget.outlet}/menu'),
      ]);
      final page = (responses.first.data['data'] as List)
          .cast<Map<String, dynamic>>();
      _hasMore = page.length == 50;
      _offers = [if (more) ..._offers, ...page];
      _menu = [
        for (final row in responses.last.data['data'])
          CustomerMenuItem.fromJson(row),
      ];
    } catch (_) {
      _error = 'Promo belum dapat dimuat. Periksa koneksi dan sesi admin.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggle(int id, bool enabled) async {
    setState(() => _busy = true);
    try {
      await _api.put(
        '$_path/$id/enabled',
        queryParameters: {'enabled': enabled},
      );
      if (mounted) await _load();
    } on DioException {
      if (mounted) {
        setState(() {
          _error = 'Status promo gagal diubah.';
          _busy = false;
        });
      }
    }
  }

  Future<void> _create() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _Editor(path: _path, menu: _menu),
      ),
    );
    if (mounted && saved == true) await _load();
  }

  Widget _offer(Map<String, dynamic> row) {
    final now = DateTime.now();
    final start = DateTime.parse(row['startsAt']);
    final end = DateTime.parse(row['endsAt']);
    final enabled = row['enabled'] as bool;
    final remaining = (row['quota'] as int) - (row['used'] as int);
    final status = !end.isAfter(now)
        ? 'Berakhir'
        : !enabled
        ? 'Dijeda'
        : remaining == 0
        ? 'Kuota habis'
        : start.isAfter(now)
        ? 'Terjadwal'
        : 'Aktif';
    final ids = row['menuIds'] as List;
    String name(int id) =>
        _menu.where((m) => m.id == id).firstOrNull?.name ?? 'Menu #$id';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  row['name'],
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(width: 8),
              Text(status),
              Semantics(
                label: 'Aktifkan promo ${row['name']}',
                child: Switch(
                  value: enabled && end.isAfter(now),
                  onChanged: _busy || !end.isAfter(now)
                      ? null
                      : (v) => _toggle(row['id'], v),
                ),
              ),
            ],
          ),
          Text(
            'Diskon ${row['percentOff']}% hingga ${formatRupiah(row['discountCap'])}',
          ),
          Text(
            'Min. ${formatRupiah(row['minimum'])} • ${ids.isEmpty ? "Semua menu" : ids.map((id) => name(id)).join(", ")}',
          ),
          const SizedBox(height: 6),
          Text('${_date(start)} – ${_date(end)}'),
          Text(
            'Sisa $remaining dari ${row['quota']} pesanan',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Kelola Promo'),
      actions: [
        IconButton(
          tooltip: 'Muat ulang',
          onPressed: _busy ? null : _load,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 660),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'Outlet #${widget.outlet}',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            const Text(
              'Semua pelanggan mendapat satu potongan terbesar yang memenuhi syarat. Berlaku untuk makan di tempat dan bawa pulang.',
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _busy || _error != null ? null : _create,
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.darkCharcoal,
                minimumSize: const Size(0, 48),
              ),
              icon: const Icon(Icons.add),
              label: const Text('Buat Promo'),
            ),
            const SizedBox(height: 16),
            if (_busy) const LinearProgressIndicator(),
            if (_error != null)
              Text(_error!)
            else if (_offers.isEmpty && !_busy)
              const Text(
                'Belum ada promo. Buat promo pertama untuk outlet ini.',
              ),
            for (final row in _offers) ...[_offer(row), const Divider()],
            if (_hasMore)
              TextButton(
                onPressed: _busy ? null : () => _load(more: true),
                child: const Text('Muat promo lainnya'),
              ),
          ],
        ),
      ),
    ),
  );
}

class _Editor extends StatefulWidget {
  const _Editor({required this.path, required this.menu});
  final String path;
  final List<CustomerMenuItem> menu;
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  final _key = GlobalKey<FormState>();
  final _ids = <int>{};
  final _numbers = <String, int>{'minimum': 0};
  String _name = '';
  bool _all = true;
  bool _busy = false;
  DateTime _start = DateTime.now();
  DateTime _end = DateTime.now().add(const Duration(days: 7));
  String? _error;

  Future<void> _pick(bool start) async {
    final current = start ? _start : _end;
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 5, 12, 31),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
    );
    if (time == null || !mounted) return;
    final result = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    setState(() {
      if (start) {
        _start = result;
      } else {
        _end = result;
      }
    });
  }

  Future<void> _save() async {
    if (_busy || !_key.currentState!.validate()) return;
    if (!_all && _ids.isEmpty) {
      setState(() => _error = 'Pilih minimal satu menu untuk promo ini.');
      return;
    }
    if (!_end.isAfter(_start) || !_end.isAfter(DateTime.now())) {
      setState(
        () =>
            _error = 'Waktu selesai harus setelah waktu mulai dan belum lewat.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ApiClient().dio.post(
        widget.path,
        data: {
          'name': _name.trim(),
          ..._numbers,
          'startsAt': _start.toUtc().toIso8601String(),
          'endsAt': _end.toUtc().toIso8601String(),
          'menuIds': _all ? <int>[] : _ids.toList(),
        },
      );
      if (mounted) Navigator.of(context).pop(true);
    } on DioException catch (e) {
      final body = e.response?.data;
      if (mounted) {
        setState(() {
          _busy = false;
          _error = body is Map && body['detail'] is String
              ? body['detail']
              : 'Gagal menyimpan promo. Periksa koneksi.';
        });
      }
    }
  }

  Widget _number(
    String field,
    String label,
    int min,
    int max, {
    String? value,
  }) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: TextFormField(
      initialValue: value,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      validator: (v) {
        final n = int.tryParse(v ?? '');
        return n == null || n < min || n > max
            ? 'Masukkan angka $min sampai $max'
            : null;
      },
      onChanged: (s) => setState(() => _numbers[field] = int.tryParse(s) ?? 0),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final budget = (_numbers['discountCap'] ?? 0) * (_numbers['quota'] ?? 0);
    return Scaffold(
      appBar: AppBar(title: const Text('Buat Promo')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Form(
            key: _key,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    maxLength: 80,
                    decoration: const InputDecoration(
                      labelText: 'Nama promo',
                      hintText: 'Contoh: Hemat makan siang',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (v) => _name = v,
                    validator: (v) =>
                        (v ?? '').trim().isEmpty ? 'Isi nama promo' : null,
                  ),
                  _number('percentOff', 'Diskon (%)', 1, 99),
                  _number(
                    'minimum',
                    'Minimum belanja menu promo (Rp)',
                    0,
                    1000000000,
                    value: '0',
                  ),
                  _number(
                    'discountCap',
                    'Maksimum potongan per pesanan (Rp)',
                    1,
                    1000000000,
                  ),
                  _number('quota', 'Kuota pesanan', 1, 1000000),
                  const SizedBox(height: 12),
                  if (budget > 0)
                    Text(
                      'Maksimum biaya promo ${formatRupiah(budget)}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  const SizedBox(height: 20),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: true, label: Text('Semua menu')),
                      ButtonSegment(value: false, label: Text('Pilih menu')),
                    ],
                    selected: {_all},
                    onSelectionChanged: (s) => setState(() => _all = s.first),
                  ),
                  if (!_all) ...[
                    const SizedBox(height: 10),
                    const Text(
                      'Hanya menu terpilih yang dihitung untuk syarat minimum dan diskon.',
                    ),
                    if (widget.menu.isEmpty)
                      const Text('Belum ada menu tersedia.'),
                    for (final item in widget.menu)
                      CheckboxListTile(
                        value: _ids.contains(item.id),
                        title: Text(item.name),
                        contentPadding: EdgeInsets.zero,
                        onChanged: (v) => setState(() {
                          if (v == true) {
                            _ids.add(item.id);
                          } else {
                            _ids.remove(item.id);
                          }
                        }),
                      ),
                  ],
                  const SizedBox(height: 18),
                  const Text('Periode promo mengikuti waktu perangkat ini.'),
                  for (final start in [true, false])
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(start ? 'Mulai' : 'Selesai'),
                      subtitle: Text(_date(start ? _start : _end)),
                      trailing: const Icon(Icons.calendar_today_outlined),
                      onTap: () => _pick(start),
                    ),
                  const Text(
                    'Setelah disimpan, promo berlaku sesuai jadwal. Anda bisa menjedanya dari daftar promo.',
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        _error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _busy ? null : _save,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.darkCharcoal,
                      minimumSize: const Size(0, 48),
                    ),
                    child: Text(_busy ? 'Menyimpan…' : 'Simpan Promo'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
