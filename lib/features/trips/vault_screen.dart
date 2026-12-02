import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../shared/widgets/motion.dart';
import '../studio/studio_kit.dart';
import 'attachment_picker.dart';
import 'trip_models.dart';
import 'trip_repository.dart';
import 'trip_widgets.dart';

final documentsProvider = FutureProvider.autoDispose.family<List<TripAttachment>, String>((ref, slug) {
  return ref.watch(tripRepositoryProvider).documents(slug);
});

/// IDs, vouchers and tickets that are not tied to one reservation.
class VaultScreen extends ConsumerWidget {
  const VaultScreen({super.key, required this.slug});

  final String slug;

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    try {
      final picked = await pickAttachments();
      for (final file in picked.files) {
        await ref.read(tripRepositoryProvider).addDocument(slug, fileName: file.fileName, dataUrl: file.dataUrl);
      }
      ref.invalidate(documentsProvider(slug));
      if (picked.skipped > 0 && context.mounted) {
        showNote(context, '${picked.skipped} skipped. Use a PDF or picture under 8 MB.');
      }
    } catch (e) {
      if (context.mounted) showNote(context, apiErrorMessage(e, 'Could not add that file'));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(documentsProvider(slug));
    final canEdit = ref.watch(tripInfoProvider(slug)).value?.canEdit ?? true;
    return Scaffold(
      appBar: AppBar(title: const Text('Documents')),
      floatingActionButton: canEdit
          ? FloatingActionButton.extended(
              onPressed: () => _add(context, ref),
              icon: const Icon(Icons.upload_file_rounded),
              label: const Text('Add'),
            )
          : null,
      body: async.when(
        loading: () => const ThLoading(rows: 3),
        error: (e, _) => ThEmptyState(icon: Icons.cloud_off_rounded, title: 'Could not load documents', message: apiErrorMessage(e)),
        data: (files) {
          if (files.isEmpty) {
            return const ThEmptyState(
              icon: Icons.folder_open_rounded,
              title: 'No documents yet',
              message: 'Keep IDs, visas and vouchers here so everyone on the trip can open them.',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
            itemCount: files.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final file = files[index];
              return TripCard(
                child: Row(
                  children: [
                    Icon(file.isPdf ? Icons.picture_as_pdf_outlined : Icons.image_outlined, color: ThColors.primary),
                    const SizedBox(width: 12),
                    Expanded(child: Text(file.fileName, style: const TextStyle(fontWeight: FontWeight.w600))),
                    IconButton(
                      tooltip: 'Open',
                      onPressed: () async {
                        final url = await ref.read(tripRepositoryProvider).attachmentUrl(slug, file.id);
                        if (!context.mounted) return;
                        await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
                      },
                      icon: const Icon(Icons.open_in_new_rounded),
                    ),
                    if (canEdit)
                      IconButton(
                        tooltip: 'Remove',
                        onPressed: () async {
                          await ref.read(tripRepositoryProvider).deleteDocument(slug, file.id);
                          ref.invalidate(documentsProvider(slug));
                        },
                        icon: const Icon(Icons.delete_outline_rounded),
                      ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
