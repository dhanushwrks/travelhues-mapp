/// Money and duration formatting. Travelhues is an India-first product, so every
/// amount is shown in Indian rupees with lakh / crore digit grouping.
library;

/// `1234567` → `₹12,34,567`.
String formatInr(num amount) {
  final rounded = amount.round();
  final negative = rounded < 0;
  final digits = rounded.abs().toString();
  String grouped;
  if (digits.length <= 3) {
    grouped = digits;
  } else {
    final tail = digits.substring(digits.length - 3);
    var head = digits.substring(0, digits.length - 3);
    final parts = <String>[];
    while (head.length > 2) {
      parts.insert(0, head.substring(head.length - 2));
      head = head.substring(0, head.length - 2);
    }
    if (head.isNotEmpty) parts.insert(0, head);
    grouped = '${parts.join(',')},$tail';
  }
  return '${negative ? '-' : ''}₹$grouped';
}

/// Compact form for tight spaces: `₹1.2L`, `₹3.4Cr`, `₹8.5K`.
String formatInrCompact(num amount) {
  final value = amount.abs();
  String trim(double n) =>
      n.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');
  if (value >= 10000000) return '₹${trim(value / 10000000)}Cr';
  if (value >= 100000) return '₹${trim(value / 100000)}L';
  if (value >= 10000) return '₹${trim(value / 1000)}K';
  return formatInr(amount);
}

/// Cost label for a find. The API field is still named `avgCostThb` for
/// historical reasons, but the value is stored and shown in rupees.
String formatCost(int amount, {String type = 'activity'}) {
  if (amount <= 0) return 'Free';
  final priced = 'about ${formatInr(amount)}';
  if (type == 'stay') return '$priced a night';
  if (type == 'rental') return '$priced a day';
  return priced;
}

String formatDuration(int minutes, {String type = 'activity'}) {
  if (type == 'stay') return 'Overnight';
  if (type == 'rental') {
    return minutes > 0 ? '${(minutes / 60).round().clamp(1, 999)} day' : 'Per day';
  }
  if (minutes < 60) return '$minutes min';
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  return rest == 0 ? '$hours h' : '$hours h $rest min';
}

/// Like [formatInr] but keeps the paise when there are any: `₹1,250.50`.
/// Used for shared expenses, where rounding would hide real money.
String formatInrExact(num amount) {
  final paise = (amount * 100).round();
  final whole = formatInr((paise.abs() ~/ 100) * (paise < 0 ? -1 : 1));
  final cents = paise.abs() % 100;
  if (cents == 0) return whole;
  final fraction = cents.toString().padLeft(2, '0');
  // `-₹0` would drop the sign on amounts under one rupee.
  return paise < 0 && !whole.startsWith('-') ? '-$whole.$fraction' : '$whole.$fraction';
}
