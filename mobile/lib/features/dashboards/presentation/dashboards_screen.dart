import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ulakrss/core/widgets/brand_logo.dart';
import 'package:ulakrss/features/dashboards/models/dashboard_models.dart';
import 'package:ulakrss/features/dashboards/presentation/dashboard_editor_sheet.dart';
import 'package:ulakrss/features/dashboards/presentation/dashboard_reorder_sheet.dart';
import 'package:ulakrss/features/dashboards/providers/dashboards_provider.dart';
import 'package:ulakrss/features/reader/presentation/article_reader_screen.dart';

/// Default landing Smart Dashboards view with Meta-Digest badge, independent
/// queued SSE refresh + cancellation, historical snapshot switcher, and
/// clickable citations opening [ArticleReaderScreen].
class DashboardsScreen extends ConsumerWidget {
  const DashboardsScreen({super.key});

  void _showSnack(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openEditor(
    BuildContext context, {
    DashboardItem? existing,
  }) async {
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => DashboardEditorSheet(existing: existing),
    );
  }

  Future<void> _openReorder(
    BuildContext context,
    List<DashboardItem> dashboards,
  ) async {
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => DashboardReorderSheet(dashboards: dashboards),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    DashboardItem dash,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete dashboard?'),
        content: Text(
          'Delete "${dash.title}" and all its historical snapshots?',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref
          .read(dashboardsControllerProvider.notifier)
          .deleteDashboard(dash.id);
    }
  }

  void _openCitation(BuildContext context, DigestCitation citation) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ArticleReaderScreen.byEntryId(
          entryId: citation.entryId,
          fallbackTitle: citation.title,
          fallbackUrl: citation.url,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<DashboardsState>(dashboardsControllerProvider, (prev, next) {
      if (next.noticeMessage != null &&
          next.noticeMessage != prev?.noticeMessage) {
        _showSnack(context, next.noticeMessage!);
        ref.read(dashboardsControllerProvider.notifier).clearMessages();
      } else if (next.errorMessage != null &&
          next.errorMessage != prev?.errorMessage) {
        _showSnack(context, next.errorMessage!);
        ref.read(dashboardsControllerProvider.notifier).clearMessages();
      }
    });

    final state = ref.watch(dashboardsControllerProvider);
    final selectedDash = state.selectedDashboard;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: const Row(
          children: <Widget>[
            BrandLogo(height: 24, markOnly: true),
            SizedBox(width: 10),
            Text('Smart Dashboards'),
          ],
        ),
        actions: <Widget>[
          if (state.dashboards.length > 1)
            IconButton(
              key: const Key('dashboards_reorder_button'),
              tooltip: 'Reorder dashboards',
              onPressed: () => _openReorder(context, state.dashboards),
              icon: const Icon(Icons.reorder_rounded),
            ),
          IconButton(
            key: const Key('dashboards_create_button'),
            tooltip: 'New dashboard',
            onPressed: () => _openEditor(context),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(color: colorScheme.outline, height: 1),
        ),
      ),
      body: _buildBody(context, ref, state, selectedDash),
    );
  }

  Widget _buildBody(
    BuildContext context,
    WidgetRef ref,
    DashboardsState state,
    DashboardItem? selectedDash,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    if (state.isLoading && state.dashboards.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (state.dashboards.isEmpty) {
      return RefreshIndicator(
        onRefresh: () =>
            ref.read(dashboardsControllerProvider.notifier).loadDashboards(),
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: <Widget>[
            const SizedBox(height: 60),
            Icon(
              Icons.auto_awesome_outlined,
              size: 46,
              color: colorScheme.secondary,
            ),
            const SizedBox(height: 16),
            Text(
              'No Smart Dashboards yet',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Create a briefing prompt across your feeds, categories, tags, or other dashboards.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),
            Center(
              child: FilledButton.icon(
                onPressed: () => _openEditor(context),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Create Dashboard'),
              ),
            ),
          ],
        ),
      );
    }

    final dash = selectedDash!;
    final activeJob = state.activeJobsByDashboard[dash.id];
    final snapshots = state.snapshotsFor(dash.id);
    final selectedSnap = state.selectedSnapshotFor(dash.id);

    return RefreshIndicator(
      onRefresh: () async {
        await ref.read(dashboardsControllerProvider.notifier).loadDashboards();
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
        children: <Widget>[
          if (state.isOffline)
            Container(
              key: const Key('dashboards_offline_banner'),
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: colorScheme.secondary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: colorScheme.secondary.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: <Widget>[
                  Icon(
                    Icons.cloud_off_rounded,
                    size: 16,
                    color: colorScheme.secondary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Offline · showing cached digests',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurface,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => ref
                        .read(dashboardsControllerProvider.notifier)
                        .loadDashboards(),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 28),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          // Dashboard switcher chips
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: state.dashboards.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final item = state.dashboards[index];
                final isSelected = item.id == dash.id;
                final isRefreshing =
                    state.activeJobsByDashboard.containsKey(item.id);
                return ChoiceChip(
                  key: ValueKey<String>('dash_chip_${item.id}'),
                  selected: isSelected,
                  showCheckmark: false,
                  selectedColor: colorScheme.secondary.withValues(alpha: 0.14),
                  side: BorderSide(
                    color: isSelected
                        ? colorScheme.secondary
                        : colorScheme.outline,
                  ),
                  avatar: isRefreshing
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : item.isDefaultLanding
                      ? Icon(
                          Icons.home_rounded,
                          size: 15,
                          color: isSelected
                              ? colorScheme.secondary
                              : colorScheme.onSurfaceVariant,
                        )
                      : (item.isMetaDigest
                            ? Icon(
                                Icons.layers_outlined,
                                size: 15,
                                color: isSelected
                                    ? colorScheme.secondary
                                    : colorScheme.onSurfaceVariant,
                              )
                            : null),
                  label: Text(item.title),
                  onSelected: (_) => ref
                      .read(dashboardsControllerProvider.notifier)
                      .selectDashboard(item.id),
                );
              },
            ),
          ),
          const SizedBox(height: 12),

          // Dashboard header & refresh controls
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              dash.title,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: <Widget>[
                                _MetaPill(label: '${dash.timeframeDays}d window'),
                                if (dash.isDefaultLanding)
                                  const _MetaPill(
                                    label: 'Default landing',
                                    highlighted: true,
                                  ),
                                if (dash.isMetaDigest)
                                  const _MetaPill(
                                    label: 'Meta-Digest',
                                    highlighted: true,
                                  ),
                                if (dash.autoScheduleEnabled)
                                  const _MetaPill(label: 'Scheduled'),
                                for (final cat in dash.categories)
                                  _MetaPill(label: cat),
                                for (final tag in dash.tags)
                                  _MetaPill(label: '#$tag'),
                              ],
                            ),
                          ],
                        ),
                      ),
                      PopupMenuButton<String>(
                        onSelected: (value) {
                          if (value == 'edit') {
                            _openEditor(context, existing: dash);
                          } else if (value == 'delete') {
                            _confirmDelete(context, ref, dash);
                          }
                        },
                        itemBuilder: (_) => const <PopupMenuEntry<String>>[
                          PopupMenuItem<String>(
                            value: 'edit',
                            child: ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.edit_outlined, size: 18),
                              title: Text('Edit'),
                            ),
                          ),
                          PopupMenuItem<String>(
                            value: 'delete',
                            child: ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.delete_outline, size: 18),
                              title: Text('Delete'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  if (dash.prompt.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 10),
                    Text(
                      dash.prompt,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  if (activeJob != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.secondary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: colorScheme.secondary.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        children: <Widget>[
                          const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              activeJob.status == 'pending'
                                  ? 'Queued — waiting for worker…'
                                  : 'Generating digest…',
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: activeJob.isCancelling
                                ? null
                                : () => ref
                                      .read(
                                        dashboardsControllerProvider.notifier,
                                      )
                                      .cancelRefresh(dash.id),
                            child: Text(
                              activeJob.isCancelling ? 'Cancelling…' : 'Cancel',
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        key: const Key('refresh_digest_button'),
                        onPressed: () => ref
                            .read(dashboardsControllerProvider.notifier)
                            .refreshDashboard(dash.id),
                        icon: const Icon(Icons.refresh_rounded, size: 19),
                        label: const Text('Refresh Digest'),
                      ),
                    ),
                ],
              ),
            ),
          ),

          // Historical Snapshot Switcher
          if (snapshots.isNotEmpty) ...<Widget>[
            const SizedBox(height: 14),
            Text(
              'Snapshots',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 36,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: snapshots.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final snap = snapshots[index];
                  final isSelected = selectedSnap?.id == snap.id;
                  final label = DateFormat(
                    'MMM d · HH:mm',
                  ).format(snap.createdAt.toLocal());
                  return ChoiceChip(
                    key: ValueKey<String>('snap_chip_${snap.id}'),
                    selected: isSelected,
                    showCheckmark: false,
                    selectedColor: colorScheme.secondary.withValues(alpha: 0.14),
                    side: BorderSide(
                      color: isSelected
                          ? colorScheme.secondary
                          : colorScheme.outline,
                    ),
                    label: Text(
                      snap.status == 'completed'
                          ? label
                          : '$label (${snap.status})',
                    ),
                    onSelected: (_) => ref
                        .read(dashboardsControllerProvider.notifier)
                        .selectSnapshot(dash.id, snap.id),
                  );
                },
              ),
            ),
          ],

          const SizedBox(height: 14),

          // Active Snapshot Digest Card
          if (state.isLoadingSnapshots && snapshots.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (selectedSnap == null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: <Widget>[
                    Icon(
                      Icons.auto_awesome_outlined,
                      size: 32,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'No digest snapshots yet',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Tap "Refresh Digest" to generate your first briefing.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            _SnapshotDigestView(
              snapshot: selectedSnap,
              onOpenCitation: (citation) => _openCitation(context, citation),
            ),
        ],
      ),
    );
  }
}

class _SnapshotDigestView extends StatelessWidget {
  const _SnapshotDigestView({
    required this.snapshot,
    required this.onOpenCitation,
  });

  final DashboardSnapshotItem snapshot;
  final ValueChanged<DigestCitation> onOpenCitation;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final digest = snapshot.digest;

    if (!snapshot.isCompleted || digest == null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Snapshot status: ${snapshot.status}',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (snapshot.errorDetail != null) ...<Widget>[
                const SizedBox(height: 8),
                Text(
                  snapshot.errorDetail!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.error,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: <Widget>[
                    _MetaPill(
                      label: snapshot.triggerType == 'scheduled'
                          ? 'Scheduled'
                          : 'On-demand',
                    ),
                    if (snapshot.modelUsed != null &&
                        snapshot.modelUsed!.isNotEmpty)
                      _MetaPill(label: snapshot.modelUsed!),
                    _MetaPill(
                      label:
                          '${DateFormat('MMM d').format(snapshot.periodStart.toLocal())} – ${DateFormat('MMM d').format(snapshot.periodEnd.toLocal())}',
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  digest.headline,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                    letterSpacing: -0.3,
                  ),
                ),
                if (digest.keyTakeaways.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 14),
                  Text(
                    'Key takeaways',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colorScheme.secondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final takeaway in digest.keyTakeaways)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Padding(
                            padding: const EdgeInsets.only(top: 7, right: 8),
                            child: Container(
                              width: 5,
                              height: 5,
                              decoration: BoxDecoration(
                                color: colorScheme.secondary,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              takeaway,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                height: 1.45,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
        for (final section in digest.sections) ...<Widget>[
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    section.heading,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    section.summary,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      height: 1.5,
                      color: colorScheme.onSurface.withValues(alpha: 0.9),
                    ),
                  ),
                  if (section.citationEntryIds.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: section.citationEntryIds.map((entryId) {
                        final citation =
                            digest.citationForId(entryId) ??
                            DigestCitation(
                              entryId: entryId,
                              title: 'Source article',
                            );
                        return ActionChip(
                          avatar: Icon(
                            Icons.article_outlined,
                            size: 15,
                            color: colorScheme.secondary,
                          ),
                          label: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 290),
                            child: Text(
                              citation.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          onPressed: () => onOpenCitation(citation),
                        );
                      }).toList(growable: false),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
        if (digest.citations.isNotEmpty) ...<Widget>[
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Sources (${digest.citations.length})',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (var i = 0; i < digest.citations.length; i++) ...<Widget>[
                    if (i > 0) const Divider(),
                    ListTile(
                      key: ValueKey<String>(
                        'citation_${digest.citations[i].entryId}',
                      ),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        Icons.link_rounded,
                        size: 18,
                        color: colorScheme.secondary,
                      ),
                      title: Text(
                        digest.citations[i].title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded, size: 18),
                      onTap: () => onOpenCitation(digest.citations[i]),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({required this.label, this.highlighted = false});

  final String label;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: highlighted
            ? colorScheme.secondary.withValues(alpha: 0.14)
            : colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: highlighted
              ? colorScheme.secondary
              : colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
