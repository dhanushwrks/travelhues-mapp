import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../shared/models/story.dart';
import '../../shared/widgets/motion.dart';
import '../onboarding/onboarding_kit.dart';
import 'studio_kit.dart';
import 'studio_providers.dart';
import 'studio_repository.dart';

/// Writes or edits a blog on a story.
class BlogFormScreen extends ConsumerStatefulWidget {
  const BlogFormScreen({super.key, required this.storySlug, this.blogSlug});

  final String storySlug;
  final String? blogSlug;

  @override
  ConsumerState<BlogFormScreen> createState() => _BlogFormScreenState();
}

class _BlogFormScreenState extends ConsumerState<BlogFormScreen> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  final _price = TextEditingController(text: '99');
  String _cover = '';
  var _purchaseOnly = false;
  var _filled = false;
  var _pending = false;
  var _error = '';

  bool get _editing => widget.blogSlug != null;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _price.dispose();
    super.dispose();
  }

  Future<void> _save(Story story) async {
    String? problem;
    if (_title.text.trim().isEmpty) {
      problem = 'Add a title';
    } else if (_body.text.trim().length < 20) {
      problem = 'Write a few sentences';
    }
    if (problem != null) {
      HapticFeedback.mediumImpact();
      setState(() => _error = problem!);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _pending = true;
      _error = '';
    });
    final repo = ref.read(studioRepositoryProvider);
    try {
      final cover = await repo.upload(_cover);
      final body = <String, dynamic>{
        'title': _title.text.trim(),
        'body': _body.text.trim(),
        'coverUrl': cover,
        'purchaseOnly': _purchaseOnly,
        'priceInr': _purchaseOnly ? (parsePositive(_price.text) ?? 99).clamp(1, 1000000) : 99,
      };
      if (_editing) {
        await repo.updateBlog(story.slug, widget.blogSlug!, body);
      } else {
        await repo.createBlog(story.slug, {'slug': StudioRepository.slugify(_title.text, 'blog'), ...body});
      }
      refreshStudio(ref);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      context.pop();
    } catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e, 'Could not save the blog'));
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(myStoryProvider(widget.storySlug));
    final title = _editing ? 'Edit blog' : 'New blog';
    final story = async.value;
    if (story == null) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: async.isLoading
            ? const ThLoading(rows: 3)
            : const ThEmptyState(
                icon: Icons.search_off_rounded,
                title: 'Story not found',
                message: 'That story is not on your desk.',
              ),
      );
    }
    if (_editing && !_filled) {
      final blog = story.blogs.where((b) => b.slug == widget.blogSlug).firstOrNull;
      if (blog == null) {
        return Scaffold(
          appBar: AppBar(title: Text(title)),
          body: const ThEmptyState(
            icon: Icons.search_off_rounded,
            title: 'Blog not found',
            message: 'That blog is not in this story.',
          ),
        );
      }
      _filled = true;
      _title.text = blog.title;
      _body.text = blog.body;
      _cover = blog.coverUrl;
      _purchaseOnly = blog.purchaseOnly;
      _price.text = '${blog.priceInr}';
    }

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              children: [
                FadeSlideIn(
                  child: PhotoPickerTile(
                    label: 'Cover picture (optional)',
                    dataUrl: _cover.startsWith('data:') ? _cover : '',
                    existingUrl: _cover.startsWith('data:') ? '' : mediaUrl(_cover),
                    height: 150,
                    onChanged: (v) => setState(() => _cover = v),
                  ),
                ),
                const SizedBox(height: 16),
                StepField(
                  controller: _title,
                  label: 'Title',
                  autofocus: false,
                  textCapitalization: TextCapitalization.sentences,
                ),
                const SizedBox(height: 12),
                StepField(
                  controller: _body,
                  label: 'Your note',
                  hint: 'What happened, what you would do again…',
                  autofocus: false,
                  maxLines: 18,
                  minLines: 8,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.newline,
                  textCapitalization: TextCapitalization.sentences,
                ),
                const FormSection('Access'),
                PurchaseAccessFields(
                  purchaseOnly: _purchaseOnly,
                  price: _price,
                  onPurchaseOnlyChanged: (v) => setState(() => _purchaseOnly = v),
                ),
              ],
            ),
          ),
          SaveBar(
            label: _editing ? 'Save blog' : 'Publish blog',
            pendingLabel: 'Saving',
            pending: _pending,
            onPressed: () => _save(story),
            error: _error,
          ),
        ],
      ),
    );
  }
}
