import 'package:intl/intl.dart';

final NumberFormat _idrFormatter = NumberFormat.currency(
  locale: 'id_ID',
  symbol: 'Rp ',
  decimalDigits: 0,
);

String formatRupiah(num amount) {
  return _idrFormatter.format(amount);
}
