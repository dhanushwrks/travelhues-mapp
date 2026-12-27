import '../creator_studio/studio_api.dart';

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];
const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String dayLabel(DateTime d) =>
    '${_weekdays[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}';

String timeLabel(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h:${'${d.minute}'.padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
}

/// An API timestamp in the phone's time zone: "Wed 24 Dec, 6:30 PM".
String momentLabel(String iso) {
  final d = DateTime.tryParse(iso)?.toLocal();
  return d == null ? '' : '${dayLabel(d)}, ${timeLabel(d)}';
}

bool isOpenOrder(Json o) =>
    const {'paid', 'in_progress'}.contains(o.s('status'));

/// Paid for, and the creator has not said yes. A Priority DM needs no yes.
bool isWaitingOrder(Json o) =>
    o.s('status') == 'paid' && !const {'dm', 'content'}.contains(o.s('kind'));

/// What the order is waiting for, in the words of the person looking at it.
String statusLabel(Json o) {
  final creator = o.s('role') == 'creator';
  final call = o.s('kind') == 'call';
  return switch (o.s('status')) {
    'pending_payment' => 'Not paid',
    'paid' when isWaitingOrder(o) => creator ? 'To accept' : 'Waiting',
    'in_progress' when o.m('fileAsk')['open'] == true =>
      o.m('fileAsk').i('sent') > 0
          ? 'Files sent'
          : creator
          ? 'Waiting for files'
          : 'Files needed',
    'paid' ||
    'in_progress' when o.s('kind') == 'dm' => creator ? 'New' : 'Sent',
    'in_progress' when call => 'Booked',
    'in_progress' => creator ? 'In progress' : 'Accepted',
    'delivered' => call ? 'Done' : 'Answered',
    'completed' => 'Done',
    'refunded' => 'Refunded',
    'cancelled' => 'Cancelled',
    'expired' => 'Expired',
    final other => other.replaceAll('_', ' '),
  };
}

/// The line under a name in a list of orders.
String orderPreview(Json o) {
  if (o.s('kind') == 'call') return momentLabel(o.m('call').s('startsAt'));
  final d = o.m('details');
  final brief = d.m('brief');
  final trip = [
    brief.s('destination'),
    if (brief.i('days') > 0) '${brief.i('days')} days',
  ].where((v) => v.isNotEmpty).join(', ');
  return [
    d.s('question'),
    trip,
    d.s('note'),
  ].firstWhere((v) => v.isNotEmpty, orElse: () => '');
}
