import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../data/mock/prototype_controller.dart';

/// Short-video grid. Sample titles only; playback stays on the existing Hues route.
class PrototypeHuesScreen extends ConsumerWidget {
  const PrototypeHuesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hues = ref.watch(prototypeCatalogProvider).hues();
    return Scaffold(
      appBar: AppBar(title: const Text('Hues')),
      body: GridView.builder(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 0.78,
        ),
        itemCount: hues.length,
        itemBuilder: (context, index) {
          final hue = hues[index];
          return Material(
            color: Color(hue.color),
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () {},
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text('0:${hue.seconds}', style: const TextStyle(color: ThColors.white, fontSize: 12)),
                    Text(hue.title, style: const TextStyle(color: ThColors.white, fontWeight: FontWeight.w700)),
                    Text(hue.handle, style: const TextStyle(color: ThColors.white, fontSize: 12)),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
