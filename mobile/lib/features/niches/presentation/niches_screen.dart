import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ulakrss/core/widgets/brand_logo.dart';
import 'package:ulakrss/features/niches/models/niche_models.dart';
import 'package:ulakrss/features/niches/presentation/niche_editor_sheet.dart';
import 'package:ulakrss/features/niches/presentation/niche_share_sheet.dart';
import 'package:ulakrss/features/niches/providers/niches_provider.dart';
import 'package:ulakrss/features/reader/providers/reader_provider.dart';
import 'package:ulakrss/features/shell/providers/shell_provider.dart';

/// Niches management screen: pending invites, owned CRUD/sharing, and
/// read-only shared niches with one-tap "Open in Reader".
class NichesScreen extends ConsumerWidget {
  const NichesScreen({super.key});

  void _showSnack(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openEditor(
    BuildContext context, {
    NicheDetail? existing,
  }) async {
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => NicheEditorSheet(existing: existing),
    );
  }

  Future<void> _openShare(BuildContext context, NicheDetail niche) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => NicheShareSheet(niche: niche),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    NicheDetail niche,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete niche?'),
        content: Text(
          'Delete "${niche.name}"? Any shared access for other users will be revoked.',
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
      await ref.read(nichesControllerProvider.notifier).deleteNiche(niche.id);
    }
  }

  void _openInReader(WidgetRef ref, String nicheId) {
    ref.read(readerControllerProvider.notifier).applyScope(nicheId: nicheId);
    ref.read(shellTabIndexProvider.notifier).setTab(1);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<NichesState>(nichesControllerProvider, (prev, next) {
      if (next.noticeMessage != null &&
          next.noticeMessage != prev?.noticeMessage) {
        _showSnack(context, next.noticeMessage!);
        ref.read(nichesControllerProvider.notifier).clearMessages();
      } else if (next.errorMessage != null &&
          next.errorMessage != prev?.errorMessage) {
        _showSnack(context, next.errorMessage!);
        ref.read(nichesControllerProvider.notifier).clearMessages();
      }
    });

    final state = ref.watch(nichesControllerProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: const Row(
          children: <Widget>[
            BrandLogo(height: 24, markOnly: true),
            SizedBox(width: 10),
            Text('Niches'),
          ],
        ),
        actions: <Widget>[
          IconButton(
            key: const Key('niches_create_button'),
            tooltip: 'New niche',
            onPressed: () => _openEditor(context),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(color: colorScheme.outline, height: 1),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () =>
            ref.read(nichesControllerProvider.notifier).loadNiches(),
        child: _buildBody(context, ref, state),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    WidgetRef ref,
    NichesState state,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final hasAny =
        state.owned.isNotEmpty ||
        state.sharedWithMe.isNotEmpty ||
        state.pendingInvites.isNotEmpty;

    if (state.isLoading && !hasAny) {
      return const Center(child: CircularProgressIndicator());
    }

    if (!hasAny) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: <Widget>[
          const SizedBox(height: 60),
          Icon(
            Icons.layers_outlined,
            size: 46,
            color: colorScheme.secondary,
          ),
          const SizedBox(height: 16),
          Text(
            'No Niches yet',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Group feeds, categories, and tags into reusable streams you can read or share.',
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
              label: const Text('Create Niche'),
            ),
          ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
      children: <Widget>[
        if (state.pendingInvites.isNotEmpty) ...<Widget>[
          _SectionHeading(
            title: 'Pending Invites',
            count: state.pendingInvites.length,
            highlighted: true,
          ),
          const SizedBox(height: 8),
          for (final invite in state.pendingInvites) ...<Widget>[
            _InviteCard(
              invite: invite,
              busy: state.isSaving,
              onAccept: () => ref
                  .read(nichesControllerProvider.notifier)
                  .respondToInvite(invite.shareId, accept: true),
              onDecline: () => ref
                  .read(nichesControllerProvider.notifier)
                  .respondToInvite(invite.shareId, accept: false),
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 8),
        ],
        if (state.owned.isNotEmpty) ...<Widget>[
          _SectionHeading(title: 'My Niches', count: state.owned.length),
          const SizedBox(height: 8),
          for (final niche in state.owned) ...<Widget>[
            _NicheCard(
              niche: niche,
              onOpenInReader: () => _openInReader(ref, niche.id),
              onShare: () => _openShare(context, niche),
              onEdit: () => _openEditor(context, existing: niche),
              onDelete: () => _confirmDelete(context, ref, niche),
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 8),
        ],
        if (state.sharedWithMe.isNotEmpty) ...<Widget>[
          _SectionHeading(
            title: 'Shared With Me',
            count: state.sharedWithMe.length,
          ),
          const SizedBox(height: 8),
          for (final niche in state.sharedWithMe) ...<Widget>[
            _NicheCard(
              niche: niche,
              onOpenInReader: () => _openInReader(ref, niche.id),
            ),
            const SizedBox(height: 10),
          ],
        ],
      ],
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({
    required this.title,
    required this.count,
    this.highlighted = false,
  });

  final String title;
  final int count;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Row(
      children: <Widget>[
        Text(
          title,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: highlighted
                ? colorScheme.secondary.withValues(alpha: 0.16)
                : colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            '$count',
            style: theme.textTheme.labelSmall?.copyWith(
              color: highlighted
                  ? colorScheme.secondary
                  : colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class _InviteCard extends StatelessWidget {
  const _InviteCard({
    required this.invite,
    required this.busy,
    required this.onAccept,
    required this.onDecline,
  });

  final NicheInviteItem invite;
  final bool busy;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colorScheme.secondary.withValues(alpha: 0.45)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(
                  Icons.mail_outline_rounded,
                  size: 18,
                  color: colorScheme.secondary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    invite.nicheName,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                _NichePill(
                  label:
                      '${invite.feedCount} ${invite.feedCount == 1 ? 'feed' : 'feeds'}',
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'From ${invite.ownerLabel}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            if (invite.nicheDescription != null &&
                invite.nicheDescription!.isNotEmpty) ...<Widget>[
              const SizedBox(height: 6),
              Text(
                invite.nicheDescription!,
                style: theme.textTheme.bodySmall?.copyWith(height: 1.35),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton(
                    key: ValueKey<String>('decline_invite_${invite.shareId}'),
                    onPressed: busy ? null : onDecline,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 40),
                    ),
                    child: const Text('Decline'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    key: ValueKey<String>('accept_invite_${invite.shareId}'),
                    onPressed: busy ? null : onAccept,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 40),
                    ),
                    child: const Text('Accept'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _NicheCard extends StatelessWidget {
  const _NicheCard({
    required this.niche,
    required this.onOpenInReader,
    this.onShare,
    this.onEdit,
    this.onDelete,
  });

  final NicheDetail niche;
  final VoidCallback onOpenInReader;
  final VoidCallback? onShare;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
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
                        niche.name,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: <Widget>[
                          _NichePill(
                            label:
                                '${niche.resolvedFeeds.length} ${niche.resolvedFeeds.length == 1 ? 'feed' : 'feeds'}',
                          ),
                          if (!niche.isOwner)
                            const _NichePill(
                              label: 'Read-only',
                              highlighted: true,
                            ),
                          for (final cat in niche.categories)
                            _NichePill(label: cat),
                          for (final tag in niche.tags)
                            _NichePill(label: '#$tag'),
                        ],
                      ),
                    ],
                  ),
                ),
                if (niche.isOwner)
                  PopupMenuButton<String>(
                    onSelected: (value) {
                      if (value == 'edit') {
                        onEdit?.call();
                      } else if (value == 'delete') {
                        onDelete?.call();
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
            if (!niche.isOwner) ...<Widget>[
              const SizedBox(height: 6),
              Text(
                'Shared by ${niche.ownerLabel}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (niche.description != null &&
                niche.description!.isNotEmpty) ...<Widget>[
              const SizedBox(height: 6),
              Text(
                niche.description!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  height: 1.35,
                ),
              ),
            ],
            if (niche.isOwner && niche.shares.isNotEmpty) ...<Widget>[
              const SizedBox(height: 6),
              Text(
                'Shared with ${niche.shares.length} ${niche.shares.length == 1 ? 'person' : 'people'}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  child: FilledButton.tonalIcon(
                    key: ValueKey<String>('open_niche_${niche.id}'),
                    onPressed: onOpenInReader,
                    icon: const Icon(Icons.menu_book_outlined, size: 18),
                    label: const Text('Open in Reader'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 40),
                    ),
                  ),
                ),
                if (niche.isOwner && onShare != null) ...<Widget>[
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    key: ValueKey<String>('share_niche_${niche.id}'),
                    onPressed: onShare,
                    icon: const Icon(Icons.share_outlined, size: 18),
                    label: const Text('Share'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(96, 40),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _NichePill extends StatelessWidget {
  const _NichePill({required this.label, this.highlighted = false});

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
