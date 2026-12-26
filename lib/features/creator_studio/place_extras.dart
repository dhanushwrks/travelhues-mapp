import 'package:flutter/material.dart';

import '../../shared/hue/hue_kit.dart';
import '../planner/planner_models.dart' show PlanItem;
import 'photo_strip.dart';
import 'promo_group_screen.dart' show promoLink;
import 'service_forms.dart' show hueInput;

/// On a place or a stay of a trip a creator builds: their pictures of it and
/// their own link to book it.
class PlaceExtras extends StatefulWidget {
  const PlaceExtras({super.key, required this.item, required this.onSave});
  final PlanItem item;
  final Future<void> Function(Map<String, dynamic> body) onSave;

  @override
  State<PlaceExtras> createState() => _PlaceExtrasState();
}

class _PlaceExtrasState extends State<PlaceExtras> {
  late final _link = TextEditingController(text: widget.item.bookUrl);
  bool _busy = false;

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final typed = _link.text.trim();
    final url = promoLink(typed);
    if (typed.isNotEmpty && url.isEmpty) {
      return hueToast(context, 'That is not a link');
    }
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      await widget.onSave({'bookUrl': url});
      if (!mounted) return;
      _link.text = url;
      hueToast(context, url.isEmpty ? 'Link taken off' : 'Link saved');
    } catch (e) {
      if (mounted) hueToast(context, hueError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final changed = _link.text.trim() != widget.item.bookUrl;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('YOUR PHOTOS (OPTIONAL)', style: Hue.label()),
        const SizedBox(height: 8),
        PhotoStrip(
          photos: widget.item.photos,
          onChanged: (photos) => widget.onSave({'photos': photos}),
        ),
        const SizedBox(height: 18),
        Text('YOUR BOOKING LINK (OPTIONAL)', style: Hue.label()),
        const SizedBox(height: 8),
        TextField(
          key: const ValueKey('book-link'),
          controller: _link,
          keyboardType: TextInputType.url,
          autocorrect: false,
          onChanged: (_) => setState(() {}),
          style: Hue.body(14),
          decoration: hueInput(
            widget.item.kind == 'Stay'
                ? 'Your affiliate link to this stay'
                : 'Your affiliate link to book it',
            label: 'Affiliate link',
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Travellers see a Book button with your name when they plan with this trip.',
          style: Hue.body(12, color: Hue.muted, height: 1.4),
        ),
        if (changed || _busy) ...[
          const SizedBox(height: 10),
          HueButton('Save the link', busy: _busy, onPressed: _save),
        ],
        const SizedBox(height: 20),
      ],
    );
  }
}
