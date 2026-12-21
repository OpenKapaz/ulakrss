import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ulakrss/features/niches/models/niche_models.dart';
import 'package:ulakrss/features/niches/providers/niches_provider.dart';
import 'package:ulakrss/features/reader/providers/reader_provider.dart';

/// Modal bottom sheet to create or edit an owned Niche.
class NicheEditorSheet extends ConsumerStatefulWidget {
  const NicheEditorSheet({super.key, this.existing});

  final NicheDetail? existing;

  @override
  ConsumerState<NicheEditorSheet> createState() => _NicheEditorSheetState();
}

class _NicheEditorSheetState extends ConsumerState<NicheEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _tagsController;
  late Set<String> _selectedFeedIds;
  late Set<String> _selectedCategories;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameController = TextEditingController(text: e?.name ?? '');
    _descriptionController = TextEditingController(text: e?.description ?? '');
    _tagsController = TextEditingController(
      text: (e?.tags ?? const <String>[]).join(', '),
    );
    _selectedFeedIds = Set<String>.from(e?.feedIds ?? const <String>[]);
    _selectedCategories = Set<String>.from(e?.categories ?? const <String>[]);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _tagsController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final tags = _tagsController.text
        .split(',')
        .map((t) => t.trim().replaceFirst(RegExp(r'^#+'), '').toLowerCase())
        .where((t) => t.isNotEmpty)
        .toSet()
        .toList();

    final draft = NicheDraft(
      name: _nameController.text.trim(),
      description: _descriptionController.text.trim(),
      feedIds: _selectedFeedIds.toList(),
      categories: _selectedCategories.toList(),
      tags: tags,
    );

    final notifier = ref.read(nichesControllerProvider.notifier);
    final ok = widget.existing == null
        ? await notifier.createNiche(draft)
        : await notifier.updateNiche(widget.existing!.id, draft);
    if (ok && mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isSaving = ref.watch(
      nichesControllerProvider.select((s) => s.isSaving),
    );
    final readerState = ref.watch(readerControllerProvider);
    final categories = readerState.availableCategories;
    final subscriptions = readerState.subscriptions;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.88,
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            0,
            20,
            MediaQuery.viewInsetsOf(context).bottom + 20,
          ),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  widget.existing == null ? 'New Niche' : 'Edit Niche',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 14),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        TextFormField(
                          key: const Key('niche_name_field'),
                          controller: _nameController,
                          decoration: const InputDecoration(
                            labelText: 'Name',
                            hintText: 'Linux & AI Radar',
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'Name is required.'
                              : null,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _descriptionController,
                          maxLines: 2,
                          decoration: const InputDecoration(
                            labelText: 'Description (optional)',
                            hintText: 'Dynamic slice of feeds and topics.',
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _tagsController,
                          decoration: const InputDecoration(
                            labelText: 'Tags (optional, comma-separated)',
                            hintText: 'linux, ai, rust',
                          ),
                        ),
                        if (categories.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 14),
                          Text(
                            'Categories',
                            style: theme.textTheme.labelLarge,
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: categories
                                .map(
                                  (cat) => FilterChip(
                                    label: Text(cat),
                                    selected: _selectedCategories.contains(cat),
                                    onSelected: (sel) => setState(() {
                                      if (sel) {
                                        _selectedCategories.add(cat);
                                      } else {
                                        _selectedCategories.remove(cat);
                                      }
                                    }),
                                  ),
                                )
                                .toList(growable: false),
                          ),
                        ],
                        if (subscriptions.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 14),
                          Text('Feeds', style: theme.textTheme.labelLarge),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: subscriptions
                                .map(
                                  (sub) => FilterChip(
                                    label: Text(sub.displayTitle),
                                    selected: _selectedFeedIds.contains(
                                      sub.feedId,
                                    ),
                                    onSelected: (sel) => setState(() {
                                      if (sel) {
                                        _selectedFeedIds.add(sub.feedId);
                                      } else {
                                        _selectedFeedIds.remove(sub.feedId);
                                      }
                                    }),
                                  ),
                                )
                                .toList(growable: false),
                          ),
                        ],
                        const SizedBox(height: 12),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  key: const Key('niche_save_button'),
                  onPressed: isSaving ? null : _save,
                  child: isSaving
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(
                          widget.existing == null
                              ? 'Create niche'
                              : 'Save changes',
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
