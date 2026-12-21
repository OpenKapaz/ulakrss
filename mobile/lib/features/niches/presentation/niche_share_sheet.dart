import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ulakrss/features/niches/models/niche_models.dart';
import 'package:ulakrss/features/niches/providers/niches_provider.dart';

/// Owner-only modal bottom sheet to invite users by email and revoke shares.
class NicheShareSheet extends ConsumerStatefulWidget {
  const NicheShareSheet({super.key, required this.niche});

  final NicheDetail niche;

  @override
  ConsumerState<NicheShareSheet> createState() => _NicheShareSheetState();
}

class _NicheShareSheetState extends ConsumerState<NicheShareSheet> {
  final _emailController = TextEditingController();

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _invite() async {
    final email = _emailController.text.trim();
    if (email.isEmpty) return;
    final ok = await ref
        .read(nichesControllerProvider.notifier)
        .shareNiche(widget.niche.id, email);
    if (ok && mounted) {
      _emailController.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final state = ref.watch(nichesControllerProvider);
    final currentNiche =
        state.owned.where((n) => n.id == widget.niche.id).firstOrNull ??
        widget.niche;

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
              Text(
                'Share "${currentNiche.name}"',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Invited users receive read-only access after accepting.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      key: const Key('niche_share_email_field'),
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        hintText: 'colleague@example.com',
                        prefixIcon: Icon(Icons.email_outlined, size: 19),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: 48,
                    child: FilledButton(
                      onPressed: state.isSaving ? null : _invite,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(84, 48),
                      ),
                      child: const Text('Invite'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text('Current shares', style: theme.textTheme.labelLarge),
              const SizedBox(height: 8),
              Flexible(
                child: currentNiche.shares.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Text(
                          'Not shared with anyone yet.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        itemCount: currentNiche.shares.length,
                        separatorBuilder: (_, _) => const Divider(),
                        itemBuilder: (context, index) {
                          final share = currentNiche.shares[index];
                          return ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.person_outline, size: 20),
                            title: Text(share.displayLabel),
                            subtitle: Text(
                              '${share.sharedWithEmail ?? ''} · ${share.status}'
                                  .trim(),
                            ),
                            trailing: IconButton(
                              tooltip: 'Revoke share',
                              icon: Icon(
                                Icons.person_remove_outlined,
                                size: 20,
                                color: colorScheme.error,
                              ),
                              onPressed: state.isSaving
                                  ? null
                                  : () => ref
                                        .read(nichesControllerProvider.notifier)
                                        .removeShare(currentNiche.id, share.id),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
