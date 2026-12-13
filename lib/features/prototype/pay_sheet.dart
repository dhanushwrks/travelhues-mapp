import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme.dart';

/// Demo checkout. No card number is collected.
Future<void> showMockPaySheet(
  BuildContext context,
  WidgetRef ref, {
  required String title,
  required int amountInr,
  required VoidCallback onPaid,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => _PaySheet(title: title, amountInr: amountInr, onPaid: onPaid),
  );
}

class _PaySheet extends StatefulWidget {
  const _PaySheet({required this.title, required this.amountInr, required this.onPaid});

  final String title;
  final int amountInr;
  final VoidCallback onPaid;

  @override
  State<_PaySheet> createState() => _PaySheetState();
}

class _PaySheetState extends State<_PaySheet> {
  var _busy = false;
  var _done = false;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          const SizedBox(height: 8),
          Text('Total ${formatInr(widget.amountInr)}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          if (_done)
            const Text('Paid (demo). Nothing was charged.', style: TextStyle(color: ThColors.success, fontWeight: FontWeight.w700))
          else
            FilledButton(
              onPressed: _busy
                  ? null
                  : () async {
                      setState(() => _busy = true);
                      await Future<void>.delayed(const Duration(milliseconds: 400));
                      if (!mounted) return;
                      setState(() {
                        _busy = false;
                        _done = true;
                      });
                      widget.onPaid();
                      if (context.mounted) Navigator.pop(context);
                    },
              child: Text(_busy ? 'Processing…' : 'Pay ${formatInr(widget.amountInr)} (demo)'),
            ),
          const SizedBox(height: 8),
          const Text(
            'Mock payment. No card or bank details are collected.',
            textAlign: TextAlign.center,
            style: TextStyle(color: ThColors.muted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
