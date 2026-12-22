import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:ulakrss/core/network/api_client.dart';
import 'package:ulakrss/core/storage/offline_cache.dart';
import 'package:ulakrss/features/reader/models/reader_models.dart';
import 'package:ulakrss/features/reader/models/reader_typography.dart';
import 'package:ulakrss/features/reader/providers/reader_provider.dart';
import 'package:ulakrss/features/reader/providers/reader_typography_provider.dart';

/// Distraction-free mobile article reader rendering `nh3`-sanitized RSS HTML
/// with font scaling, read/star sync, external link opening, and PDF archive
/// trigger + download/share.
class ArticleReaderScreen extends ConsumerStatefulWidget {
  const ArticleReaderScreen({
    super.key,
    required this.entry,
  }) : entryId = null,
       fallbackTitle = null,
       fallbackUrl = null;

  /// Opens an article by its UUID (used when tapping citations in Smart Dashboards).
  const ArticleReaderScreen.byEntryId({
    super.key,
    required String this.entryId,
    this.fallbackTitle,
    this.fallbackUrl,
  }) : entry = null;

  final EntryItem? entry;
  final String? entryId;
  final String? fallbackTitle;
  final String? fallbackUrl;

  @override
  ConsumerState<ArticleReaderScreen> createState() =>
      _ArticleReaderScreenState();
}

class _ArticleReaderScreenState extends ConsumerState<ArticleReaderScreen> {
  EntryItem? _entry;
  bool _loadingEntry = false;
  String? _loadError;

  EntryArchiveItem? _archive;
  bool _loadingArchive = false;
  bool _downloadingArchive = false;
  bool _triggeringArchive = false;
  Timer? _archivePollTimer;

  @override
  void initState() {
    super.initState();
    if (widget.entry != null) {
      _entry = widget.entry;
      Future<void>.microtask(() {
        _markReadOnOpen(widget.entry!);
        _fetchArchiveStatus(widget.entry!.id);
      });
    } else if (widget.entryId != null) {
      _loadingEntry = true;
      Future<void>.microtask(() => _fetchEntryById(widget.entryId!));
    }
  }

  @override
  void dispose() {
    _archivePollTimer?.cancel();
    super.dispose();
  }

  Future<void> _fetchEntryById(String entryId) async {
    try {
      final fetched = await ref
          .read(readerRepositoryProvider)
          .getEntry(entryId);
      if (!mounted) return;
      setState(() {
        _entry = fetched;
        _loadingEntry = false;
      });
      _markReadOnOpen(fetched);
      await _fetchArchiveStatus(entryId);
    } on ApiException catch (err) {
      if (!mounted) return;
      if (err.isNetworkError) {
        final cached = await ref
            .read(offlineCacheStoreProvider)
            .readCachedEntry(entryId);
        if (!mounted) return;
        if (cached != null) {
          setState(() {
            _entry = cached;
            _loadingEntry = false;
          });
          _markReadOnOpen(cached);
          return;
        }
      }
      setState(() {
        _loadError = err.message;
        _loadingEntry = false;
      });
    }
  }

  void _markReadOnOpen(EntryItem item) {
    if (!item.isRead) {
      setState(() => _entry = item.copyWith(isRead: true));
      unawaited(
        ref.read(readerControllerProvider.notifier).toggleRead(
          item.id,
          value: true,
        ),
      );
    }
  }

  Future<void> _fetchArchiveStatus(String entryId) async {
    setState(() => _loadingArchive = true);
    try {
      final archive = await ref
          .read(readerRepositoryProvider)
          .getArchiveStatus(entryId);
      if (!mounted) return;
      setState(() {
        _archive = archive;
        _loadingArchive = false;
      });
      if (archive != null && archive.isActive) {
        _scheduleArchivePoll(entryId);
      }
    } on ApiException {
      if (!mounted) return;
      setState(() => _loadingArchive = false);
    }
  }

  void _scheduleArchivePoll(String entryId) {
    _archivePollTimer?.cancel();
    _archivePollTimer = Timer(const Duration(seconds: 3), () async {
      if (!mounted) return;
      try {
        final archive = await ref
            .read(readerRepositoryProvider)
            .getArchiveStatus(entryId);
        if (!mounted) return;
        setState(() => _archive = archive);
        if (archive != null && archive.isActive) {
          _scheduleArchivePoll(entryId);
        }
      } on ApiException {
        // Stop polling quietly on transient error.
      }
    });
  }

  Future<void> _triggerArchive() async {
    final entry = _entry;
    if (entry == null || _triggeringArchive) return;
    setState(() => _triggeringArchive = true);
    try {
      final archive = await ref
          .read(readerRepositoryProvider)
          .triggerArchive(entry.id);
      if (!mounted) return;
      setState(() {
        _archive = archive;
        _triggeringArchive = false;
      });
      if (archive.isActive) {
        _showSnack('PDF archive queued.');
        _scheduleArchivePoll(entry.id);
      } else if (archive.isCompleted) {
        _showSnack('PDF archive is ready to download.');
      }
    } on ApiException catch (err) {
      if (!mounted) return;
      setState(() => _triggeringArchive = false);
      _showSnack(err.message);
    }
  }

  Future<void> _downloadAndSharePdf() async {
    final entry = _entry;
    if (entry == null || _downloadingArchive) return;
    setState(() => _downloadingArchive = true);
    try {
      final file = await ref
          .read(readerRepositoryProvider)
          .downloadArchivePdf(entry.id);
      if (!mounted) return;
      setState(() => _downloadingArchive = false);
      await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[XFile(file.path, mimeType: 'application/pdf')],
          subject: entry.title,
        ),
      );
    } on ApiException catch (err) {
      if (!mounted) return;
      setState(() => _downloadingArchive = false);
      _showSnack(err.message);
    } on Object {
      if (!mounted) return;
      setState(() => _downloadingArchive = false);
      _showSnack('Could not open or share the downloaded PDF.');
    }
  }

  Future<void> _toggleRead() async {
    final entry = _entry;
    if (entry == null) return;
    final next = !entry.isRead;
    setState(() => _entry = entry.copyWith(isRead: next));
    await ref
        .read(readerControllerProvider.notifier)
        .toggleRead(entry.id, value: next);
  }

  Future<void> _toggleStar() async {
    final entry = _entry;
    if (entry == null) return;
    final next = !entry.isStarred;
    setState(() => _entry = entry.copyWith(isStarred: next));
    await ref
        .read(readerControllerProvider.notifier)
        .toggleStar(entry.id, value: next);
  }

  Future<void> _openUrl(String? rawUrl) async {
    if (rawUrl == null || rawUrl.trim().isEmpty) return;
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      return;
    }
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      _showSnack('Could not open link in browser.');
    }
  }

  Future<void> _openTypographySheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _TypographySheet(),
    );
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final entry = _entry;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Text(
          entry?.feedTitle ?? widget.fallbackTitle ?? 'Article',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: <Widget>[
          if (entry != null) ...<Widget>[
            IconButton(
              key: const Key('article_typography_button'),
              tooltip: 'Typography',
              onPressed: _openTypographySheet,
              icon: const Icon(Icons.text_fields_rounded, size: 20),
            ),
            IconButton(
              key: const Key('article_star_button'),
              tooltip: entry.isStarred ? 'Unstar' : 'Star',
              onPressed: _toggleStar,
              icon: Icon(
                entry.isStarred ? Icons.star_rounded : Icons.star_outline_rounded,
                color: entry.isStarred ? colorScheme.secondary : null,
              ),
            ),
            IconButton(
              key: const Key('article_read_button'),
              tooltip: entry.isRead ? 'Mark unread' : 'Mark read',
              onPressed: _toggleRead,
              icon: Icon(
                entry.isRead
                    ? Icons.mark_email_unread_outlined
                    : Icons.mark_email_read_outlined,
              ),
            ),
            if (entry.url != null && entry.url!.isNotEmpty)
              IconButton(
                tooltip: 'Open original',
                onPressed: () => _openUrl(entry.url),
                icon: const Icon(Icons.open_in_new_rounded, size: 20),
              ),
          ],
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(color: colorScheme.outline, height: 1),
        ),
      ),
      body: _buildBody(context, entry),
    );
  }

  Widget _buildBody(BuildContext context, EntryItem? entry) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    if (_loadingEntry) {
      return const Center(child: CircularProgressIndicator());
    }

    if (entry == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                Icons.article_outlined,
                size: 40,
                color: colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 12),
              Text(
                _loadError ?? 'Article not found.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              if (widget.fallbackUrl != null &&
                  widget.fallbackUrl!.isNotEmpty) ...<Widget>[
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () => _openUrl(widget.fallbackUrl),
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  label: const Text('Open source link'),
                ),
              ],
            ],
          ),
        ),
      );
    }

    final formattedDate = DateFormat('MMM d, y · HH:mm').format(
      entry.publishedAt.toLocal(),
    );
    final typography = ref.watch(readerTypographyProvider);
    final hasHtml = entry.contentHtml.trim().isNotEmpty;

    return SelectionArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 40),
        children: <Widget>[
          Text(
            entry.title,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
              height: 1.25,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              if (entry.feedTitle != null && entry.feedTitle!.isNotEmpty)
                Text(
                  entry.feedTitle!,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colorScheme.secondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              if (entry.author != null && entry.author!.isNotEmpty)
                Text(
                  'by ${entry.author}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              Text(
                formattedDate,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          if (entry.tags.isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: entry.tags
                  .map(
                    (tag) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainer,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: colorScheme.outline),
                      ),
                      child: Text(
                        '#$tag',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  )
                  .toList(growable: false),
            ),
          ],
          const SizedBox(height: 14),
          _buildArchiveBar(context),
          const SizedBox(height: 18),
          const Divider(),
          const SizedBox(height: 18),
          if (hasHtml)
            HtmlWidget(
              entry.contentHtml,
              textStyle: TextStyle(
                fontSize: typography.fontSize,
                height: typography.lineHeight,
                fontFamily: typography.fontFamily.fontFamilyName,
                color: colorScheme.onSurface.withValues(alpha: 0.92),
              ),
              onTapUrl: (url) async {
                await _openUrl(url);
                return true;
              },
              customStylesBuilder: (element) {
                final tag = element.localName;
                if (tag == 'a') {
                  return <String, String>{
                    'text-decoration': 'underline',
                  };
                }
                if (tag == 'blockquote') {
                  return <String, String>{
                    'border-left': '3px solid #71717A',
                    'padding-left': '12px',
                    'margin': '12px 0',
                    'font-style': 'italic',
                  };
                }
                if (tag == 'pre' || tag == 'code') {
                  return <String, String>{
                    'font-family': 'monospace',
                    'font-size':
                        '${(typography.fontSize - 2).clamp(11, 20)}px',
                  };
                }
                if (tag == 'img') {
                  return <String, String>{
                    'max-width': '100%',
                    'height': 'auto',
                  };
                }
                return null;
              },
            )
          else if (entry.contentText.trim().isNotEmpty)
            Text(
              entry.contentText,
              style: TextStyle(
                fontSize: typography.fontSize,
                height: typography.lineHeight,
                fontFamily: typography.fontFamily.fontFamilyName,
                color: colorScheme.onSurface.withValues(alpha: 0.92),
              ),
            )
          else
            Text(
              'No article body was provided in the feed.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
                fontStyle: FontStyle.italic,
              ),
            ),
          if (entry.url != null && entry.url!.isNotEmpty) ...<Widget>[
            const SizedBox(height: 28),
            OutlinedButton.icon(
              onPressed: () => _openUrl(entry.url),
              icon: const Icon(Icons.open_in_new_rounded, size: 18),
              label: const Text('Read full article on website'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildArchiveBar(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final archive = _archive;

    if (_loadingArchive) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainer,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: colorScheme.outline),
        ),
        child: Row(
          children: <Widget>[
            const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 10),
            Text(
              'Checking PDF archive…',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }

    if (archive != null && archive.isCompleted) {
      final kb = archive.fileSizeBytes != null
          ? '${(archive.fileSizeBytes! / 1024).toStringAsFixed(1)} KB'
          : 'PDF ready';
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainer,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: colorScheme.outline),
        ),
        child: Row(
          children: <Widget>[
            Icon(
              Icons.picture_as_pdf_outlined,
              size: 18,
              color: colorScheme.secondary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'PDF Archive ($kb)',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            TextButton.icon(
              key: const Key('download_pdf_button'),
              onPressed: _downloadingArchive ? null : _downloadAndSharePdf,
              icon: _downloadingArchive
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.download_rounded, size: 18),
              label: const Text('Download'),
            ),
          ],
        ),
      );
    }

    if (archive != null && archive.isActive) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainer,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: colorScheme.outline),
        ),
        child: Row(
          children: <Widget>[
            const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 10),
            Text(
              'PDF archive ${archive.status}…',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colorScheme.outline),
      ),
      child: Row(
        children: <Widget>[
          Icon(
            Icons.archive_outlined,
            size: 18,
            color: colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              archive?.isFailed == true
                  ? 'Previous PDF archive failed.'
                  : 'Save an offline PDF copy.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          TextButton(
            key: const Key('trigger_archive_button'),
            onPressed: _triggeringArchive ? null : _triggerArchive,
            child: _triggeringArchive
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(archive?.isFailed == true ? 'Retry PDF' : 'Archive PDF'),
          ),
        ],
      ),
    );
  }
}

class _TypographySheet extends ConsumerWidget {
  const _TypographySheet();

  static const List<({String label, double value})> _spacingPresets =
      <({String label, double value})>[
        (label: 'Compact', value: 1.35),
        (label: 'Normal', value: 1.62),
        (label: 'Relaxed', value: 1.88),
      ];

  double _nearestSpacing(double current) {
    var best = _spacingPresets.first.value;
    var bestDiff = (current - best).abs();
    for (final preset in _spacingPresets) {
      final diff = (current - preset.value).abs();
      if (diff < bestDiff) {
        best = preset.value;
        bestDiff = diff;
      }
    }
    return best;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final typography = ref.watch(readerTypographyProvider);
    final controller = ref.read(readerTypographyProvider.notifier);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'Typography',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton(
                  key: const Key('typography_reset_button'),
                  onPressed: controller.reset,
                  child: const Text('Reset'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Text('Text size', style: theme.textTheme.labelLarge),
                Text(
                  '${typography.fontSize.toStringAsFixed(1)} pt',
                  key: const Key('typography_font_size_label'),
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colorScheme.secondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            Row(
              children: <Widget>[
                IconButton(
                  key: const Key('typography_decrease_button'),
                  tooltip: 'Decrease text size',
                  onPressed: typography.fontSize <= ReaderTypography.minFontSize
                      ? null
                      : () => controller.adjustFontSize(-1.0),
                  icon: const Icon(Icons.text_decrease_rounded),
                ),
                Expanded(
                  child: Slider(
                    key: const Key('typography_size_slider'),
                    min: ReaderTypography.minFontSize,
                    max: ReaderTypography.maxFontSize,
                    divisions: 22,
                    value: typography.fontSize,
                    onChanged: controller.setFontSize,
                  ),
                ),
                IconButton(
                  key: const Key('typography_increase_button'),
                  tooltip: 'Increase text size',
                  onPressed: typography.fontSize >= ReaderTypography.maxFontSize
                      ? null
                      : () => controller.adjustFontSize(1.0),
                  icon: const Icon(Icons.text_increase_rounded),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text('Font', style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            SegmentedButton<ReaderFontFamily>(
              key: const Key('typography_font_family_segment'),
              segments: ReaderFontFamily.values
                  .map(
                    (family) => ButtonSegment<ReaderFontFamily>(
                      value: family,
                      label: Text(family.label),
                    ),
                  )
                  .toList(growable: false),
              selected: <ReaderFontFamily>{typography.fontFamily},
              onSelectionChanged: (selection) =>
                  controller.setFontFamily(selection.first),
            ),
            const SizedBox(height: 14),
            Text('Line spacing', style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            SegmentedButton<double>(
              key: const Key('typography_spacing_segment'),
              segments: _spacingPresets
                  .map(
                    (preset) => ButtonSegment<double>(
                      value: preset.value,
                      label: Text(preset.label),
                    ),
                  )
                  .toList(growable: false),
              selected: <double>{_nearestSpacing(typography.lineHeight)},
              onSelectionChanged: (selection) =>
                  controller.setLineHeight(selection.first),
            ),
          ],
        ),
      ),
    );
  }
}
