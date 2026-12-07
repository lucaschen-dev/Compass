import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import 'app_ui.dart';
import 'campus_photo_media.dart';
import 'community_models.dart';
import 'data/school_post_review.dart';

enum _ReviewSection { posts, photos, published }

enum _ReviewAction { approve, reject, delete }

class SchoolPostReviewPage extends StatefulWidget {
  const SchoolPostReviewPage({super.key, required this.repository});

  final SchoolPostReview repository;

  @override
  State<SchoolPostReviewPage> createState() => _SchoolPostReviewPageState();
}

class _SchoolPostReviewPageState extends State<SchoolPostReviewPage> {
  late final _policy = widget.repository.watchRequired();
  late var _pending = widget.repository.watchPending();
  _ReviewSection _section = _ReviewSection.posts;
  bool _saving = false;

  Future<void> _setRequired(bool required) async {
    setState(() => _saving = true);
    await appSave(context, () => widget.repository.setRequired(required));
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _read(SchoolPostReviewItem item) async {
    final post = item.post;
    final photos = post.photos.where(isSharedGalleryPhoto).toList();
    final published = item.status == GallerySubmissionStatus.approved;
    final author = item.authorLabel ?? 'School member';
    final decision = await showDialog<_ReviewAction>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(post.title),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(post.anonymous ? 'Anonymous · $author' : author),
            if (post.body.isNotEmpty) ...[
              const SizedBox(height: 12),
              SelectableText(post.body),
            ],
            for (final photo in photos)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Image.memory(
                  base64Decode(photo),
                  height: 156,
                  fit: BoxFit.contain,
                ),
              ),
            if (photos.length != post.photos.length)
              const Text('An attached photo could not be opened.'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
          if (published)
            TextButton(
              onPressed: () => Navigator.pop(context, _ReviewAction.delete),
              child: const Text('Delete post'),
            )
          else ...[
            TextButton(
              onPressed: () => Navigator.pop(context, _ReviewAction.reject),
              child: const Text('Reject'),
            ),
            FilledButton(
              onPressed: photos.length == post.photos.length
                  ? () => Navigator.pop(context, _ReviewAction.approve)
                  : null,
              child: const Text('Approve'),
            ),
          ],
        ],
      ),
    );
    if (decision == null || !mounted) return;
    if (decision == _ReviewAction.delete) {
      if (await confirmAction(
            context,
            title: 'Delete this post and its comments?',
            action: 'Delete',
          ) &&
          mounted) {
        await appSave(
          context,
          () => widget.repository.deletePublished(post.id),
        );
      }
      return;
    }
    await appSave(
      context,
      () => widget.repository.decide(
        item,
        approve: decision == _ReviewAction.approve,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Post review')),
    body: ContentColumn(
      maxWidth: 680,
      children: [
        StreamBuilder<bool>(
          stream: _policy,
          builder: (context, snapshot) => SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('Require approval for school posts'),
            subtitle: Text(
              snapshot.hasError
                  ? 'Could not load this school’s setting.'
                  : 'New posts wait for an administrator after the text check.',
            ),
            value: snapshot.data == true,
            onChanged: _saving || !snapshot.hasData ? null : _setRequired,
          ),
        ),
        const Divider(),
        const SizedBox(height: 16),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: SegmentedButton<_ReviewSection>(
            segments: const [
              ButtonSegment(value: _ReviewSection.posts, label: Text('Posts')),
              ButtonSegment(
                value: _ReviewSection.photos,
                label: Text('Photos'),
              ),
              ButtonSegment(
                value: _ReviewSection.published,
                label: Text('Published'),
              ),
            ],
            selected: {_section},
            onSelectionChanged: (value) => setState(() {
              _section = value.single;
              _pending = _section == _ReviewSection.published
                  ? widget.repository.watchPublished()
                  : widget.repository.watchPending(
                      photos: _section == _ReviewSection.photos,
                    );
            }),
          ),
        ),
        const SizedBox(height: 16),
        StreamBuilder<List<SchoolPostReviewItem>>(
          key: ValueKey(_section),
          stream: _pending,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Text('Could not load posts for review.');
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final items = snapshot.requireData;
            if (items.isEmpty) {
              return Text(
                _section == _ReviewSection.published
                    ? 'No published posts.'
                    : 'Nothing is waiting for review.',
              );
            }
            return Column(
              children: [
                for (final (index, item) in items.indexed) ...[
                  if (index > 0) const Divider(height: 1),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(item.post.title),
                    subtitle: Text(
                      item.post.body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _read(item),
                  ),
                ],
              ],
            );
          },
        ),
      ],
    ),
  );
}
