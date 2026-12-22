import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ulakrss/core/widgets/brand_logo.dart';
import 'package:ulakrss/features/chat/models/chat_models.dart';
import 'package:ulakrss/features/chat/presentation/chat_archives_screen.dart';
import 'package:ulakrss/features/chat/providers/chat_provider.dart';
import 'package:ulakrss/features/reader/presentation/article_reader_screen.dart';
import 'package:ulakrss/features/reader/providers/reader_provider.dart';

/// Interactive Agent Chat backed by `POST /api/v1/chat/stream` with timeframe,
/// feed, and tag scoping plus opt-in read-only archives.
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _inputController = TextEditingController();
  final _scrollController = ScrollController();

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _send() async {
    final text = _inputController.text.trim();
    if (text.isEmpty) return;
    _inputController.clear();
    await ref.read(chatControllerProvider.notifier).sendMessage(text);
    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _openScopeSheet(ChatState state) async {
    await ref.read(chatControllerProvider.notifier).loadAiConfigs();
    if (!mounted) return;
    final latestState = ref.read(chatControllerProvider);
    final result = await showModalBottomSheet<_ChatScopeSelection>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ChatScopeSheet(state: latestState),
    );
    if (result != null) {
      ref.read(chatControllerProvider.notifier).setScope(
        timeframeDays: result.timeframeDays,
        feedIds: result.feedIds,
        tags: result.tags,
        aiConfigId: result.aiConfigId,
      );
    }
  }

  Future<void> _archiveChat() async {
    await ref.read(chatControllerProvider.notifier).archiveCurrentChat();
  }

  void _openArchives() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const ChatArchivesScreen()),
    );
  }

  void _openSource(ChatSource src) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ArticleReaderScreen.byEntryId(
          entryId: src.entryId,
          fallbackTitle: src.title,
          fallbackUrl: src.url,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<ChatState>(chatControllerProvider, (prev, next) {
      if (next.noticeMessage != null &&
          next.noticeMessage != prev?.noticeMessage) {
        _showSnack(next.noticeMessage!);
        ref.read(chatControllerProvider.notifier).clearMessages();
      } else if (next.errorMessage != null &&
          next.errorMessage != prev?.errorMessage) {
        _showSnack(next.errorMessage!);
        ref.read(chatControllerProvider.notifier).clearMessages();
      }
      if (next.messages.length != prev?.messages.length ||
          (next.isStreaming && next.messages.isNotEmpty)) {
        _scrollToBottom();
      }
    });

    final state = ref.watch(chatControllerProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final hasMessages = state.messages.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: const Row(
          children: <Widget>[
            BrandLogo(height: 24, markOnly: true),
            SizedBox(width: 10),
            Text('Agent Chat'),
          ],
        ),
        actions: <Widget>[
          IconButton(
            key: const Key('chat_scope_button'),
            tooltip: 'Chat scope',
            onPressed: () => _openScopeSheet(state),
            icon: Badge(
              isLabelVisible:
                  state.scopedFeedIds.isNotEmpty ||
                  state.scopedTags.isNotEmpty ||
                  state.selectedAiConfig != null,
              backgroundColor: colorScheme.secondary,
              child: const Icon(Icons.tune_rounded),
            ),
          ),
          IconButton(
            key: const Key('chat_save_archive_button'),
            tooltip: 'Save read-only archive',
            onPressed: hasMessages && !state.isStreaming && !state.isSavingArchive
                ? _archiveChat
                : null,
            icon: const Icon(Icons.archive_outlined),
          ),
          IconButton(
            key: const Key('chat_archives_button'),
            tooltip: 'View chat archives',
            onPressed: _openArchives,
            icon: const Icon(Icons.history_rounded),
          ),
          if (hasMessages)
            IconButton(
              tooltip: 'Clear chat',
              onPressed: () =>
                  ref.read(chatControllerProvider.notifier).clearChat(),
              icon: const Icon(Icons.delete_sweep_outlined),
            ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(color: colorScheme.outline, height: 1),
        ),
      ),
      body: Column(
        children: <Widget>[
          // Active scope strip
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: colorScheme.outline)),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: <Widget>[
                  _ScopeBadge(label: '${state.timeframeDays}d window'),
                  if (state.selectedAiConfig != null) ...<Widget>[
                    const SizedBox(width: 6),
                    _ScopeBadge(
                      label:
                          '${state.selectedAiConfig!.provider}/${state.selectedAiConfig!.modelName}',
                      highlighted: true,
                    ),
                  ],
                  if (state.scopedFeedIds.isNotEmpty) ...<Widget>[
                    const SizedBox(width: 6),
                    _ScopeBadge(
                      label:
                          '${state.scopedFeedIds.length} ${state.scopedFeedIds.length == 1 ? 'feed' : 'feeds'}',
                      highlighted: true,
                    ),
                  ],
                  for (final tag in state.scopedTags) ...<Widget>[
                    const SizedBox(width: 6),
                    _ScopeBadge(label: '#$tag', highlighted: true),
                  ],
                ],
              ),
            ),
          ),
          // Messages list
          Expanded(
            child: !hasMessages
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 360),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: colorScheme.secondary.withValues(
                                  alpha: 0.12,
                                ),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.forum_outlined,
                                size: 30,
                                color: colorScheme.secondary,
                              ),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              'Ask your feeds anything',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Answers are grounded in your subscribed articles with inline clickable citations.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                : ListView.separated(
                    controller: _scrollController,
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
                    itemCount: state.messages.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final msg = state.messages[index];
                      return _ChatBubble(
                        message: msg,
                        onOpenSource: _openSource,
                      );
                    },
                  ),
          ),
          // Composer bar
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainer,
                border: Border(top: BorderSide(color: colorScheme.outline)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      key: const Key('chat_input_field'),
                      controller: _inputController,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: const InputDecoration(
                        hintText: 'Ask about recent articles…',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (state.isStreaming)
                    IconButton.filled(
                      tooltip: 'Stop generating',
                      onPressed: () => ref
                          .read(chatControllerProvider.notifier)
                          .stopStreaming(),
                      icon: const Icon(Icons.stop_rounded),
                    )
                  else
                    IconButton.filled(
                      key: const Key('chat_send_button'),
                      tooltip: 'Send',
                      onPressed: _send,
                      icon: const Icon(Icons.send_rounded, size: 20),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatBubble extends StatelessWidget {
  const _ChatBubble({required this.message, required this.onOpenSource});

  final ChatBubbleMessage message;
  final ValueChanged<ChatSource> onOpenSource;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Align(
      alignment: message.isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.86,
        ),
        child: Card(
          color: message.isError
              ? colorScheme.errorContainer.withValues(alpha: 0.45)
              : message.isUser
              ? colorScheme.secondary.withValues(alpha: 0.14)
              : null,
          shape: message.isError
              ? RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color: colorScheme.error.withValues(alpha: 0.45),
                  ),
                )
              : null,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (message.content.isEmpty && message.isStreaming)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          message.sources.isNotEmpty
                              ? 'Waiting for model… (${message.sources.length} sources)'
                              : 'Searching feeds…',
                        ),
                      ),
                    ],
                  )
                else if (message.isError)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Icon(
                        Icons.error_outline_rounded,
                        size: 16,
                        color: colorScheme.error,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: SelectableText(
                          message.content,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colorScheme.onSurface,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  )
                else
                  SelectableText(
                    message.content,
                    style: theme.textTheme.bodyMedium?.copyWith(height: 1.45),
                  ),
                if (message.sources.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: message.sources
                        .map(
                          (src) => ActionChip(
                            avatar: Icon(
                              Icons.article_outlined,
                              size: 14,
                              color: colorScheme.secondary,
                            ),
                            label: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 280),
                              child: Text(
                                src.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            onPressed: () => onOpenSource(src),
                          ),
                        )
                        .toList(growable: false),
                  ),
                ],
                if (message.modelUsed != null &&
                    message.modelUsed!.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 6),
                  Text(
                    message.modelUsed!,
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
    );
  }
}

class _ScopeBadge extends StatelessWidget {
  const _ScopeBadge({required this.label, this.highlighted = false});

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

class _ChatScopeSelection {
  const _ChatScopeSelection({
    required this.timeframeDays,
    required this.feedIds,
    required this.tags,
    this.aiConfigId,
  });

  final int timeframeDays;
  final List<String> feedIds;
  final List<String> tags;
  final String? aiConfigId;
}

class _ChatScopeSheet extends ConsumerStatefulWidget {
  const _ChatScopeSheet({required this.state});

  final ChatState state;

  @override
  ConsumerState<_ChatScopeSheet> createState() => _ChatScopeSheetState();
}

class _ChatScopeSheetState extends ConsumerState<_ChatScopeSheet> {
  late int _timeframeDays;
  late Set<String> _feedIds;
  String? _aiConfigId;
  late final TextEditingController _tagsController;

  @override
  void initState() {
    super.initState();
    _timeframeDays = widget.state.timeframeDays;
    _feedIds = Set<String>.from(widget.state.scopedFeedIds);
    _aiConfigId = widget.state.selectedAiConfigId;
    _tagsController = TextEditingController(
      text: widget.state.scopedTags.join(', '),
    );
  }

  @override
  void dispose() {
    _tagsController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final subs = ref.watch(readerControllerProvider).subscriptions;
    final aiConfigs = widget.state.availableAiConfigs;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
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
              Text(
                'Chat Scope',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 14),
              Text('Timeframe', style: theme.textTheme.labelLarge),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: const <int>[3, 7, 14, 30, 90]
                    .map(
                      (days) => ChoiceChip(
                        label: Text('${days}d'),
                        selected: _timeframeDays == days,
                        showCheckmark: false,
                        selectedColor: colorScheme.secondary.withValues(
                          alpha: 0.14,
                        ),
                        side: BorderSide(
                          color: _timeframeDays == days
                              ? colorScheme.secondary
                              : colorScheme.outline,
                        ),
                        onSelected: (_) =>
                            setState(() => _timeframeDays = days),
                      ),
                    )
                    .toList(growable: false),
              ),
              if (aiConfigs.isNotEmpty) ...<Widget>[
                const SizedBox(height: 14),
                Text('AI Provider', style: theme.textTheme.labelLarge),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: <Widget>[
                      ChoiceChip(
                        key: const Key('chat_provider_default_chip'),
                        label: const Text('Default (latest)'),
                        selected: _aiConfigId == null,
                        showCheckmark: false,
                        selectedColor: colorScheme.secondary.withValues(
                          alpha: 0.14,
                        ),
                        side: BorderSide(
                          color: _aiConfigId == null
                              ? colorScheme.secondary
                              : colorScheme.outline,
                        ),
                        onSelected: (_) => setState(() => _aiConfigId = null),
                      ),
                      for (final cfg in aiConfigs) ...<Widget>[
                        const SizedBox(width: 8),
                        ChoiceChip(
                          key: ValueKey<String>('chat_provider_${cfg.id}'),
                          label: Text('${cfg.provider}/${cfg.modelName}'),
                          selected: _aiConfigId == cfg.id,
                          showCheckmark: false,
                          selectedColor: colorScheme.secondary.withValues(
                            alpha: 0.14,
                          ),
                          side: BorderSide(
                            color: _aiConfigId == cfg.id
                                ? colorScheme.secondary
                                : colorScheme.outline,
                          ),
                          onSelected: (_) =>
                              setState(() => _aiConfigId = cfg.id),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              TextField(
                controller: _tagsController,
                decoration: const InputDecoration(
                  labelText: 'Tags (optional, comma-separated)',
                  hintText: 'ai, linux, rust',
                ),
              ),
              if (subs.isNotEmpty) ...<Widget>[
                const SizedBox(height: 14),
                Text('Feeds (optional)', style: theme.textTheme.labelLarge),
                const SizedBox(height: 8),
                Flexible(
                  child: SingleChildScrollView(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: subs
                          .map(
                            (sub) => FilterChip(
                              label: Text(sub.displayTitle),
                              selected: _feedIds.contains(sub.feedId),
                              onSelected: (sel) => setState(() {
                                if (sel) {
                                  _feedIds.add(sub.feedId);
                                } else {
                                  _feedIds.remove(sub.feedId);
                                }
                              }),
                            ),
                          )
                          .toList(growable: false),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () {
                  final tags = _tagsController.text
                      .split(',')
                      .map(
                        (t) => t
                            .trim()
                            .replaceFirst(RegExp(r'^#+'), '')
                            .toLowerCase(),
                      )
                      .where((t) => t.isNotEmpty)
                      .toSet()
                      .toList();
                  Navigator.of(context).pop(
                    _ChatScopeSelection(
                      timeframeDays: _timeframeDays,
                      feedIds: _feedIds.toList(),
                      tags: tags,
                      aiConfigId: _aiConfigId,
                    ),
                  );
                },
                child: const Text('Apply scope'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
