import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../shared/hue/hue_kit.dart';
import '../creators/promo_shelf.dart' show promoGroups;
import 'promo_group_screen.dart' show PromoPhoto, promoLink;
import 'service_forms.dart' show hueInput;
import 'studio_api.dart';

/// What only a creator puts on a day. The server keeps both as notes; where
/// they came from says that one is a reel and the other a thing to buy.
Json reelItemBody(int day, String link) => {
  'day': day,
  'kind': 'Note',
  'title': link,
  'source': 'reel',
};

Json thingItemBody(int day, String name) => {
  'day': day,
  'kind': 'Note',
  'title': name,
  'source': 'partner',
};

class CreatorReelForm extends StatefulWidget {
  const CreatorReelForm({super.key, required this.onAdd});
  final ValueChanged<String> onAdd;

  @override
  State<CreatorReelForm> createState() => _CreatorReelFormState();
}

class _CreatorReelFormState extends State<CreatorReelForm> {
  final _link = TextEditingController();

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final link = promoLink(_link.text);
    // As long as a line on a day can be.
    final ok = link.isNotEmpty && link.length <= 160;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _link,
          autofocus: true,
          autocorrect: false,
          keyboardType: TextInputType.url,
          onChanged: (_) => setState(() {}),
          style: Hue.body(15),
          decoration: hueInput('https://', label: 'Link to your reel'),
        ),
        const SizedBox(height: 12),
        HueButton(
          'Add the reel',
          onPressed: ok ? () => widget.onAdd(link) : null,
        ),
      ],
    );
  }
}

/// Their own products, group by group.
class CreatorThings extends ConsumerWidget {
  const CreatorThings({super.key, required this.onAdd});
  final ValueChanged<String> onAdd;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(studioProductsProvider)
      .when(
        loading: () => const HueLoading(height: 140),
        error: (e, _) => HueError(
          error: e,
          onRetry: () => ref.invalidate(studioProductsProvider),
        ),
        data: (list) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (list.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  'Nothing here yet. Put the products you use in a group first.',
                  style: Hue.body(14, color: Hue.muted, height: 1.4),
                ),
              ),
            for (final (name, items) in promoGroups(list)) ...[
              if (name.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(name.toUpperCase(), style: Hue.label()),
              ],
              for (final p in items)
                InkWell(
                  onTap: () => onAdd(p.s('title')),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        PromoPhoto(
                          p.strs('photos').firstOrNull ?? '',
                          size: 44,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            p.s('title'),
                            style: Hue.body(14, weight: FontWeight.w600),
                          ),
                        ),
                        Icon(
                          Icons.add_circle_outline_rounded,
                          color: Hue.link,
                          semanticLabel: 'Add',
                        ),
                      ],
                    ),
                  ),
                ),
            ],
            const SizedBox(height: 8),
            HueButton(
              'New group of products',
              secondary: true,
              icon: Icons.add_rounded,
              onPressed: () => context.push('/creator/promo'),
            ),
          ],
        ),
      );
}
