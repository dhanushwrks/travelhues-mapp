import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/env.dart';
import '../../shared/hue/hue_kit.dart';
import '../onboarding/onboarding_kit.dart' show openLegal;

/// Accounts people already have. Instagram has no sign-in of its own for
/// people any more: Meta asks them to use the Facebook account behind it.
enum SocialAccount { google, facebook }

/// The ones switched on for us in Supabase. Asked there, so turning Facebook
/// on needs no new app. Google when it does not answer.
final socialAccountsProvider = FutureProvider<Set<SocialAccount>>((ref) async {
  if (!AppEnv.supabaseReady) return const {};
  final dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 6), receiveTimeout: const Duration(seconds: 6)));
  ref.onDispose(dio.close);
  final response = await dio.get<Map<String, dynamic>>(
    '${AppEnv.supabaseUrl}/auth/v1/settings',
    options: Options(headers: {'apikey': AppEnv.supabasePublishableKey}),
  );
  final on = response.data?['external'];
  return {
    for (final account in SocialAccount.values)
      if (on is Map && on[account.name] == true) account,
  };
}, retry: (_, _) => null);

/// The quick ways in, above the email form.
class SocialButtons extends ConsumerWidget {
  const SocialButtons({super.key, required this.busy, required this.enabled, required this.onPick});

  /// The one being opened.
  final SocialAccount? busy;
  final bool enabled;
  final ValueChanged<SocialAccount> onPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(socialAccountsProvider);
    final on = accounts.hasError || accounts.isLoading ? const {SocialAccount.google} : accounts.requireValue;
    if (on.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (on.contains(SocialAccount.google))
          _SocialButton(
            label: 'Continue with Google',
            mark: const CustomPaint(size: Size.square(20), painter: _GoogleMark()),
            busy: busy == SocialAccount.google,
            onPressed: enabled ? () => onPick(SocialAccount.google) : null,
          ),
        if (on.contains(SocialAccount.facebook)) ...[
          if (on.contains(SocialAccount.google)) const SizedBox(height: 10),
          _SocialButton(
            label: 'Continue with Facebook',
            mark: const Icon(Icons.facebook_rounded, size: 24, color: Color(0xFF1877F2)),
            busy: busy == SocialAccount.facebook,
            onPressed: enabled ? () => onPick(SocialAccount.facebook) : null,
          ),
          const SizedBox(height: 8),
          Text(
            'On Instagram? Use the Facebook account linked to it.',
            textAlign: TextAlign.center,
            style: Hue.body(12.5, color: Hue.muted),
          ),
        ],
        const SizedBox(height: 18),
        Row(
          children: [
            const Expanded(child: Divider(color: Hue.line)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text('or with your email', style: Hue.body(13, color: Hue.muted)),
            ),
            const Expanded(child: Divider(color: Hue.line)),
          ],
        ),
        const SizedBox(height: 18),
      ],
    );
  }
}

class _SocialButton extends StatelessWidget {
  const _SocialButton({required this.label, required this.mark, required this.busy, required this.onPressed});
  final String label;
  final Widget mark;
  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => HuePress.around(
    enabled: onPressed != null && !busy,
    child: OutlinedButton(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(double.infinity, 52),
        backgroundColor: Hue.white,
        foregroundColor: Hue.ink,
        side: const BorderSide(color: Hue.line, width: 1.5),
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      ),
      onPressed: busy ? null : onPressed,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox.square(
            dimension: 24,
            child: Center(
              child: busy ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Hue.ink)) : mark,
            ),
          ),
          const SizedBox(width: 10),
          Flexible(child: Text(label, style: Hue.body(15, weight: FontWeight.w700))),
        ],
      ),
    ),
  );
}

/// Google's G in its own four colours, as their sign-in rules ask.
class _GoogleMark extends CustomPainter {
  const _GoogleMark();

  @override
  void paint(Canvas canvas, Size size) {
    final wide = size.width * 0.21;
    final ring = Rect.fromCircle(center: size.center(Offset.zero), radius: (size.width - wide) / 2);
    void arc(double from, double to, Color color) => canvas.drawArc(
      ring,
      from * math.pi / 180,
      (to - from) * math.pi / 180,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = wide,
    );
    arc(0, 46, const Color(0xFF4285F4));
    arc(45, 151, const Color(0xFF34A853));
    arc(150, 211, const Color(0xFFFBBC05));
    arc(210, 316, const Color(0xFFEA4335));
    canvas.drawRect(
      Rect.fromLTWH(size.width * 0.5, (size.height - wide) / 2, size.width * 0.5, wide),
      Paint()..color = const Color(0xFF4285F4),
    );
  }

  @override
  bool shouldRepaint(_GoogleMark old) => false;
}

/// One tap instead of hunting for the box: what they agree to, then on.
Future<bool> askConsent(BuildContext context) async =>
    await showHueSheet<bool>(
      context,
      title: 'Before you go on',
      builder: (context, _) => const _Consent(),
    ) ??
    false;

class _Consent extends StatefulWidget {
  const _Consent();

  @override
  State<_Consent> createState() => _ConsentState();
}

class _ConsentState extends State<_Consent> {
  late final _terms = TapGestureRecognizer()..onTap = () => openLegal('terms');
  late final _privacy = TapGestureRecognizer()..onTap = () => openLegal('privacy');

  @override
  void dispose() {
    _terms.dispose();
    _privacy.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final link = Hue.body(15, weight: FontWeight.w700, color: Hue.link);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text.rich(
          TextSpan(
            style: Hue.body(15, color: Hue.ink2, height: 1.5),
            children: [
              const TextSpan(text: 'Travelhues has '),
              TextSpan(text: 'Terms', style: link, recognizer: _terms),
              const TextSpan(text: ' and a '),
              TextSpan(text: 'Privacy Policy', style: link, recognizer: _privacy),
              const TextSpan(text: '. We take your name and email from the account you pick, and never post to it.'),
            ],
          ),
        ),
        const SizedBox(height: 18),
        HueButton('Agree and continue', onPressed: () => Navigator.of(context).pop(true)),
      ],
    );
  }
}
