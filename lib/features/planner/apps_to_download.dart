import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../shared/hue/hue_kit.dart';
import 'attachments.dart' show openExternal;
import 'planner_models.dart';

String _store(LocalApp app) =>
    defaultTargetPlatform == TargetPlatform.iOS ? app.ios : app.android;

/// The apps of a line that are in this phone's store.
List<LocalApp> appsFor(PlanCheck check) => [
  for (final app in check.apps)
    if (_store(app).isNotEmpty) app,
];

/// The apps worth having in the country, each one tap from its store.
class AppList extends StatelessWidget {
  const AppList({super.key, required this.check});
  final PlanCheck check;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final (i, app) in appsFor(check).indexed) ...[
        if (i > 0) const Divider(height: 1, color: Hue.hair),
        InkWell(
          onTap: () => openExternal(context, _store(app)),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                ExcludeSemantics(
                  child: Container(
                    width: 42,
                    height: 42,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Hue.sand,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Text(
                      app.name.characters.first.toUpperCase(),
                      style: Hue.body(17, weight: FontWeight.w700),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        app.name,
                        style: Hue.body(15, weight: FontWeight.w700),
                      ),
                      Text(
                        app.why,
                        style: Hue.body(13, color: Hue.muted, height: 1.35),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  height: 34,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Hue.brandSoft,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    'Get',
                    style: Hue.body(
                      14,
                      weight: FontWeight.w700,
                      color: Hue.link,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ],
  );
}

/// The same as a part of the before-you-go page. Once they have them it folds
/// to one line.
class AppsToDownload extends StatelessWidget {
  const AppsToDownload({super.key, required this.check, this.onDone});
  final PlanCheck check;

  /// Null: only looking.
  final VoidCallback? onDone;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const HueSectionHeader('Apps to download'),
      const SizedBox(height: 2),
      Text(
        'Easier at home, while your Indian number still gets texts.',
        style: Hue.body(13, color: Hue.muted, height: 1.4),
      ),
      const SizedBox(height: 8),
      HueCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        child: Column(
          children: [
            AnimatedSize(
              duration: HueMotion.of(context, HueMotion.soft),
              curve: HueMotion.curve,
              alignment: Alignment.topCenter,
              child: check.done
                  ? const SizedBox(width: double.infinity)
                  : AppList(check: check),
            ),
            if (onDone != null) ...[
              if (!check.done) const Divider(height: 1, color: Hue.hair),
              Semantics(
                checked: check.done,
                child: InkWell(
                  onTap: onDone,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    child: Row(
                      children: [
                        HueTick(
                          done: check.done,
                          size: 26,
                          color: Hue.green,
                          offColor: Hue.faint,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            check.done
                                ? 'You have the apps: ${appsFor(check).map((a) => a.name).join(', ')}'
                                : 'I have these',
                            style: Hue.body(
                              14,
                              weight: FontWeight.w600,
                              color: check.done ? Hue.green : Hue.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    ],
  );
}
