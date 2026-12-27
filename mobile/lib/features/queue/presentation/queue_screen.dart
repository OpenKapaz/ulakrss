import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ulakrss/features/queue/models/queue_models.dart';
import 'package:ulakrss/features/queue/providers/queue_provider.dart';

/// User-scoped background action queue with Active/All filter and mid-run
/// cancellation.
class QueueScreen extends ConsumerWidget {
  const QueueScreen({super.key});

  void _showSnack(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<QueueState>(queueControllerProvider, (prev, next) {
      if (next.noticeMessage != null &&
          next.noticeMessage != prev?.noticeMessage) {
        _showSnack(context, next.noticeMessage!);
        ref.read(queueControllerProvider.notifier).clearMessages();
      } else if (next.errorMessage != null &&
          next.errorMessage != prev?.errorMessage) {
        _showSnack(context, next.errorMessage!);
        ref.read(queueControllerProvider.notifier).clearMessages();
      }
    });

    final state = ref.watch(queueControllerProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: <Widget>[
            const Text('Action Queue'),
            if (state.activeCount > 0) ...<Widget>[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: colorScheme.secondary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${state.activeCount}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colorScheme.secondary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ],
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(color: colorScheme.outline, height: 1),
        ),
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<String>(
                key: const Key('queue_filter_segmented'),
                segments: const <ButtonSegment<String>>[
                  ButtonSegment<String>(value: 'all', label: Text('All')),
                  ButtonSegment<String>(
                    value: 'active',
                    label: Text('Active'),
                  ),
                ],
                selected: <String>{state.statusFilter},
                onSelectionChanged: (sel) => ref
                    .read(queueControllerProvider.notifier)
                    .setFilter(sel.first),
              ),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () =>
                  ref.read(queueControllerProvider.notifier).loadQueue(),
              child: state.isLoading && state.items.isEmpty
                  ? const Center(child: CircularProgressIndicator())
                  : state.items.isEmpty
                  ? ListView(
                      padding: const EdgeInsets.all(24),
                      children: <Widget>[
                        const SizedBox(height: 60),
                        Icon(
                          Icons.checklist_rounded,
                          size: 42,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          state.statusFilter == 'active'
                              ? 'No active background jobs'
                              : 'No queued jobs yet',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                      itemCount: state.items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final item = state.items[index];
                        final cancelling = state.cancellingIds.contains(
                          item.id,
                        );
                        return _QueueCard(
                          item: item,
                          cancelling: cancelling,
                          onCancel: () => ref
                              .read(queueControllerProvider.notifier)
                              .cancelItem(item),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QueueCard extends StatelessWidget {
  const _QueueCard({
    required this.item,
    required this.cancelling,
    required this.onCancel,
  });

  final QueueItem item;
  final bool cancelling;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final statusColor = switch (item.status) {
      'completed' => Colors.green,
      'failed' => colorScheme.error,
      'pending' || 'generating' => colorScheme.secondary,
      _ => colorScheme.onSurfaceVariant,
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(
                  switch (item.kind) {
                    'pdf_archive' => Icons.picture_as_pdf_outlined,
                    'retag_batch' => Icons.sell_outlined,
                    _ => Icons.auto_awesome_outlined,
                  },
                  size: 18,
                  color: colorScheme.secondary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    item.status,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: statusColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '${item.subtitle ?? item.kind} · ${DateFormat('MMM d · HH:mm').format(item.createdAt.toLocal())}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            if (item.error != null && item.error!.isNotEmpty) ...<Widget>[
              const SizedBox(height: 6),
              Text(
                item.error!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.error,
                ),
              ),
            ],
            if (item.cancellable) ...<Widget>[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: cancelling ? null : onCancel,
                  child: Text(cancelling ? 'Cancelling…' : 'Cancel job'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
