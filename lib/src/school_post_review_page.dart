import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import 'app_ui.dart';
import 'campus_photo_media.dart';
import 'data/school_post_review.dart';

class SchoolPostReviewPage extends StatefulWidget {
  const SchoolPostReviewPage({super.key, required this.repository});

  final SchoolPostReview repository;

  @override
  State<SchoolPostReviewPage> createState() => _SchoolPostReviewPageState();
}

class _SchoolPostReviewPageState extends State<SchoolPostReviewPage> {
  late final _policy = widget.repository.watchRequired();
  late var _pending = widget.repository.watchPending();
  bool _showPhotos = false;
  bool _saving = false;

  Future<void> _setRequired(bool required) async {
    setState(() => _saving = true);
    await appSave(context, () => widget.repository.setRequired(required));
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _read(SchoolPostReviewItem item) async {
    final post = item.post;
    final photos = post.photos.where(isSharedGalleryPhoto).toList();
    final decision = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(post.title),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              post.anonymous
                  ? 'Anonymous post'
                  : post.authorName ?? 'School member',
            ),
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
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Reject'),
          ),
          FilledButton(
            onPressed: photos.length == post.photos.length
                ? () => Navigator.pop(context, true)
                : null,
            child: const Text('Approve'),
          ),
        ],
      ),
    );
    if (decision == null || !mounted) return;
    await appSave(
      context,
      () => widget.repository.decide(item, approve: decision),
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
          child: SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Posts')),
              ButtonSegment(value: true, label: Text('Photos')),
            ],
            selected: {_showPhotos},
            onSelectionChanged: (value) => setState(() {
              _showPhotos = value.single;
              _pending = widget.repository.watchPending(photos: _showPhotos);
            }),
          ),
        ),
        const SizedBox(height: 16),
        StreamBuilder<List<SchoolPostReviewItem>>(
          key: ValueKey(_showPhotos),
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
              return const Text('Nothing is waiting for review.');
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
