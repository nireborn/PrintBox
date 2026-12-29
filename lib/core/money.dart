/// 金额以整数分、重量以整数毫克计算，避免实数误差。
int roundDiv(BigInt numerator, BigInt denominator) {
  if (denominator <= BigInt.zero) throw ArgumentError('denominator');
  final negative = numerator.isNegative;
  final a = numerator.abs();
  final q = a ~/ denominator;
  final r = a % denominator;
  final rounded = r * BigInt.two >= denominator ? q + BigInt.one : q;
  final out = negative ? -rounded : rounded;
  if (out > BigInt.from(9223372036854775807) ||
      out < BigInt.from(-9223372036854775807)) {
    throw RangeError('金额超出支持范围');
  }
  return out.toInt();
}

int partCost(int priceFen, int consumedMg, int initialMg) {
  if (priceFen < 0 || consumedMg < 0 || initialMg <= 0)
    throw ArgumentError('成本参数');
  return roundDiv(
    BigInt.from(priceFen) * BigInt.from(consumedMg),
    BigInt.from(initialMg),
  );
}

String formatMoney(int fen, {bool symbol = true}) {
  final negative = fen < 0;
  final n = fen.abs();
  final value = '${n ~/ 100}.${(n % 100).toString().padLeft(2, '0')}';
  final grouped = value.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return '${negative ? '-' : ''}${symbol ? '¥' : ''}$grouped';
}

String inputYuan(int fen) => fen == 0 ? '' : (fen / 100).toStringAsFixed(2);

int? parseYuan(String raw) {
  final s = raw.trim().replaceAll(',', '').replaceAll('¥', '');
  if (!RegExp(r'^\d{1,9}(\.\d{1,2})?$').hasMatch(s)) return null;
  final p = s.split('.');
  return int.parse(p[0]) * 100 +
      int.parse((p.length > 1 ? p[1] : '').padRight(2, '0'));
}

int gramsToMg(String raw) {
  final text = raw.trim().replaceAll(',', '');
  if (!RegExp(r'^\d{1,7}(\.\d{1,3})?$').hasMatch(text)) {
    throw const FormatException('请输入有效的正克数，最多保留三位小数');
  }
  final p = text.split('.');
  final mg =
      int.parse(p[0]) * 1000 +
      int.parse((p.length > 1 ? p[1] : '').padRight(3, '0'));
  if (mg <= 0 || mg > 1000000000) throw const FormatException('请输入有效的正克数');
  return mg;
}

String formatGrams(int mg, {bool unit = true}) {
  if (mg % 1000 == 0) return '${mg ~/ 1000}${unit ? ' g' : ''}';
  return '${(mg / 1000).toStringAsFixed(3).replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '')}${unit ? ' g' : ''}';
}

String formatPercent(int numerator, int denominator) => denominator <= 0
    ? '—'
    : '${(numerator * 100 / denominator).toStringAsFixed(1)}%';

String todayString() {
  final d = DateTime.now();
  return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

bool validDay(String value) {
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) return false;
  final p = value.split('-').map(int.parse).toList();
  final d = DateTime.utc(p[0], p[1], p[2]);
  return d.year == p[0] && d.month == p[1] && d.day == p[2];
}

int heldDays(String start, [String? end]) {
  final a = DateTime.parse('${start}T00:00:00Z');
  final b = DateTime.parse('${(end ?? todayString())}T00:00:00Z');
  final value = b.difference(a).inDays + 1;
  return value < 1 ? 1 : value;
}
