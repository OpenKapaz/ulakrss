import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ulakrss/core/network/api_client.dart';
import 'package:ulakrss/features/chat/models/chat_models.dart';
import 'package:ulakrss/features/chat/providers/chat_provider.dart';
import 'package:ulakrss/features/reader/presentation/article_reader_screen.dart';

/// Lists opt-in read-only archived Agent Chat conversations.
class ChatArchivesScreen extends ConsumerStatefulWidget {
  const ChatArchivesScreen({super.key});

  @override
  ConsumerState<ChatArchivesScreen> createState() => _ChatArchivesScreenState();
}

class _ChatArchivesScreenState extends ConsumerState<ChatArchivesScreen> {
  @override
  void initState() {
    super.initState();
    Future<void>.microtask(
      () => ref.read(chatControllerProvider.notifier).loadArchives(),
    );
  }

  Future<void> _confirmDelete(ArchivedChatSummary item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete archived chat?'),
        content: Text('Delete "${item.title}" permanently?'),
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
      await ref.read(chatControllerProvider.notifier).deleteArchive(item.id);
    }
  }

  void _openArchive(ArchivedChatSummary item) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _ArchivedChatViewerScreen(summary: item),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(chatControllerProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Chat Archives'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(color: colorScheme.outline, height: 1),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () =>
            ref.read(chatControllerProvider.notifier).loadArchives(),
        child: state.isLoadingArchives && state.archives.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : state.archives.isEmpty
            ? ListView(
                padding: const EdgeInsets.all(24),
                children: <Widget>[
                  const SizedBox(height: 64),
                  Icon(
                    Icons.inventory_2_outlined,
                    size: 42,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'No archived chats yet',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Tap the archive icon in Agent Chat to save a read-only snapshot.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              )
            : ListView.separated(
                padding: const EdgeInsets.all(14),
                itemCount: state.archives.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final item = state.archives[index];
                  final dateLabel = DateFormat(
                    'MMM d, y · HH:mm',
                  ).format(item.createdAt.toLocal());
                  return Card(
                    child: ListTile(
                      key: ValueKey<String>('chat_archive_${item.id}'),
                      contentPadding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
                      leading: Icon(
                        Icons.lock_outline_rounded,
                        color: colorScheme.secondary,
                        size: 20,
                      ),
                      title: Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        '${item.messageCount} msgs · $dateLabel',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      trailing: IconButton(
                        tooltip: 'Delete archive',
                        icon: Icon(
                          Icons.delete_outline,
                          color: colorScheme.onSurfaceVariant,
                          size: 20,
                        ),
                        onPressed: () => _confirmDelete(item),
                      ),
                      onTap: () => _openArchive(item),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class _ArchivedChatViewerScreen extends ConsumerStatefulWidget {
  const _ArchivedChatViewerScreen({required this.summary});

  final ArchivedChatSummary summary;

  @override
  ConsumerState<_ArchivedChatViewerScreen> createState() =>
      _ArchivedChatViewerScreenState();
}

class _ArchivedChatViewerScreenState
    extends ConsumerState<_ArchivedChatViewerScreen> {
  ArchivedChatDetail? _detail;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_load);
  }

  Future<void> _load() async {
    try {
      final detail = await ref
          .read(chatRepositoryProvider)
          .getArchive(widget.summary.id);
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _loading = false;
      });
    } on ApiException catch (err) {
      if (!mounted) return;
      setState(() {
        _error = err.message;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final detail = _detail;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.summary.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(color: colorScheme.outline, height: 1),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : detail == null
          ? Center(
              child: Text(
                _error ?? 'Could not load archive.',
                style: TextStyle(color: colorScheme.error),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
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
                        Icons.lock_outline_rounded,
                        size: 16,
                        color: colorScheme.secondary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Read-only archive snapshot — cannot be resumed.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (detail.timeframeDays != null ||
                    detail.scopedTags.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: <Widget>[
                      if (detail.timeframeDays != null)
                        Chip(label: Text('${detail.timeframeDays}d window')),
                      for (final tag in detail.scopedTags)
                        Chip(label: Text('#$tag')),
                    ],
                  ),
                ],
                const SizedBox(height: 14),
                for (final msg in detail.messages) ...<Widget>[
                  Align(
                    alignment: msg.isUser
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: MediaQuery.sizeOf(context).width * 0.85,
                      ),
                      child: Card(
                        color: msg.isUser
                            ? colorScheme.secondary.withValues(alpha: 0.14)
                            : null,
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                msg.content,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  height: 1.45,
                                ),
                              ),
                              if (msg.sources.isNotEmpty) ...<Widget>[
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: msg.sources
                                      .map(
                                        (src) => ActionChip(
                                          avatar: Icon(
                                            Icons.article_outlined,
                                            size: 14,
                                            color: colorScheme.secondary,
                                          ),
                                          label: ConstrainedBox(
                                            constraints: const BoxConstraints(
                                              maxWidth: 230,
                                            ),
                                            child: Text(
                                              src.title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          onPressed: () {
                                            Navigator.of(context).push(
                                              MaterialPageRoute<void>(
                                                builder: (_) =>
                                                    ArticleReaderScreen.byEntryId(
                                                      entryId: src.entryId,
                                                      fallbackTitle: src.title,
                                                      fallbackUrl: src.url,
                                                    ),
                                              ),
                                            );
                                          },
                                        ),
                                      )
                                      .toList(growable: false),
                                ),
                              ],
                              if (msg.modelUsed != null &&
                                  msg.modelUsed!.isNotEmpty) ...<Widget>[
                                const SizedBox(height: 6),
                                Text(
                                  msg.modelUsed!,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
              ],
            ),
    );
  }
}
