import '../../../core/format.dart';

/// Placeholder per-person-per-day rates, in rupees.
///
/// One total for the whole trip and the whole group, including flights and
/// travel, is `rate × days × party`. These rates are stand-ins for design and
/// tests, not figures from a survey. Replace them here when real rates land.
class BudgetRates {
  static const budgetMaxPpDay = 1250;
  static const comfortMaxPpDay = 2500;
  static const premiumMaxPpDay = 5000;
  static const luxuryMinPpDay = 5000;

  /// Used when When was skipped or only a month was chosen.
  static const defaultDays = 4;
}

enum BudgetBand { budget, comfort, premium, luxury }

enum BudgetSource { preset, custom, notSure }

/// One chip on the budget step.
class BudgetPresetOption {
  const BudgetPresetOption({
    required this.band,
    required this.label,
    required this.hint,
    required this.minTotalInr,
    required this.maxTotalInr,
  });

  final BudgetBand band;
  final String label;
  final String hint;

  /// Lower bound of the chip. Null for the open "under" band.
  final int? minTotalInr;

  /// Upper bound of the chip. Null for the open "plus" band.
  final int? maxTotalInr;

  /// Figure stored as the trip total when this preset is picked.
  /// Closed bands store the top of the range; luxury stores its floor.
  int? get storedTotalInr => maxTotalInr ?? minTotalInr;
}

/// Friendly rupee steps: ₹5,000 under ₹50,000, ₹10,000 from there up.
int friendlyRupee(num raw) {
  if (raw <= 0) return 0;
  final step = raw < 50000 ? 5000 : 10000;
  final rounded = (raw / step).round() * step;
  return rounded <= 0 ? step : rounded;
}

/// `₹10,000–20,000` — the rupee sign is not repeated on the high end.
String inrRange(int min, int max) {
  final high = formatInr(max).replaceFirst('₹', '');
  return '${formatInr(min)}–$high';
}

/// How many travellers the budget chips should scale with.
///
/// Solo is 1 and Partner is 2. Friends and family use [partySize] when it was
/// set, otherwise 4. Skipping the question assumes one traveller.
int resolvedPartySize({String? companions, int? partySize}) {
  if (partySize != null) return partySize.clamp(1, 30);
  return switch (companions) {
    'partner' => 2,
    'friends' || 'family' || 'family_kids' => 4,
    _ => 1,
  };
}

/// Inclusive day count. Exact dates use the range; anything else is 4 days.
int resolvedTripDays({
  required String datePrecision,
  DateTime? start,
  DateTime? end,
}) {
  if (datePrecision == 'exact' && start != null && end != null) {
    final span = end.difference(start).inDays + 1;
    return span.clamp(1, 60);
  }
  return BudgetRates.defaultDays;
}

/// True when the chip totals used the 4-day stand-in.
bool tripDaysAssumed({
  required String datePrecision,
  DateTime? start,
  DateTime? end,
}) {
  return !(datePrecision == 'exact' && start != null && end != null);
}

/// Preset chips for a trip of [days] and [party] travellers.
List<BudgetPresetOption> budgetPresets({
  required int days,
  required int party,
  bool daysAssumed = false,
}) {
  final safeDays = days.clamp(1, 60);
  final safeParty = party.clamp(1, 30);
  return [
    _option(
      band: BudgetBand.budget,
      days: safeDays,
      party: safeParty,
      maxPpDay: BudgetRates.budgetMaxPpDay,
      daysAssumed: daysAssumed,
    ),
    _option(
      band: BudgetBand.comfort,
      days: safeDays,
      party: safeParty,
      minPpDay: BudgetRates.budgetMaxPpDay,
      maxPpDay: BudgetRates.comfortMaxPpDay,
      daysAssumed: daysAssumed,
    ),
    _option(
      band: BudgetBand.premium,
      days: safeDays,
      party: safeParty,
      minPpDay: BudgetRates.comfortMaxPpDay,
      maxPpDay: BudgetRates.premiumMaxPpDay,
      daysAssumed: daysAssumed,
    ),
    _option(
      band: BudgetBand.luxury,
      days: safeDays,
      party: safeParty,
      minPpDay: BudgetRates.luxuryMinPpDay,
      daysAssumed: daysAssumed,
    ),
  ];
}

/// Hint under a typed total, e.g. `₹7,500 per person · ₹1,875 per person per day`.
String budgetHintForCustom({
  required int totalInr,
  required int days,
  required int party,
  bool daysAssumed = false,
}) {
  final safeDays = days.clamp(1, 60);
  final safeParty = party.clamp(1, 30);
  final perPerson = totalInr / safeParty;
  final perDay = perPerson / safeDays;
  final body =
      '${formatInr(perPerson)} per person · ${formatInr(perDay)} per person per day';
  return _withAssumedDays(body, daysAssumed);
}

BudgetPresetOption _option({
  required BudgetBand band,
  required int days,
  required int party,
  int? minPpDay,
  int? maxPpDay,
  required bool daysAssumed,
}) {
  int? minTotal = minPpDay == null ? null : friendlyRupee(minPpDay * days * party);
  int? maxTotal = maxPpDay == null ? null : friendlyRupee(maxPpDay * days * party);
  if (minTotal != null && maxTotal != null && maxTotal <= minTotal) {
    final step = minTotal < 50000 ? 5000 : 10000;
    maxTotal = minTotal + step;
  }

  final String label;
  if (minTotal == null && maxTotal != null) {
    label = 'Under ${formatInr(maxTotal)}';
  } else if (minTotal != null && maxTotal == null) {
    label = '${formatInr(minTotal)}+';
  } else {
    label = inrRange(minTotal!, maxTotal!);
  }

  return BudgetPresetOption(
    band: band,
    label: label,
    hint: _rateHint(
      minPpDay: minPpDay,
      maxPpDay: maxPpDay,
      days: days,
      daysAssumed: daysAssumed,
    ),
    minTotalInr: minTotal,
    maxTotalInr: maxTotal,
  );
}

String _rateHint({
  required int? minPpDay,
  required int? maxPpDay,
  required int days,
  required bool daysAssumed,
}) {
  final String body;
  if (minPpDay == null && maxPpDay != null) {
    body =
        'Up to ${formatInr(maxPpDay * days)} per person · up to ${formatInr(maxPpDay)} per person per day';
  } else if (minPpDay != null && maxPpDay == null) {
    body =
        '${formatInr(minPpDay * days)}+ per person · ${formatInr(minPpDay)}+ per person per day';
  } else {
    final low = minPpDay!;
    final high = maxPpDay!;
    body =
        '${inrRange(low * days, high * days)} per person · ${inrRange(low, high)} per person per day';
  }
  return _withAssumedDays(body, daysAssumed);
}

String _withAssumedDays(String body, bool daysAssumed) {
  if (!daysAssumed) return body;
  return '$body · assuming ${BudgetRates.defaultDays} days';
}
