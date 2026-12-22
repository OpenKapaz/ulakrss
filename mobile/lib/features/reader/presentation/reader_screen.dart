import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ulakrss/core/widgets/brand_logo.dart';
import 'package:ulakrss/features/reader/models/reader_models.dart';
import 'package:ulakrss/features/reader/presentation/article_reader_screen.dart';
import 'package:ulakrss/features/reader/providers/reader_provider.dart';

/// Cursor-paginated RSS Reader with search, Feed/Category/Niche scope filters,
/// searchable multi-tag Tag Cloud, bulk mark-read, and optimistic read/star toggles.
class ReaderScreen extends ConsumerStatefulWidget {
  const ReaderScreen({super.key});

  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<ReaderScreen> {
  final _scrollController = ScrollController();
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 320) {
      ref.read(readerControllerProvider.notifier).loadMore();
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _confirmMarkAllRead(ReaderState state) async {
    final scopeParts = <String>[
      if (state.feedId != null)
        'feed "${state.feedLabel(state.feedId) ?? 'selected'}"',
      if (state.nicheId != null)
        'niche "${state.nicheLabel(state.nicheId) ?? 'selected'}"',
      if (state.category != null) 'category "${state.category}"',
    ];
    final scopeDesc = scopeParts.isEmpty
        ? 'all your subscriptions and accepted niches'
        : scopeParts.join(', ');

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Mark all as read?'),
        content: Text('This will mark unread entries in $scopeDesc as read.'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Mark read'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(readerControllerProvider.notifier).markAllRead();
    }
  }

  Future<void> _openScopeSheet(ReaderState state) async {
    final result = await showModalBottomSheet<_ScopeSelection>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ScopeFilterSheet(state: state),
    );
    if (result != null) {
      await ref.read(readerControllerProvider.notifier).applyScope(
        feedId: result.feedId,
        nicheId: result.nicheId,
        category: result.category,
      );
    }
  }

  Future<void> _openTagCloudSheet(ReaderState state) async {
    final selected = await showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _TagCloudSheet(
        tags: state.topTags,
        initialSelected: state.selectedTags,
      ),
    );
    if (selected != null) {
      await ref
          .read(readerControllerProvider.notifier)
          .setSelectedTags(selected);
    }
  }

  void _openEntry(EntryItem entry) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ArticleReaderScreen(entry: entry),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<ReaderState>(readerControllerProvider, (prev, next) {
      if (next.noticeMessage != null &&
          next.noticeMessage != prev?.noticeMessage) {
        _showMessage(next.noticeMessage!);
        ref.read(readerControllerProvider.notifier).clearMessages();
      } else if (next.errorMessage != null &&
          next.errorMessage != prev?.errorMessage) {
        _showMessage(next.errorMessage!);
        ref.read(readerControllerProvider.notifier).clearMessages();
      }
    });

    final state = ref.watch(readerControllerProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final hasScope =
        state.feedId != null ||
        state.nicheId != null ||
        state.category != null;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: <Widget>[
            const BrandLogo(height: 24, markOnly: true),
            const SizedBox(width: 10),
            const Text('Reader'),
            if (state.stats.totalUnread > 0) ...<Widget>[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: colorScheme.secondary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${state.stats.totalUnread}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colorScheme.secondary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: <Widget>[
          IconButton(
            key: const Key('reader_filter_button'),
            tooltip: 'Filter feed, category, or niche',
            onPressed: () => _openScopeSheet(state),
            icon: Badge(
              isLabelVisible: hasScope,
              backgroundColor: colorScheme.secondary,
              child: const Icon(Icons.filter_list_rounded),
            ),
          ),
          IconButton(
            key: const Key('reader_tags_button'),
            tooltip: 'Tags',
            onPressed: () => _openTagCloudSheet(state),
            icon: Badge(
              isLabelVisible: state.selectedTags.isNotEmpty,
              label: Text('${state.selectedTags.length}'),
              backgroundColor: colorScheme.secondary,
              child: const Icon(Icons.label_outline_rounded),
            ),
          ),
          IconButton(
            tooltip: 'Mark all read',
            onPressed: () => _confirmMarkAllRead(state),
            icon: const Icon(Icons.done_all_rounded),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(color: colorScheme.outline, height: 1),
        ),
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
            child: TextField(
              key: const Key('reader_search_field'),
              controller: _searchController,
              textInputAction: TextInputAction.search,
              onSubmitted: (val) =>
                  ref.read(readerControllerProvider.notifier).setSearchQuery(val),
              decoration: InputDecoration(
                hintText: 'Search articles…',
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                suffixIcon: state.searchQuery.isNotEmpty ||
                        _searchController.text.isNotEmpty
                    ? IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          _searchController.clear();
                          ref
                              .read(readerControllerProvider.notifier)
                              .setSearchQuery('');
                          setState(() {});
                        },
                      )
                    : null,
              ),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              children: <Widget>[
                FilterChip(
                  key: const Key('reader_unread_chip'),
                  label: const Text('Unread'),
                  selected: state.unreadOnly,
                  onSelected: (_) => ref
                      .read(readerControllerProvider.notifier)
                      .toggleUnreadOnly(),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  key: const Key('reader_starred_chip'),
                  label: const Text('Starred'),
                  selected: state.starredOnly,
                  onSelected: (_) => ref
                      .read(readerControllerProvider.notifier)
                      .toggleStarredOnly(),
                ),
                if (state.nicheId != null) ...<Widget>[
                  const SizedBox(width: 8),
                  InputChip(
                    avatar: const Icon(Icons.layers_outlined, size: 16),
                    label: Text(state.nicheLabel(state.nicheId) ?? 'Niche'),
                    onDeleted: () => ref
                        .read(readerControllerProvider.notifier)
                        .clearScopeField(niche: true),
                  ),
                ],
                if (state.category != null) ...<Widget>[
                  const SizedBox(width: 8),
                  InputChip(
                    label: Text(state.category!),
                    onDeleted: () => ref
                        .read(readerControllerProvider.notifier)
                        .clearScopeField(category: true),
                  ),
                ],
                if (state.feedId != null) ...<Widget>[
                  const SizedBox(width: 8),
                  InputChip(
                    avatar: const Icon(Icons.rss_feed_rounded, size: 16),
                    label: Text(state.feedLabel(state.feedId) ?? 'Feed'),
                    onDeleted: () => ref
                        .read(readerControllerProvider.notifier)
                        .clearScopeField(feed: true),
                  ),
                ],
                for (final tag in state.selectedTags) ...<Widget>[
                  const SizedBox(width: 8),
                  InputChip(
                    label: Text('#$tag'),
                    onDeleted: () => ref
                        .read(readerControllerProvider.notifier)
                        .toggleTag(tag),
                  ),
                ],
                if (state.hasActiveFilters) ...<Widget>[
                  const SizedBox(width: 8),
                  ActionChip(
                    label: const Text('Clear'),
                    onPressed: () {
                      _searchController.clear();
                      ref
                          .read(readerControllerProvider.notifier)
                          .clearAllFilters();
                    },
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 4),
          if (state.isOffline || state.pendingSyncCount > 0)
            Container(
              key: const Key('reader_offline_banner'),
              margin: const EdgeInsets.fromLTRB(14, 2, 14, 6),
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
                    state.isOffline
                        ? Icons.cloud_off_rounded
                        : Icons.sync_rounded,
                    size: 16,
                    color: colorScheme.secondary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      <String>[
                        if (state.isOffline)
                          'Offline · showing cached articles',
                        if (state.pendingSyncCount > 0)
                          '${state.pendingSyncCount} pending sync',
                      ].join(' · '),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurface,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () =>
                        ref.read(readerControllerProvider.notifier).refreshAll(),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 28),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(state.isOffline ? 'Retry' : 'Sync'),
                  ),
                ],
              ),
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () =>
                  ref.read(readerControllerProvider.notifier).refreshAll(),
              child: _buildList(context, state),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList(BuildContext context, ReaderState state) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    if (state.isLoading && state.entries.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (state.entries.isEmpty) {
      return ListView(
        children: <Widget>[
          const SizedBox(height: 80),
          Icon(
            Icons.inbox_outlined,
            size: 44,
            color: colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          Text(
            state.hasActiveFilters
                ? 'No entries match your filters.'
                : 'Your inbox is empty.',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            state.hasActiveFilters
                ? 'Try clearing search or filter chips.'
                : 'Pull to refresh once your feeds are polled.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      );
    }

    return ListView.separated(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 24),
      itemCount: state.entries.length + (state.isLoadingMore ? 1 : 0),
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        if (index >= state.entries.length) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          );
        }
        final entry = state.entries[index];
        return _EntryCard(
          entry: entry,
          onTap: () => _openEntry(entry),
          onToggleStar: () => ref
              .read(readerControllerProvider.notifier)
              .toggleStar(entry.id),
          onToggleRead: () => ref
              .read(readerControllerProvider.notifier)
              .toggleRead(entry.id),
          onTapTag: (tag) =>
              ref.read(readerControllerProvider.notifier).toggleTag(tag),
        );
      },
    );
  }
}

class _EntryCard extends StatelessWidget {
  const _EntryCard({
    required this.entry,
    required this.onTap,
    required this.onToggleStar,
    required this.onToggleRead,
    required this.onTapTag,
  });

  final EntryItem entry;
  final VoidCallback onTap;
  final VoidCallback onToggleStar;
  final VoidCallback onToggleRead;
  final ValueChanged<String> onTapTag;

  String _relativeTime(DateTime dateTime) {
    final diff = DateTime.now().difference(dateTime.toLocal());
    if (diff.inMinutes < 1) return 'now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${dateTime.month}/${dateTime.day}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final snippet = entry.contentText.replaceAll(RegExp(r'\s+'), ' ').trim();

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  if (!entry.isRead) ...<Widget>[
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: colorScheme.secondary,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  Expanded(
                    child: Text(
                      entry.feedTitle ?? 'Feed',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.secondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    _relativeTime(entry.publishedAt),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                entry.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: entry.isRead ? FontWeight.w500 : FontWeight.w700,
                  color: entry.isRead
                      ? colorScheme.onSurface.withValues(alpha: 0.72)
                      : colorScheme.onSurface,
                  height: 1.3,
                ),
              ),
              if (snippet.isNotEmpty) ...<Widget>[
                const SizedBox(height: 5),
                Text(
                  snippet,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Expanded(
                    child: entry.tags.isNotEmpty
                        ? Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: entry.tags
                                .take(3)
                                .map(
                                  (tag) => GestureDetector(
                                    onTap: () => onTapTag(tag),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: colorScheme.surfaceContainerHigh,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        '#$tag',
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              color:
                                                  colorScheme.onSurfaceVariant,
                                            ),
                                      ),
                                    ),
                                  ),
                                )
                                .toList(growable: false),
                          )
                        : const SizedBox.shrink(),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: entry.isRead ? 'Mark unread' : 'Mark read',
                    onPressed: onToggleRead,
                    icon: Icon(
                      entry.isRead
                          ? Icons.mark_email_read_outlined
                          : Icons.mark_email_unread_outlined,
                      size: 19,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: entry.isStarred ? 'Unstar' : 'Star',
                    onPressed: onToggleStar,
                    icon: Icon(
                      entry.isStarred
                          ? Icons.star_rounded
                          : Icons.star_outline_rounded,
                      size: 20,
                      color: entry.isStarred
                          ? colorScheme.secondary
                          : colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScopeSelection {
  const _ScopeSelection({this.feedId, this.nicheId, this.category});

  final String? feedId;
  final String? nicheId;
  final String? category;
}

class _ScopeFilterSheet extends StatefulWidget {
  const _ScopeFilterSheet({required this.state});

  final ReaderState state;

  @override
  State<_ScopeFilterSheet> createState() => _ScopeFilterSheetState();
}

class _ScopeFilterSheetState extends State<_ScopeFilterSheet> {
  String? _feedId;
  String? _nicheId;
  String? _category;

  @override
  void initState() {
    super.initState();
    _feedId = widget.state.feedId;
    _nicheId = widget.state.nicheId;
    _category = widget.state.category;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final categories = widget.state.availableCategories;
    final niches = widget.state.niches;
    final subs = widget.state.subscriptions;
    final sharedFeeds = widget.state.sharedNicheFeeds;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.78,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Text(
                    'Filter scope',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => setState(() {
                      _feedId = null;
                      _nicheId = null;
                      _category = null;
                    }),
                    child: const Text('Reset'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: <Widget>[
                    if (niches.isNotEmpty) ...<Widget>[
                      Text('Niches', style: theme.textTheme.labelLarge),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: niches
                            .map(
                              (niche) => ChoiceChip(
                                label: Text(
                                  niche.isOwner
                                      ? niche.name
                                      : '${niche.name} (Shared)',
                                ),
                                selected: _nicheId == niche.id,
                                onSelected: (sel) => setState(
                                  () => _nicheId = sel ? niche.id : null,
                                ),
                              ),
                            )
                            .toList(growable: false),
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (categories.isNotEmpty) ...<Widget>[
                      Text('Categories', style: theme.textTheme.labelLarge),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: categories
                            .map(
                              (cat) => ChoiceChip(
                                label: Text(cat),
                                selected: _category == cat,
                                onSelected: (sel) => setState(
                                  () => _category = sel ? cat : null,
                                ),
                              ),
                            )
                            .toList(growable: false),
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (subs.isNotEmpty) ...<Widget>[
                      Text('Feeds', style: theme.textTheme.labelLarge),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: subs
                            .map(
                              (sub) => ChoiceChip(
                                label: Text(sub.displayTitle),
                                selected: _feedId == sub.feedId,
                                onSelected: (sel) => setState(
                                  () => _feedId = sel ? sub.feedId : null,
                                ),
                              ),
                            )
                            .toList(growable: false),
                      ),
                    ],
                    if (sharedFeeds.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 16),
                      Text(
                        'Shared niche feeds',
                        style: theme.textTheme.labelLarge,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: sharedFeeds
                            .map(
                              (feed) => ChoiceChip(
                                label: Text(feed.displayTitle),
                                selected: _feedId == feed.id,
                                onSelected: (sel) => setState(
                                  () => _feedId = sel ? feed.id : null,
                                ),
                              ),
                            )
                            .toList(growable: false),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(
                  _ScopeSelection(
                    feedId: _feedId,
                    nicheId: _nicheId,
                    category: _category,
                  ),
                ),
                child: const Text('Apply filters'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TagCloudSheet extends StatefulWidget {
  const _TagCloudSheet({
    required this.tags,
    required this.initialSelected,
  });

  final List<TagCountItem> tags;
  final List<String> initialSelected;

  @override
  State<_TagCloudSheet> createState() => _TagCloudSheetState();
}

class _TagCloudSheetState extends State<_TagCloudSheet> {
  final _filterController = TextEditingController();
  late final Set<String> _selected;

  @override
  void initState() {
    super.initState();
    _selected = widget.initialSelected.toSet();
  }

  @override
  void dispose() {
    _filterController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final query = _filterController.text.trim().toLowerCase();
    final filtered = query.isEmpty
        ? widget.tags
        : widget.tags
              .where((t) => t.tag.toLowerCase().contains(query))
              .toList(growable: false);

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.78,
        ),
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
              Row(
                children: <Widget>[
                  Text(
                    'Tag Cloud',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => setState(_selected.clear),
                    child: const Text('Clear'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _filterController,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  hintText: 'Filter tags…',
                  isDense: true,
                  prefixIcon: Icon(Icons.search_rounded, size: 18),
                ),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: filtered.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          'No matching tags found.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    : SingleChildScrollView(
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: filtered
                              .map(
                                (item) => FilterChip(
                                  label: Text('#${item.tag} (${item.count})'),
                                  selected: _selected.contains(item.tag),
                                  onSelected: (sel) => setState(() {
                                    if (sel) {
                                      _selected.add(item.tag);
                                    } else {
                                      _selected.remove(item.tag);
                                    }
                                  }),
                                ),
                              )
                              .toList(growable: false),
                        ),
                      ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () =>
                    Navigator.of(context).pop(_selected.toList()..sort()),
                child: Text(
                  _selected.isEmpty
                      ? 'Show all tags'
                      : 'Apply (${_selected.length})',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
