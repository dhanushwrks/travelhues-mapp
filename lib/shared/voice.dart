import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'hue/hue_kit.dart';

/// Speech to text by the phone itself, in the phone's language. We never get
/// the sound, only the words.
class Ear {
  final _speech = SpeechToText();
  void Function(String problem)? _over;

  /// Ends whoever was listening before. [onText] gets everything heard so far,
  /// [onOver] comes once, with '' or what went wrong in words.
  Future<void> listen({
    required ValueChanged<String> onText,
    required ValueChanged<String> onOver,
    ValueChanged<double>? onLevel,
  }) async {
    _finish('');
    _over = onOver;
    var heard = false;
    try {
      if (_speech.isListening) {
        // Its last words are not for the next box.
        _speech
          ..errorListener = null
          ..statusListener = null;
        await _speech.cancel();
      }
      final ready = await _speech.initialize(
        options: [SpeechToText.androidNoBluetooth],
      );
      if (_over != onOver) return;
      if (!ready) {
        return _finish(
          await _speech.hasPermission
              ? 'This phone cannot turn speech into text.'
              : 'Allow the microphone for Travelhues in your phone settings, then try again.',
        );
      }
      _speech
        ..errorListener = ((e) => _finish(heard ? '' : problemIn(e.errorMsg)))
        ..statusListener = (status) {
          if (status == SpeechToText.doneStatus) {
            _finish(heard ? '' : problemIn('error_no_match'));
          }
        };
      await _speech.listen(
        onResult: (r) {
          heard = heard || r.recognizedWords.isNotEmpty;
          onText(r.recognizedWords);
        },
        onSoundLevelChange: onLevel,
        listenOptions: SpeechListenOptions(
          listenMode: ListenMode.dictation,
          cancelOnError: true,
          listenFor: const Duration(minutes: 1),
          pauseFor: const Duration(seconds: 4),
          autoPunctuation: true,
        ),
      );
    } catch (_) {
      if (_over == onOver) _finish('This phone cannot turn speech into text.');
    }
  }

  /// Keeps what was heard.
  Future<void> stop() async {
    // First, or it would say that nothing was heard.
    _finish('');
    await _speech.stop();
  }

  void _finish(String problem) {
    final over = _over;
    _over = null;
    over?.call(problem);
  }

  static String problemIn(String code) => switch (code) {
    'error_no_match' || 'error_speech_timeout' =>
      'We did not hear anything. Tap the microphone and try again.',
    'error_network' || 'error_network_timeout' || 'error_server' =>
      'Speech needs the internet. Check your connection, or type it.',
    'error_permission' => 'Allow the microphone for Travelhues in your phone settings, then try again.',
    'error_language_not_supported' || 'error_language_unavailable' =>
      'Your phone cannot write down its language yet. Type it instead.',
    _ => 'That did not work. Try again, or type it.',
  };
}

final earProvider = Provider<Ear>((ref) => Ear());

/// The microphone in a text box: what is said is written after what is there
/// already. Nothing is sent: people read it first.
class VoiceButton extends ConsumerStatefulWidget {
  const VoiceButton({
    super.key,
    required this.controller,
    this.onChanged,
    this.onListening,
    this.maxLength = 300,
    this.auto = false,
  });
  final TextEditingController controller;
  final VoidCallback? onChanged;
  final ValueChanged<bool>? onListening;
  final int maxLength;

  /// Starts listening as soon as it is on screen.
  final bool auto;

  @override
  ConsumerState<VoiceButton> createState() => _VoiceButtonState();
}

class _VoiceButtonState extends ConsumerState<VoiceButton> {
  late final Ear _ear = ref.read(earProvider);
  bool _on = false;
  double _level = 0;
  OverlayEntry? _note;
  Timer? _noteTimer;

  @override
  void initState() {
    super.initState();
    if (widget.auto) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _start();
      });
    }
  }

  @override
  void dispose() {
    if (_on) unawaited(_ear.stop());
    _hideNote();
    super.dispose();
  }

  void _hideNote() {
    _noteTimer?.cancel();
    _note?.remove();
    _note?.dispose();
    _note = null;
  }

  /// Next to the microphone and above everything: a message at the bottom of
  /// the page would be behind the sheet the box is in.
  void _say(String problem) {
    _hideNote();
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.attached) return;
    final top = box.localToGlobal(Offset.zero).dy;
    final height = MediaQuery.sizeOf(context).height;
    final above = top > height / 3;
    _note = OverlayEntry(
      builder: (_) => Positioned(
        left: 16,
        right: 16,
        bottom: above ? height - top + 12 : null,
        top: above ? null : top + box.size.height + 12,
        child: IgnorePointer(
          child: Semantics(
            liveRegion: true,
            child: Material(
              color: Hue.panel,
              borderRadius: BorderRadius.circular(18),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Text(
                  problem,
                  style: Hue.body(
                    14,
                    weight: FontWeight.w600,
                    color: Colors.white,
                    height: 1.4,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    Overlay.of(context, rootOverlay: true).insert(_note!);
    _noteTimer = Timer(const Duration(seconds: 5), _hideNote);
  }

  void _set(bool on) {
    if (!mounted || _on == on) return;
    setState(() {
      _on = on;
      _level = 0;
    });
    widget.onListening?.call(on);
  }

  Future<void> _start() async {
    HapticFeedback.mediumImpact();
    _hideNote();
    FocusScope.of(context).unfocus();
    final before = widget.controller.text.trim();
    _set(true);
    await _ear.listen(
      onText: (words) {
        // The last words can come just after it stopped.
        if (!mounted || words.isEmpty) return;
        var text = before.isEmpty ? words : '$before $words';
        if (text.length > widget.maxLength) {
          text = text.substring(0, widget.maxLength);
        }
        widget.controller.value = TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        );
        widget.onChanged?.call();
      },
      onLevel: (v) {
        if (mounted && _on) setState(() => _level = v);
      },
      onOver: (problem) {
        _set(false);
        if (mounted && problem.isNotEmpty) _say(problem);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    // Phones report anything from -2 to 10.
    final loud = ((_level + 2) / 12).clamp(0.0, 1.0);
    return IconButton(
      tooltip: _on ? 'Stop listening' : 'Speak',
      onPressed: _on ? () => unawaited(_ear.stop()) : _start,
      icon: AnimatedContainer(
        duration: HueMotion.of(context),
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: _on ? Hue.brand : Colors.transparent,
          boxShadow: [
            if (_on)
              BoxShadow(
                color: Hue.brand.withValues(alpha: 0.28),
                spreadRadius: 2 + loud * 7,
              ),
          ],
        ),
        child: Icon(
          _on ? Icons.stop_rounded : Icons.mic_none_rounded,
          size: _on ? 20 : 24,
          color: _on ? Colors.white : Hue.ink2,
        ),
      ),
    );
  }
}
