import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ulakrss/features/dashboards/models/dashboard_models.dart';
import 'package:ulakrss/features/dashboards/providers/dashboards_provider.dart';
import 'package:ulakrss/features/reader/providers/reader_provider.dart';

/// Modal bottom sheet to create or edit a Smart Dashboard (or Meta-Digest).
class DashboardEditorSheet extends ConsumerStatefulWidget {
  const DashboardEditorSheet({
    super.key,
    this.existing,
  });

  final DashboardItem? existing;

  @override
  ConsumerState<DashboardEditorSheet> createState() =>
      _DashboardEditorSheetState();
}

class _DashboardEditorSheetState extends ConsumerState<DashboardEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _promptController;
  late final TextEditingController _timeframeController;
  late final TextEditingController _tagsController;
  late final TextEditingController _cronController;
  late final TextEditingController _maxSnapController;

  late bool _isDefaultLanding;
  late bool _autoSchedule;
  late Set<String> _selectedFeedIds;
  late Set<String> _selectedCategories;
  late Set<String> _selectedSourceDashIds;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _titleController = TextEditingController(text: e?.title ?? '');
    _promptController = TextEditingController(text: e?.prompt ?? '');
    _timeframeController = TextEditingController(
      text: (e?.timeframeDays ?? 7).toString(),
    );
    _tagsController = TextEditingController(
      text: (e?.tags ?? const <String>[]).join(', '),
    );
    _cronController = TextEditingController(
      text: e?.scheduleCron ?? '0 8 * * 0',
    );
    _maxSnapController = TextEditingController(
      text: (e?.maxArchivedSnapshots ?? 12).toString(),
    );
    _isDefaultLanding = e?.isDefaultLanding ?? false;
    _autoSchedule = e?.autoScheduleEnabled ?? false;
    _selectedFeedIds = Set<String>.from(e?.feedIds ?? const <String>[]);
    _selectedCategories = Set<String>.from(e?.categories ?? const <String>[]);
    _selectedSourceDashIds = Set<String>.from(
      e?.sourceDashboardIds ?? const <String>[],
    );
  }

  @override
  void dispose() {
    _titleController.dispose();
    _promptController.dispose();
    _timeframeController.dispose();
    _tagsController.dispose();
    _cronController.dispose();
    _maxSnapController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final timeframe = int.tryParse(_timeframeController.text.trim()) ?? 7;
    final maxSnaps = int.tryParse(_maxSnapController.text.trim());
    final tags = _tagsController.text
        .split(',')
        .map((t) => t.trim().replaceFirst(RegExp(r'^#+'), '').toLowerCase())
        .where((t) => t.isNotEmpty)
        .toSet()
        .toList();

    final draft = DashboardDraft(
      title: _titleController.text.trim(),
      prompt: _promptController.text.trim(),
      timeframeDays: timeframe.clamp(1, 90),
      feedIds: _selectedFeedIds.toList(),
      categories: _selectedCategories.toList(),
      tags: tags,
      sourceDashboardIds: _selectedSourceDashIds.toList(),
      isDefaultLanding: _isDefaultLanding,
      autoScheduleEnabled: _autoSchedule,
      scheduleCron: _autoSchedule ? _cronController.text.trim() : null,
      maxArchivedSnapshots: _autoSchedule ? maxSnaps : null,
    );

    final notifier = ref.read(dashboardsControllerProvider.notifier);
    final ok = widget.existing == null
        ? await notifier.createDashboard(draft)
        : await notifier.updateDashboard(widget.existing!.id, draft);
    if (ok && mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isSaving = ref.watch(
      dashboardsControllerProvider.select((s) => s.isSaving),
    );
    final allDashboards = ref.watch(
      dashboardsControllerProvider.select((s) => s.dashboards),
    );
    final otherDashboards = allDashboards
        .where((d) => d.id != widget.existing?.id)
        .toList(growable: false);
    final readerState = ref.watch(readerControllerProvider);
    final categories = readerState.availableCategories;
    final subscriptions = readerState.subscriptions;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.9,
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
                  widget.existing == null
                      ? 'New Smart Dashboard'
                      : 'Edit Smart Dashboard',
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
                          controller: _titleController,
                          decoration: const InputDecoration(
                            labelText: 'Title',
                            hintText: 'Daily AI & Linux Briefing',
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'Title is required.'
                              : null,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _promptController,
                          maxLines: 3,
                          decoration: const InputDecoration(
                            labelText: 'Prompt',
                            hintText:
                                'Summarize key engineering and policy updates, grouped by theme.',
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'Prompt is required.'
                              : null,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _timeframeController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Timeframe (days, 1–90)',
                          ),
                          validator: (v) {
                            final n = int.tryParse((v ?? '').trim());
                            if (n == null || n < 1 || n > 90) {
                              return 'Enter a number between 1 and 90.';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _tagsController,
                          decoration: const InputDecoration(
                            labelText: 'Tags scope (optional, comma-separated)',
                            hintText: 'ai, linux, rust',
                          ),
                        ),
                        if (categories.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 14),
                          Text(
                            'Categories (optional)',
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
                          Text(
                            'Feeds (optional)',
                            style: theme.textTheme.labelLarge,
                          ),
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
                        if (otherDashboards.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 14),
                          Text(
                            'Meta-Digest sources (optional)',
                            style: theme.textTheme.labelLarge,
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: otherDashboards
                                .map(
                                  (dash) => FilterChip(
                                    label: Text(dash.title),
                                    selected: _selectedSourceDashIds.contains(
                                      dash.id,
                                    ),
                                    onSelected: (sel) => setState(() {
                                      if (sel) {
                                        _selectedSourceDashIds.add(dash.id);
                                      } else {
                                        _selectedSourceDashIds.remove(dash.id);
                                      }
                                    }),
                                  ),
                                )
                                .toList(growable: false),
                          ),
                        ],
                        const SizedBox(height: 12),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Default landing dashboard'),
                          subtitle: const Text(
                            'Open this dashboard automatically on launch.',
                          ),
                          value: _isDefaultLanding,
                          onChanged: (val) =>
                              setState(() => _isDefaultLanding = val),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Auto-schedule snapshots'),
                          subtitle: const Text(
                            'Generate digests automatically on a cron schedule.',
                          ),
                          value: _autoSchedule,
                          onChanged: (val) =>
                              setState(() => _autoSchedule = val),
                        ),
                        if (_autoSchedule) ...<Widget>[
                          const SizedBox(height: 8),
                          TextFormField(
                            controller: _cronController,
                            decoration: const InputDecoration(
                              labelText: 'Cron expression',
                              hintText: '0 8 * * 0',
                            ),
                            validator: (v) =>
                                _autoSchedule && (v == null || v.trim().isEmpty)
                                ? 'Cron expression is required.'
                                : null,
                          ),
                          const SizedBox(height: 10),
                          TextFormField(
                            controller: _maxSnapController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Max archived snapshots',
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: isSaving ? null : _save,
                  child: isSaving
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(
                          widget.existing == null
                              ? 'Create dashboard'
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
