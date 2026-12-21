import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ulakrss/core/network/api_client.dart';
import 'package:ulakrss/features/settings/data/settings_repository.dart';
import 'package:ulakrss/features/settings/models/settings_models.dart';

/// Lists, creates (with one-time copy dialog), and revokes Personal Access Tokens.
class ApiTokensScreen extends ConsumerStatefulWidget {
  const ApiTokensScreen({super.key});

  @override
  ConsumerState<ApiTokensScreen> createState() => _ApiTokensScreenState();
}

class _ApiTokensScreenState extends ConsumerState<ApiTokensScreen> {
  List<ApiTokenItem> _tokens = const <ApiTokenItem>[];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_load);
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await ref.read(settingsRepositoryProvider).listTokens();
      if (!mounted) return;
      setState(() {
        _tokens = list;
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

  Future<void> _openCreateDialog() async {
    final nameController = TextEditingController();
    final daysController = TextEditingController();
    final scopes = <String>{'feeds:read', 'feeds:write', 'ai:read', 'ai:write', 'mcp'};
    final allScopes = const <String>[
      'feeds:read',
      'feeds:write',
      'ai:read',
      'ai:write',
      'mcp',
    ];

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('New API Token'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(
                    labelText: 'Token name',
                    hintText: 'Mobile / CLI',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: daysController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Expires in days (optional)',
                    hintText: '90',
                  ),
                ),
                const SizedBox(height: 12),
                const Text('Scopes'),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: allScopes
                      .map(
                        (s) => FilterChip(
                          label: Text(s),
                          selected: scopes.contains(s),
                          onSelected: (sel) => setDialogState(() {
                            if (sel) {
                              scopes.add(s);
                            } else {
                              scopes.remove(s);
                            }
                          }),
                        ),
                      )
                      .toList(growable: false),
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );

    final name = nameController.text.trim();
    final expires = int.tryParse(daysController.text.trim());
    nameController.dispose();
    daysController.dispose();

    if (confirmed != true || name.isEmpty || scopes.isEmpty) return;

    try {
      final created = await ref.read(settingsRepositoryProvider).createToken(
        name: name,
        scopes: scopes.toList(),
        expiresInDays: (expires != null && expires > 0) ? expires : null,
      );
      if (!mounted) return;
      await _showCreatedTokenDialog(created);
      await _load();
    } on ApiException catch (err) {
      _showSnack(err.message);
    }
  }

  Future<void> _showCreatedTokenDialog(ApiTokenCreated created) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Copy your new token'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const Text(
              'This token will only be shown once. Store it securely.',
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(8),
              ),
              child: SelectableText(
                created.token,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5),
              ),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: created.token));
              _showSnack('Token copied to clipboard.');
            },
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: const Text('Copy'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmRevoke(ApiTokenItem tok) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Revoke token?'),
        content: Text('Revoke "${tok.name}" immediately?'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Revoke'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(settingsRepositoryProvider).deleteToken(tok.id);
      _showSnack('Token revoked.');
      await _load();
    } on ApiException catch (err) {
      _showSnack(err.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('API Tokens'),
        actions: <Widget>[
          IconButton(
            key: const Key('tokens_create_button'),
            tooltip: 'Create token',
            onPressed: _openCreateDialog,
            icon: const Icon(Icons.add_rounded),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(color: colorScheme.outline, height: 1),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? ListView(
                padding: const EdgeInsets.all(24),
                children: <Widget>[
                  Text(_error!, style: TextStyle(color: colorScheme.error)),
                ],
              )
            : _tokens.isEmpty
            ? ListView(
                padding: const EdgeInsets.all(24),
                children: <Widget>[
                  const SizedBox(height: 60),
                  Icon(
                    Icons.key_outlined,
                    size: 42,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'No Personal Access Tokens',
                    textAlign: TextAlign.center,
                  ),
                ],
              )
            : ListView.separated(
                padding: const EdgeInsets.all(14),
                itemCount: _tokens.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final tok = _tokens[index];
                  final created = DateFormat(
                    'MMM d, y',
                  ).format(tok.createdAt.toLocal());
                  return Card(
                    child: ListTile(
                      contentPadding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
                      leading: Icon(
                        Icons.key_rounded,
                        color: colorScheme.secondary,
                        size: 20,
                      ),
                      title: Text(
                        tok.name,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Created $created${tok.lastUsedAt != null ? ' · Used ${DateFormat('MMM d').format(tok.lastUsedAt!.toLocal())}' : ''}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          if (tok.scopes.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 4),
                            Wrap(
                              spacing: 4,
                              runSpacing: 4,
                              children: tok.scopes
                                  .map(
                                    (s) => Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 1,
                                      ),
                                      decoration: BoxDecoration(
                                        color: colorScheme.surfaceContainerHigh,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        s,
                                        style: theme.textTheme.labelSmall,
                                      ),
                                    ),
                                  )
                                  .toList(growable: false),
                            ),
                          ],
                        ],
                      ),
                      trailing: IconButton(
                        tooltip: 'Revoke token',
                        icon: Icon(
                          Icons.delete_outline,
                          color: colorScheme.error,
                          size: 20,
                        ),
                        onPressed: () => _confirmRevoke(tok),
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}
