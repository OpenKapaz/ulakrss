import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ulakrss/core/network/api_client.dart';
import 'package:ulakrss/features/auth/providers/auth_provider.dart';
import 'package:ulakrss/features/settings/data/settings_repository.dart';
import 'package:ulakrss/features/settings/models/settings_models.dart';

/// Manages BYOK AI provider configurations and auto-tagging settings.
/// Displays a read-only governance summary when `user.aiManagedByAdmin` is true.
class AiSettingsScreen extends ConsumerStatefulWidget {
  const AiSettingsScreen({super.key});

  @override
  ConsumerState<AiSettingsScreen> createState() => _AiSettingsScreenState();
}

class _AiSettingsScreenState extends ConsumerState<AiSettingsScreen> {
  List<AiConfigItem> _configs = const <AiConfigItem>[];
  UserTaggingSettings? _tagging;
  bool _loading = true;
  bool _busy = false;
  final Map<String, String> _testResults = <String, String>{};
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
    final user = ref.read(authControllerProvider).user;
    if (user?.aiManagedByAdmin == true) {
      if (mounted) {
        setState(() => _loading = false);
      }
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = ref.read(settingsRepositoryProvider);
      final results = await Future.wait<Object>(<Future<Object>>[
        repo.listAiConfigs(),
        repo.getTaggingSettings(),
      ]);
      if (!mounted) return;
      setState(() {
        _configs = results[0] as List<AiConfigItem>;
        _tagging = results[1] as UserTaggingSettings;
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

  Future<void> _openEditor({AiConfigItem? existing}) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _AiConfigEditorSheet(existing: existing),
    );
    if (saved == true) {
      await _load();
    }
  }

  Future<void> _testConfig(AiConfigItem cfg) async {
    setState(() => _testResults[cfg.id] = 'Testing…');
    try {
      final res = await ref
          .read(settingsRepositoryProvider)
          .testAiConfig(cfg.id);
      if (!mounted) return;
      setState(() {
        _testResults[cfg.id] = res.ok
            ? 'Connected (${res.latencyMs}ms)'
            : 'Failed: ${res.error ?? 'Unknown error'}';
      });
    } on ApiException catch (err) {
      if (!mounted) return;
      setState(() => _testResults[cfg.id] = 'Failed: ${err.message}');
    }
  }

  Future<void> _deleteConfig(AiConfigItem cfg) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete AI provider?'),
        content: Text('Delete ${cfg.provider}/${cfg.modelName}?'),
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
    if (ok != true) return;
    try {
      await ref.read(settingsRepositoryProvider).deleteAiConfig(cfg.id);
      _showSnack('Provider removed.');
      await _load();
    } on ApiException catch (err) {
      _showSnack(err.message);
    }
  }

  Future<void> _updateTaggingMethod(String method) async {
    setState(() => _busy = true);
    try {
      final updated = await ref
          .read(settingsRepositoryProvider)
          .updateTaggingSettings(taggingMethod: method);
      if (!mounted) return;
      setState(() {
        _tagging = updated;
        _busy = false;
      });
      _showSnack('Auto-tagging updated.');
    } on ApiException catch (err) {
      if (!mounted) return;
      setState(() => _busy = false);
      _showSnack(err.message);
    }
  }

  Future<void> _retagRecent() async {
    setState(() => _busy = true);
    try {
      final count = await ref.read(settingsRepositoryProvider).retagRecent();
      if (!mounted) return;
      setState(() => _busy = false);
      _showSnack('Re-tagged $count recent entries.');
    } on ApiException catch (err) {
      if (!mounted) return;
      setState(() => _busy = false);
      _showSnack(err.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authControllerProvider).user;
    final managed = user?.aiManagedByAdmin == true;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('AI Providers & Tagging'),
        actions: <Widget>[
          if (!managed)
            IconButton(
              key: const Key('ai_config_add_button'),
              tooltip: 'Add AI provider',
              onPressed: () => _openEditor(),
              icon: const Icon(Icons.add_rounded),
            ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(color: colorScheme.outline, height: 1),
        ),
      ),
      body: managed
          ? ListView(
              padding: const EdgeInsets.all(16),
              children: <Widget>[
                Card(
                  key: const Key('ai_managed_card'),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Icon(
                              Icons.shield_outlined,
                              color: colorScheme.secondary,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Managed by Administrator',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Your AI model and auto-tagging settings are configured centrally by your server administrator (read-only).',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 14),
                        const Divider(),
                        const SizedBox(height: 12),
                        if (user?.aiGroupName != null &&
                            user!.aiGroupName!.isNotEmpty)
                          _GovRow(label: 'AI Group', value: user.aiGroupName!),
                        _GovRow(
                          label: 'Effective AI',
                          value: user?.effectiveAiLabel ?? 'Server default',
                        ),
                        _GovRow(
                          label: 'Tagging',
                          value: user?.effectiveTaggingMethod ?? 'yake',
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            )
          : _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(14),
                children: <Widget>[
                  if (_error != null) ...<Widget>[
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(
                          _error!,
                          style: TextStyle(color: colorScheme.error),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Text(
                    'BYOK Providers',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (_configs.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          children: <Widget>[
                            Icon(
                              Icons.auto_awesome_outlined,
                              size: 32,
                              color: colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(height: 8),
                            const Text('No AI providers configured yet.'),
                            const SizedBox(height: 12),
                            FilledButton.icon(
                              onPressed: () => _openEditor(),
                              icon: const Icon(Icons.add_rounded, size: 18),
                              label: const Text('Add Provider'),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    for (final cfg in _configs) ...<Widget>[
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: <Widget>[
                                        Row(
                                          children: <Widget>[
                                            Flexible(
                                              child: Text(
                                                cfg.displayLabel,
                                                style: theme
                                                    .textTheme
                                                    .titleSmall
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            if (cfg.isDefault) ...<Widget>[
                                              const SizedBox(width: 6),
                                              Chip(
                                                label: const Text('Default'),
                                                visualDensity:
                                                    VisualDensity.compact,
                                                padding: EdgeInsets.zero,
                                                labelStyle: theme
                                                    .textTheme
                                                    .labelSmall,
                                              ),
                                            ],
                                          ],
                                        ),
                                        if (cfg.name != null &&
                                            cfg.name!.trim().isNotEmpty) ...<
                                          Widget
                                        >[
                                          const SizedBox(height: 2),
                                          Text(
                                            '${cfg.provider}/${cfg.modelName}',
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color: colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                          ),
                                        ],
                                        const SizedBox(height: 2),
                                        Text(
                                          cfg.hasApiKey
                                              ? 'API key stored (encrypted)'
                                              : (cfg.baseUrl ?? 'No API key'),
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  PopupMenuButton<String>(
                                    onSelected: (val) {
                                      if (val == 'edit') {
                                        _openEditor(existing: cfg);
                                      } else if (val == 'delete') {
                                        _deleteConfig(cfg);
                                      }
                                    },
                                    itemBuilder: (_) =>
                                        const <PopupMenuEntry<String>>[
                                          PopupMenuItem<String>(
                                            value: 'edit',
                                            child: Text('Edit'),
                                          ),
                                          PopupMenuItem<String>(
                                            value: 'delete',
                                            child: Text('Delete'),
                                          ),
                                        ],
                                  ),
                                ],
                              ),
                              if (_testResults[cfg.id] != null) ...<Widget>[
                                const SizedBox(height: 8),
                                Text(
                                  _testResults[cfg.id]!,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: _testResults[cfg.id]!
                                            .startsWith('Connected')
                                        ? Colors.green
                                        : (_testResults[cfg.id]! == 'Testing…'
                                              ? colorScheme.onSurfaceVariant
                                              : colorScheme.error),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 8),
                              OutlinedButton.icon(
                                onPressed: () => _testConfig(cfg),
                                icon: const Icon(
                                  Icons.wifi_tethering_rounded,
                                  size: 18,
                                ),
                                label: const Text('Test connection'),
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 38),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                  if (_tagging != null) ...<Widget>[
                    const SizedBox(height: 12),
                    Text(
                      'Auto-Tagging',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'Effective method: ${_tagging!.effectiveMethod}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
                              child: SegmentedButton<String>(
                                showSelectedIcon: false,
                                segments: const <ButtonSegment<String>>[
                                  ButtonSegment<String>(
                                    value: 'default',
                                    label: Text('Default'),
                                  ),
                                  ButtonSegment<String>(
                                    value: 'yake',
                                    label: Text('YAKE'),
                                  ),
                                  ButtonSegment<String>(
                                    value: 'ai',
                                    label: Text('AI'),
                                  ),
                                  ButtonSegment<String>(
                                    value: 'both',
                                    label: Text('Both'),
                                  ),
                                ],
                                selected: <String>{
                                  const <String>{
                                    'default',
                                    'yake',
                                    'ai',
                                    'both',
                                  }.contains(_tagging!.taggingMethod)
                                      ? _tagging!.taggingMethod
                                      : 'default',
                                },
                                onSelectionChanged: _busy
                                    ? null
                                    : (sel) => _updateTaggingMethod(sel.first),
                              ),
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              onPressed: _busy ? null : _retagRecent,
                              icon: const Icon(Icons.label_outline, size: 18),
                              label: const Text('Retag recent entries'),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(double.infinity, 40),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
    );
  }
}

class _GovRow extends StatelessWidget {
  const _GovRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 96,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AiConfigEditorSheet extends ConsumerStatefulWidget {
  const _AiConfigEditorSheet({this.existing});

  final AiConfigItem? existing;

  @override
  ConsumerState<_AiConfigEditorSheet> createState() =>
      _AiConfigEditorSheetState();
}

class _AiConfigEditorSheetState extends ConsumerState<_AiConfigEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _providerController;
  late final TextEditingController _modelController;
  late final TextEditingController _baseUrlController;
  final _apiKeyController = TextEditingController();
  bool _saving = false;
  bool _obscure = true;
  bool _clearApiKey = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.existing?.name ?? '');
    _providerController = TextEditingController(
      text: widget.existing?.provider ?? 'openai',
    );
    _modelController = TextEditingController(
      text: widget.existing?.modelName ?? '',
    );
    _baseUrlController = TextEditingController(
      text: widget.existing?.baseUrl ?? '',
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _providerController.dispose();
    _modelController.dispose();
    _baseUrlController.dispose();
    _apiKeyController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final repo = ref.read(settingsRepositoryProvider);
      if (widget.existing == null) {
        await repo.createAiConfig(
          name: _nameController.text,
          provider: _providerController.text,
          modelName: _modelController.text,
          baseUrl: _baseUrlController.text,
          apiKey: _apiKeyController.text,
        );
      } else {
        await repo.updateAiConfig(
          widget.existing!.id,
          name: _nameController.text,
          provider: _providerController.text,
          modelName: _modelController.text,
          baseUrl: _baseUrlController.text,
          apiKey: _clearApiKey ? null : _apiKeyController.text,
          clearApiKey: _clearApiKey,
        );
      }
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } on ApiException catch (err) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = err.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 20,
        ),
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  widget.existing == null
                      ? 'Add AI Provider'
                      : 'Edit AI Provider',
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _nameController,
                  decoration: const InputDecoration(
                    labelText: 'Agent label (optional)',
                    hintText: 'Fast Local Qwen',
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _providerController,
                  decoration: const InputDecoration(
                    labelText: 'Provider',
                    hintText: 'openai, anthropic, gemini, ollama',
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Provider is required.'
                      : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _modelController,
                  decoration: const InputDecoration(
                    labelText: 'Model name',
                    hintText: 'gpt-4o-mini',
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Model name is required.'
                      : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _baseUrlController,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'Base URL (optional)',
                    hintText: 'https://api.example.com/v1',
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _apiKeyController,
                  enabled: !_clearApiKey,
                  obscureText: _obscure,
                  decoration: InputDecoration(
                    labelText: widget.existing == null
                        ? 'API key (optional for local)'
                        : 'New API key (leave blank to keep)',
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscure
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 20,
                      ),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ),
                ),
                if (widget.existing?.hasApiKey == true) ...<Widget>[
                  const SizedBox(height: 6),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Remove stored API key'),
                    value: _clearApiKey,
                    onChanged: (value) {
                      setState(() {
                        _clearApiKey = value;
                        if (value) _apiKeyController.clear();
                      });
                    },
                  ),
                ],
                if (_error != null) ...<Widget>[
                  const SizedBox(height: 10),
                  Text(
                    _error!,
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: Text(
                    widget.existing == null ? 'Save provider' : 'Update',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
