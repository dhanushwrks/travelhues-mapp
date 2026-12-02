import 'trip_models.dart';

/// What each person would owe, in paise, as the form is filled in.
///
/// Mirrors the API (`expense-split.ts`): pieces round down, then the leftover
/// paise go to the biggest remainders, so the parts always add up to the total.
/// The API stays the source of truth and re-checks on save.
Map<String, int> previewSplit({
  required int totalPaise,
  required SplitMode mode,
  required Map<String, double> weights,
}) {
  if (totalPaise <= 0 || weights.isEmpty) return {for (final id in weights.keys) id: 0};

  if (mode == SplitMode.amount) {
    return {for (final e in weights.entries) e.key: (e.value * 100).round()};
  }

  final ids = weights.keys.toList();
  final scaled = [
    for (final id in ids) mode == SplitMode.equal ? 10000 : ((weights[id] ?? 0) * 10000).round(),
  ];
  final scaledTotal = scaled.fold<int>(0, (a, b) => a + b);
  if (scaledTotal <= 0) return {for (final id in ids) id: 0};

  final exact = [for (final w in scaled) totalPaise * w / scaledTotal];
  final floors = [for (final piece in exact) piece.floor()];
  var leftover = totalPaise - floors.fold<int>(0, (a, b) => a + b);
  final order = List.generate(ids.length, (i) => i)
    ..sort((a, b) {
      final byRemainder = (exact[b] - exact[b].floor()).compareTo(exact[a] - exact[a].floor());
      return byRemainder != 0 ? byRemainder : a.compareTo(b);
    });
  for (final i in order) {
    if (leftover <= 0) break;
    if (scaled[i] <= 0) continue;
    floors[i] += 1;
    leftover -= 1;
  }
  return {for (var i = 0; i < ids.length; i++) ids[i]: floors[i]};
}

/// Splits [total] into [count] parts that add up exactly, for pre-filling
/// percent (100) and amount (rupees) fields. The first parts take the extra.
List<double> evenParts(double total, int count, {required int decimals}) {
  if (count <= 0) return const [];
  final unit = decimals == 0 ? 1 : (decimals == 1 ? 10 : 100);
  final totalUnits = (total * unit).round();
  final base = totalUnits ~/ count;
  final extra = totalUnits % count;
  return [for (var i = 0; i < count; i++) (base + (i < extra ? 1 : 0)) / unit];
}
