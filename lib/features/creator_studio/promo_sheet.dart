import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/hue/hue_kit.dart';
import 'service_forms.dart';
import 'studio_api.dart';

/// Adds a promo item (affiliate link), or edits the name and category of [item].
Future<void> showPromoSheet(
  BuildContext context,
  WidgetRef ref, {
  Json? item,
}) => showHueSheet<void>(
  context,
  title: item == null ? 'Add a promo item' : 'Edit promo item',
  sub: item == null
      ? 'Paste your affiliate link from any shop'
      : item.s('partner'),
  builder: (_, _) => _PromoForm(item: item),
);

class _PromoForm extends ConsumerStatefulWidget {
  const _PromoForm({this.item});
  final Json? item;

  @override
  ConsumerState<_PromoForm> createState() => _PromoFormState();
}

class _PromoFormState extends ConsumerState<_PromoForm> {
  final _link = TextEditingController();
  late final _name = TextEditingController(text: widget.item?.s('title'));
  late String _category = widget.item?.s('category') ?? 'Gear';
  final _trips = <String>{};
  bool _busy = false;

  @override
  void dispose() {
    _link.dispose();
    _name.dispose();
    super.dispose();
  }

  /// Creators paste "amzn.to/xyz" as often as the full address.
  String get _url {
    final raw = _link.text.trim();
    if (raw.isEmpty || raw.contains(' ')) return '';
    final uri = Uri.tryParse(raw.contains('://') ? raw : 'https://$raw');
    return uri != null && uri.host.contains('.') ? uri.toString() : '';
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    final api = ref.read(studioApiProvider);
    final name = _name.text.trim();
    try {
      final item = widget.item;
      if (item == null) {
        await api.addProduct({
          'url': _url,
          if (name.isNotEmpty) 'title': name,
          'category': _category,
          'templateIds': _trips.toList(),
        });
      } else {
        await api.patchProduct(item.s('id'), {
          'title': name,
          'category': _category,
        });
      }
      ref.invalidate(studioProductsProvider);
      ref.invalidate(studioSetupProvider);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        hueToast(context, hueError(e));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final adding = widget.item == null;
    final trips =
        (ref.watch(studioTripsProvider).asData?.value ?? const <Json>[])
            .where((t) => t.s('status') != 'archived')
            .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (adding) ...[
          TextField(
            key: const ValueKey('promo-link'),
            controller: _link,
            keyboardType: TextInputType.url,
            autocorrect: false,
            onChanged: (_) => setState(() {}),
            style: Hue.body(14),
            decoration: hueInput('https://', label: 'Link'),
          ),
          const SizedBox(height: 10),
        ],
        TextField(
          controller: _name,
          maxLength: 120,
          onChanged: (_) => setState(() {}),
          textCapitalization: TextCapitalization.sentences,
          style: Hue.body(14),
          decoration: hueInput(
            adding ? 'We read it from the shop if you leave it empty' : 'Name',
            label: 'Name',
          ),
        ),
        const SizedBox(height: 14),
        Text('CATEGORY', style: Hue.label()),
        const SizedBox(height: 8),
        HueChipWrap(
          options: const [
            'Gear',
            'Toiletries',
            'Snacks',
            'SIM and data',
            'Clothing',
          ],
          isSelected: (v) => v == _category,
          onTap: (v) => setState(() => _category = v),
        ),
        if (adding && trips.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text('SHOW ON TRIPS', style: Hue.label()),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final t in trips)
                HueChip(
                  t.s('title'),
                  selected: _trips.contains(t.s('id')),
                  onTap: () => setState(
                    () => _trips.contains(t.s('id'))
                        ? _trips.remove(t.s('id'))
                        : _trips.add(t.s('id')),
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        HueButton(
          adding ? 'Add' : 'Save',
          busy: _busy,
          onPressed: (adding ? _url.isEmpty : _name.text.trim().isEmpty)
              ? null
              : _save,
        ),
      ],
    );
  }
}
