import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';

import 'app_ui.dart';
import 'data/school_post_categories.dart';

class SchoolPostCategoryPage extends StatefulWidget {
  const SchoolPostCategoryPage({
    super.key,
    required this.schoolName,
    required this.repository,
  });

  final String schoolName;
  final SchoolPostCategories repository;

  @override
  State<SchoolPostCategoryPage> createState() => _SchoolPostCategoryPageState();
}

class _SchoolPostCategoryPageState extends State<SchoolPostCategoryPage> {
  late var _categories = widget.repository.watch();
  bool _busy = false;

  Future<void> _edit([SchoolPostCategory? category]) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _PostCategoryNameDialog(category: category),
    );
    if (name == null || !mounted) return;
    await _save(() => widget.repository.save(name, id: category?.id));
  }

  Future<void> _remove(SchoolPostCategory category) async {
    final confirmed = await confirmAction(
      context,
      title: 'Remove ${category.name}?',
      action: 'Remove category',
    );
    if (!confirmed || !mounted) return;
    await _save(() => widget.repository.remove(category.id));
  }

  Future<void> _save(Future<void> Function() write) async {
    if (_busy) return;
    setState(() => _busy = true);
    await appSave(context, write);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Post categories')),
    body: ContentColumn(
      maxWidth: 600,
      children: [
        Text(widget.schoolName, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: _busy ? null : () => _edit(),
            icon: const Icon(CupertinoIcons.plus),
            label: const Text('Add category'),
          ),
        ),
        StreamBuilder<List<SchoolPostCategory>>(
          stream: _categories,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return TextButton(
                onPressed: () =>
                    setState(() => _categories = widget.repository.watch()),
                child: const Text('Retry loading categories'),
              );
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final categories = snapshot.requireData;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (categories.isEmpty) const Text('No categories yet.'),
                for (final category in categories)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(category.name),
                    onTap: _busy ? null : () => _edit(category),
                    trailing: IconButton(
                      tooltip: 'Remove ${category.name}',
                      icon: const Icon(CupertinoIcons.trash, size: 18),
                      onPressed: _busy ? null : () => _remove(category),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    ),
  );
}

class _PostCategoryNameDialog extends StatefulWidget {
  const _PostCategoryNameDialog({this.category});

  final SchoolPostCategory? category;

  @override
  State<_PostCategoryNameDialog> createState() =>
      _PostCategoryNameDialogState();
}

class _PostCategoryNameDialogState extends State<_PostCategoryNameDialog> {
  late final _name = TextEditingController(text: widget.category?.name);
  final _form = GlobalKey<FormState>();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    if (_form.currentState!.validate()) {
      Navigator.pop(context, _name.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.category == null ? 'Add category' : 'Rename category'),
    content: Form(
      key: _form,
      child: TextFormField(
        controller: _name,
        decoration: const InputDecoration(labelText: 'Category name'),
        maxLength: 40,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        validator: (value) =>
            value?.trim().isNotEmpty == true ? null : 'Enter a name.',
        onFieldSubmitted: (_) => _submit(),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _submit, child: const Text('Save')),
    ],
  );
}
