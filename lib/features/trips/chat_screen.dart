import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api_client.dart';
import '../../core/env.dart';
import '../../core/session_controller.dart';
import '../../core/theme.dart';
import '../../shared/widgets/motion.dart';
import '../onboarding/onboarding_kit.dart';
import '../studio/studio_kit.dart';
import 'attachment_picker.dart';
import 'trip_repository.dart';

/// One room per trip. Polls, and listens on Supabase Realtime when that session exists.
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.slug});

  final String slug;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _text = TextEditingController();
  final _items = <TripMessage>[];
  var _loading = true;
  var _error = '';
  var _sending = false;
  Timer? _poll;
  RealtimeChannel? _channel;

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 4), (_) => _load(silent: true));
    _listen();
  }

  @override
  void dispose() {
    _poll?.cancel();
    final channel = _channel;
    if (channel != null && AppEnv.supabaseReady) {
      Supabase.instance.client.removeChannel(channel);
    }
    _text.dispose();
    super.dispose();
  }

  void _listen() {
    if (!AppEnv.supabaseReady) return;
    try {
      if (Supabase.instance.client.auth.currentSession == null) return;
      _channel = Supabase.instance.client
          .channel('trip-${widget.slug}')
          .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'trip_messages',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'story_slug',
              value: widget.slug,
            ),
            callback: (_) => _load(silent: true),
          )
          .subscribe();
    } catch (_) {
      // Polling still delivers messages.
    }
  }

  Future<void> _load({bool silent = false}) async {
    try {
      final after = _items.isEmpty ? '' : _items.last.createdAt;
      final next = await ref.read(tripRepositoryProvider).messages(widget.slug, after: silent ? after : '');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '';
        if (!silent || _items.isEmpty) {
          _items
            ..clear()
            ..addAll(next);
        } else {
          final known = _items.map((item) => item.id).toSet();
          _items.addAll(next.where((item) => !known.contains(item.id)));
        }
      });
    } catch (e) {
      if (mounted && !silent) {
        setState(() {
          _loading = false;
          _error = apiErrorMessage(e, 'Could not load the chat');
        });
      }
    }
  }

  Future<void> _send() async {
    final body = _text.text.trim();
    if (body.isEmpty) return;
    setState(() => _sending = true);
    try {
      final link = RegExp(r'^https?://\S+$').hasMatch(body);
      final message = await ref.read(tripRepositoryProvider).postMessage(
            widget.slug,
            body,
            kind: link ? 'link' : 'text',
          );
      _text.clear();
      if (!mounted) return;
      setState(() => _items.add(message));
    } catch (e) {
      if (mounted) showNote(context, apiErrorMessage(e, 'Could not send that'));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _attach() async {
    setState(() => _sending = true);
    try {
      final picked = await pickAttachments();
      final repo = ref.read(tripRepositoryProvider);
      for (final file in picked.files) {
        final saved = await repo.addDocument(widget.slug, fileName: file.fileName, dataUrl: file.dataUrl);
        final message = await repo.postMessage(
          widget.slug,
          file.fileName,
          kind: file.isPdf ? 'file' : 'image',
          attachmentId: saved.id,
        );
        if (!mounted) return;
        setState(() => _items.add(message));
      }
      if (picked.skipped > 0 && mounted) {
        showNote(context, '${picked.skipped} skipped. Use a PDF or picture under 8 MB.');
      }
    } catch (e) {
      if (mounted) showNote(context, apiErrorMessage(e, 'Could not send that file'));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _openAttachment(String id) async {
    final url = await ref.read(tripRepositoryProvider).attachmentUrl(widget.slug, id);
    if (!mounted) return;
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final username = ref.watch(sessionProvider).value?.username ?? '';
    final members = ref.watch(tripInfoProvider(widget.slug)).value?.members ?? const [];
    final mineId = members.where((member) => member.username.toLowerCase() == username.toLowerCase()).map((member) => member.userId).firstOrNull ?? '';
    return Scaffold(
      appBar: AppBar(title: const Text('Trip chat')),
      body: Column(
        children: [
          Expanded(
            child: _loading
                ? const ThLoading(rows: 3)
                : _error.isNotEmpty
                    ? ThEmptyState(icon: Icons.cloud_off_rounded, title: 'Chat unavailable', message: _error)
                    : _items.isEmpty
                        ? const ThEmptyState(
                            icon: Icons.forum_outlined,
                            title: 'Say hello',
                            message: 'Everyone on the trip can read this room.',
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                            itemCount: _items.length,
                            itemBuilder: (context, index) {
                              final item = _items[index];
                              if (item.kind == 'system') {
                                return Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 8),
                                  child: Text(item.body, textAlign: TextAlign.center, style: const TextStyle(color: ThColors.muted, fontSize: 12.5)),
                                );
                              }
                              final mine = mineId.isNotEmpty && item.senderId == mineId;
                              return Align(
                                alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                                child: Container(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
                                  decoration: BoxDecoration(
                                    color: mine ? ThColors.primary : ThColors.card,
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      if (!mine && item.displayName.isNotEmpty)
                                        Text(item.displayName, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: ThColors.muted)),
                                      if (item.kind == 'link')
                                        GestureDetector(
                                          onTap: () => launchUrl(Uri.parse(item.body), mode: LaunchMode.externalApplication),
                                          child: Text(
                                            item.body,
                                            style: TextStyle(
                                              color: mine ? Colors.white : ThColors.primary,
                                              decoration: TextDecoration.underline,
                                              height: 1.35,
                                            ),
                                          ),
                                        )
                                      else if (item.attachmentId.isNotEmpty)
                                        GestureDetector(
                                          onTap: () => _openAttachment(item.attachmentId),
                                          child: Text(
                                            item.body,
                                            style: TextStyle(color: mine ? Colors.white : ThColors.foreground, height: 1.35, fontWeight: FontWeight.w700),
                                          ),
                                        )
                                      else
                                        Text(item.body, style: TextStyle(color: mine ? Colors.white : ThColors.foreground, height: 1.35)),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Row(
                children: [
                  IconButton(
                    onPressed: _sending ? null : _attach,
                    icon: const Icon(Icons.attach_file_rounded),
                  ),
                  Expanded(child: StepField(controller: _text, label: 'Message', autofocus: false)),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _sending ? null : _send,
                    icon: const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
