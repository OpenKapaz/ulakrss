import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import 'package:ulakrss/core/network/api_client.dart';
import 'package:ulakrss/features/feeds/models/feed_models.dart';
import 'package:ulakrss/features/feeds/providers/feeds_provider.dart';
import 'package:ulakrss/features/reader/models/reader_models.dart';

/// Feed subscription management screen with discovery, manual refresh,
/// edit/unsubscribe, and OPML import/export.
class FeedsScreen extends ConsumerWidget {
  const FeedsScreen({super.key});

  void _showSnack(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openAddSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const AddFeedSheet(),
    );
  }

  Future<void> _openEditSheet(
    BuildContext context,
    SubscriptionItem sub,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _EditFeedSheet(sub: sub),
    );
  }

  Future<void> _openImportOpmlDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final controller = TextEditingController();
    final xml = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Import OPML'),
        content: TextField(
          controller: controller,
          maxLines: 8,
          decoration: const InputDecoration(
            hintText: 'Paste OPML 2.0 XML here…',
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text.trim()),
            child: const Text('Import'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (xml != null && xml.isNotEmpty) {
      await ref.read(feedsControllerProvider.notifier).importOpml(xml);
    }
  }

  Future<void> _exportOpml(BuildContext context, WidgetRef ref) async {
    final file = await ref
        .read(feedsControllerProvider.notifier)
        .exportOpmlFile();
    if (file == null || !context.mounted) return;
    await SharePlus.instance.share(
      ShareParams(
        files: <XFile>[XFile(file.path, mimeType: 'application/xml')],
        subject: 'UlakRSS Subscriptions OPML',
      ),
    );
  }

  Future<void> _confirmUnsubscribe(
    BuildContext context,
    WidgetRef ref,
    SubscriptionItem sub,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Unsubscribe?'),
        content: Text('Remove "${sub.displayTitle}" from your subscriptions?'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Unsubscribe'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref
          .read(feedsControllerProvider.notifier)
          .unsubscribe(sub.id);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<FeedsState>(feedsControllerProvider, (prev, next) {
      if (next.noticeMessage != null &&
          next.noticeMessage != prev?.noticeMessage) {
        _showSnack(context, next.noticeMessage!);
        ref.read(feedsControllerProvider.notifier).clearMessages();
      } else if (next.errorMessage != null &&
          next.errorMessage != prev?.errorMessage) {
        _showSnack(context, next.errorMessage!);
        ref.read(feedsControllerProvider.notifier).clearMessages();
      }
    });

    final state = ref.watch(feedsControllerProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Feeds & OPML'),
        actions: <Widget>[
          IconButton(
            key: const Key('feeds_add_button'),
            tooltip: 'Add or discover feed',
            onPressed: () => _openAddSheet(context),
            icon: const Icon(Icons.add_rounded),
          ),
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'import') {
                _openImportOpmlDialog(context, ref);
              } else if (value == 'export') {
                _exportOpml(context, ref);
              }
            },
            itemBuilder: (_) => const <PopupMenuEntry<String>>[
              PopupMenuItem<String>(
                value: 'import',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.file_upload_outlined, size: 18),
                  title: Text('Import OPML'),
                ),
              ),
              PopupMenuItem<String>(
                value: 'export',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.file_download_outlined, size: 18),
                  title: Text('Export OPML'),
                ),
              ),
            ],
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(color: colorScheme.outline, height: 1),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () =>
            ref.read(feedsControllerProvider.notifier).loadSubscriptions(),
        child: state.isLoading && state.subscriptions.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : state.subscriptions.isEmpty
            ? ListView(
                padding: const EdgeInsets.all(24),
                children: <Widget>[
                  const SizedBox(height: 60),
                  Icon(
                    Icons.rss_feed_rounded,
                    size: 44,
                    color: colorScheme.secondary,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'No feeds subscribed yet',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Center(
                    child: FilledButton.icon(
                      onPressed: () => _openAddSheet(context),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Add Feed'),
                    ),
                  ),
                ],
              )
            : ListView.separated(
                padding: const EdgeInsets.all(14),
                itemCount: state.subscriptions.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final sub = state.subscriptions[index];
                  final refreshing = state.refreshingIds.contains(sub.id);
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  sub.displayTitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  sub.feed.url,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: <Widget>[
                                    if (sub.category != null &&
                                        sub.category!.isNotEmpty)
                                      _FeedBadge(label: sub.category!),
                                    if (sub.autoArchiveEnabled)
                                      const _FeedBadge(label: 'Auto-PDF'),
                                    if (sub.feed.failureCount > 0)
                                      _FeedBadge(
                                        label:
                                            '${sub.feed.failureCount} failed',
                                        isError: true,
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Refresh feed',
                            onPressed: refreshing
                                ? null
                                : () => ref
                                      .read(feedsControllerProvider.notifier)
                                      .refreshFeed(sub.id),
                            icon: refreshing
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.refresh_rounded, size: 20),
                          ),
                          PopupMenuButton<String>(
                            onSelected: (value) {
                              if (value == 'edit') {
                                _openEditSheet(context, sub);
                              } else if (value == 'delete') {
                                _confirmUnsubscribe(context, ref, sub);
                              }
                            },
                            itemBuilder: (_) => const <PopupMenuEntry<String>>[
                              PopupMenuItem<String>(
                                value: 'edit',
                                child: Text('Edit'),
                              ),
                              PopupMenuItem<String>(
                                value: 'delete',
                                child: Text('Unsubscribe'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class _FeedBadge extends StatelessWidget {
  const _FeedBadge({required this.label, this.isError = false});

  final String label;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: isError
            ? colorScheme.error.withValues(alpha: 0.14)
            : colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: isError ? colorScheme.error : colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class AddFeedSheet extends ConsumerStatefulWidget {
  const AddFeedSheet({
    super.key,
    this.initialUrl,
    this.autoDiscover = false,
  });

  final String? initialUrl;
  final bool autoDiscover;

  @override
  ConsumerState<AddFeedSheet> createState() => _AddFeedSheetState();
}

class _AddFeedSheetState extends ConsumerState<AddFeedSheet> {
  final _urlController = TextEditingController();
  final _titleController = TextEditingController();
  final _categoryController = TextEditingController();
  bool _autoArchive = false;
  bool _discovering = false;
  List<DiscoveredFeedItem> _discovered = const <DiscoveredFeedItem>[];
  String? _error;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialUrl?.trim();
    if (initial != null && initial.isNotEmpty) {
      _urlController.text = initial;
      if (widget.autoDiscover) {
        Future<void>.microtask(_discover);
      }
    }
  }

  @override
  void dispose() {
    _urlController.dispose();
    _titleController.dispose();
    _categoryController.dispose();
    super.dispose();
  }

  Future<void> _discover() async {
    final url = _urlController.text.trim();
    if (url.isEmpty) return;
    setState(() {
      _discovering = true;
      _error = null;
      _discovered = const <DiscoveredFeedItem>[];
    });
    try {
      final found = await ref
          .read(feedsRepositoryProvider)
          .discoverFeeds(url);
      if (!mounted) return;
      setState(() {
        _discovered = found;
        _discovering = false;
        if (found.isEmpty) {
          _error = 'No feeds discovered at that URL.';
        }
      });
    } on ApiException catch (err) {
      if (!mounted) return;
      setState(() {
        _discovering = false;
        _error = err.message;
      });
    }
  }

  Future<void> _subscribe(String url, {String? title}) async {
    final ok = await ref.read(feedsControllerProvider.notifier).subscribe(
      url: url,
      customTitle: title ?? _titleController.text,
      category: _categoryController.text,
      autoArchiveEnabled: _autoArchive,
    );
    if (ok && mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isSaving = ref.watch(
      feedsControllerProvider.select((s) => s.isSaving),
    );

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'Add or Discover Feed',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _urlController,
                keyboardType: TextInputType.url,
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: 'Feed or Website URL',
                  hintText: 'https://example.com/feed.xml',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _titleController,
                decoration: const InputDecoration(
                  labelText: 'Custom title (optional)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _categoryController,
                decoration: const InputDecoration(
                  labelText: 'Category (optional)',
                  hintText: 'Tech',
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Auto-archive PDFs'),
                value: _autoArchive,
                onChanged: (val) => setState(() => _autoArchive = val),
              ),
              if (_error != null) ...<Widget>[
                const SizedBox(height: 6),
                Text(
                  _error!,
                  style: TextStyle(
                    color: theme.colorScheme.error,
                    fontSize: 13,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _discovering || isSaving ? null : _discover,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                      ),
                      child: Text(_discovering ? 'Scanning…' : 'Discover'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: isSaving
                          ? null
                          : () => _subscribe(_urlController.text),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 44),
                      ),
                      child: const Text('Subscribe'),
                    ),
                  ),
                ],
              ),
              if (_discovered.isNotEmpty) ...<Widget>[
                const SizedBox(height: 14),
                Text('Discovered feeds', style: theme.textTheme.labelLarge),
                const SizedBox(height: 6),
                for (final item in _discovered)
                  Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      dense: true,
                      title: Text(item.title ?? item.url),
                      subtitle: Text(item.url),
                      trailing: TextButton(
                        onPressed: isSaving
                            ? null
                            : () => _subscribe(item.url, title: item.title),
                        child: const Text('Add'),
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _EditFeedSheet extends ConsumerStatefulWidget {
  const _EditFeedSheet({required this.sub});

  final SubscriptionItem sub;

  @override
  ConsumerState<_EditFeedSheet> createState() => _EditFeedSheetState();
}

class _EditFeedSheetState extends ConsumerState<_EditFeedSheet> {
  late final TextEditingController _titleController;
  late final TextEditingController _categoryController;
  late bool _autoArchive;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(
      text: widget.sub.customTitle ?? '',
    );
    _categoryController = TextEditingController(
      text: widget.sub.category ?? '',
    );
    _autoArchive = widget.sub.autoArchiveEnabled;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _categoryController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final ok = await ref
        .read(feedsControllerProvider.notifier)
        .updateSubscription(
          widget.sub.id,
          customTitle: _titleController.text,
          category: _categoryController.text,
          autoArchiveEnabled: _autoArchive,
        );
    if (ok && mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isSaving = ref.watch(
      feedsControllerProvider.select((s) => s.isSaving),
    );
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'Edit Subscription',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _titleController,
              decoration: const InputDecoration(labelText: 'Custom title'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _categoryController,
              decoration: const InputDecoration(labelText: 'Category'),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Auto-archive PDFs'),
              value: _autoArchive,
              onChanged: (val) => setState(() => _autoArchive = val),
            ),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: isSaving ? null : _save,
              child: const Text('Save changes'),
            ),
          ],
        ),
      ),
    );
  }
}
