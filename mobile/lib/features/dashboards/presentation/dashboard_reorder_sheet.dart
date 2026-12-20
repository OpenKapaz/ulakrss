import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ulakrss/features/dashboards/models/dashboard_models.dart';
import 'package:ulakrss/features/dashboards/providers/dashboards_provider.dart';

/// Drag-and-drop reorder sheet persisting dashboard order via
/// `PUT /api/v1/dashboards/reorder`.
class DashboardReorderSheet extends ConsumerStatefulWidget {
  const DashboardReorderSheet({super.key, required this.dashboards});

  final List<DashboardItem> dashboards;

  @override
  ConsumerState<DashboardReorderSheet> createState() =>
      _DashboardReorderSheetState();
}

class _DashboardReorderSheetState extends ConsumerState<DashboardReorderSheet> {
  late final List<DashboardItem> _items;

  @override
  void initState() {
    super.initState();
    _items = List<DashboardItem>.from(widget.dashboards);
  }

  Future<void> _save() async {
    final ids = _items.map((d) => d.id).toList(growable: false);
    final ok = await ref
        .read(dashboardsControllerProvider.notifier)
        .reorderDashboards(ids);
    if (ok && mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isSaving = ref.watch(
      dashboardsControllerProvider.select((s) => s.isSaving),
    );

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.72,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'Reorder Dashboards',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Drag handles to change dashboard order.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: ReorderableListView.builder(
                  shrinkWrap: true,
                  itemCount: _items.length,
                  onReorderItem: (oldIndex, newIndex) {
                    setState(() {
                      final moved = _items.removeAt(oldIndex);
                      _items.insert(newIndex, moved);
                    });
                  },
                  itemBuilder: (context, index) {
                    final item = _items[index];
                    return Card(
                      key: ValueKey<String>(item.id),
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: ReorderableDragStartListener(
                          index: index,
                          child: const Icon(Icons.drag_handle_rounded),
                        ),
                        title: Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: item.isDefaultLanding
                            ? Icon(
                                Icons.home_rounded,
                                size: 18,
                                color: colorScheme.secondary,
                              )
                            : null,
                      ),
                    );
                  },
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
                    : const Text('Save order'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
