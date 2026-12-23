import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../shared/hue/hue_kit.dart';

/// How Travelhues works (`/how`), from Me and Settings.
class HowItWorksScreen extends StatelessWidget {
  const HowItWorksScreen({super.key});

  static const _steps = [
    (
      icon: Icons.route_rounded,
      title: 'Plan in a few questions',
      body: 'Say where and when. You get a day by day plan you can change, or start from a trip a creator made.',
    ),
    (
      icon: Icons.confirmation_number_outlined,
      title: 'Keep every booking together',
      body: 'Flights, stays, activities and tickets sit on the day they belong to.',
    ),
    (
      icon: Icons.fact_check_outlined,
      title: 'Know what to sort before you go',
      body: 'Visa, arrival forms, passport dates and packing, ticked off as you do them.',
    ),
    (
      icon: Icons.group_outlined,
      title: 'Plan it with your people',
      body: 'Invite them to the trip, so everyone sees the same plan.',
    ),
    (
      icon: Icons.auto_awesome_outlined,
      title: 'Ask when you are stuck',
      body: 'Ask Niya, our AI assistant, to change the plan, or message a creator who has been there.',
    ),
  ];

  @override
  Widget build(BuildContext context) => HuePage(
    back: true,
    onBack: () => context.canPop() ? context.pop() : context.go('/me'),
    title: 'How Travelhues works',
    footer: HueButton(
      'Plan a trip',
      onPressed: () => context.push('/trips/new'),
    ),
    children: [
      HueCard(
        child: Column(
          children: [
            for (final (i, s) in _steps.indexed) ...[
              if (i > 0) const SizedBox(height: 20),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: Hue.mint,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(s.icon, color: Hue.green, size: 22),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.title,
                          style: Hue.body(15, weight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          s.body,
                          style: Hue.body(14, color: Hue.muted, height: 1.45),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    ],
  );
}
