import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:ulakrss/core/config/app_constants.dart';
import 'package:ulakrss/core/platform/share_intent_service.dart';
import 'package:ulakrss/core/storage/token_storage.dart';
import 'package:ulakrss/core/theme/theme_provider.dart';
import 'package:ulakrss/core/widgets/brand_logo.dart';
import 'package:ulakrss/features/auth/models/health_status.dart';
import 'package:ulakrss/features/auth/providers/auth_provider.dart';
import 'package:ulakrss/features/chat/presentation/chat_screen.dart';
import 'package:ulakrss/features/dashboards/presentation/dashboards_screen.dart';
import 'package:ulakrss/features/feeds/presentation/feeds_screen.dart';
import 'package:ulakrss/features/niches/presentation/niches_screen.dart';
import 'package:ulakrss/features/niches/providers/niches_provider.dart';
import 'package:ulakrss/features/queue/presentation/queue_screen.dart';
import 'package:ulakrss/features/reader/presentation/reader_screen.dart';
import 'package:ulakrss/features/settings/presentation/ai_settings_screen.dart';
import 'package:ulakrss/features/settings/presentation/api_tokens_screen.dart';
import 'package:ulakrss/features/shell/providers/shell_provider.dart';

/// Main bottom-navigation shell defaulting to Smart Dashboards (index 0).
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  static const List<Widget> _pages = <Widget>[
    DashboardsScreen(),
    ReaderScreen(),
    NichesScreen(),
    ChatScreen(),
    _SettingsScaffold(),
  ];

  StreamSubscription<String>? _shareSub;
  bool _isShareSheetOpen = false;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_initShareReceiver);
  }

  Future<void> _initShareReceiver() async {
    final shareService = ref.read(shareIntentServiceProvider);
    _shareSub = shareService.sharedUrls.listen((url) {
      unawaited(_openSharedFeedSheet(url));
    });
    final initialUrl = await shareService.consumeInitialSharedUrl();
    if (initialUrl != null && mounted) {
      await _openSharedFeedSheet(initialUrl);
    }
  }

  Future<void> _openSharedFeedSheet(String url) async {
    if (!mounted || _isShareSheetOpen) return;
    _isShareSheetOpen = true;
    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => AddFeedSheet(initialUrl: url, autoDiscover: true),
      );
    } finally {
      _isShareSheetOpen = false;
    }
  }

  @override
  void dispose() {
    _shareSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final selectedIndex = ref.watch(shellTabIndexProvider);
    final pendingInvites = ref.watch(
      nichesControllerProvider.select((s) => s.pendingInvites.length),
    );
    final hasVersionMismatch = ref.watch(
      authControllerProvider.select((s) => s.hasVersionMismatch),
    );
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: IndexedStack(index: selectedIndex, children: _pages),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: colorScheme.outline)),
        ),
        child: NavigationBar(
          selectedIndex: selectedIndex,
          onDestinationSelected: (index) {
            ref.read(shellTabIndexProvider.notifier).setTab(index);
            if (index == 4) {
              unawaited(
                ref.read(authControllerProvider.notifier).refreshServerHealth(),
              );
            }
          },
          destinations: <NavigationDestination>[
            const NavigationDestination(
              icon: Icon(Icons.dashboard_outlined),
              selectedIcon: Icon(Icons.dashboard),
              label: 'Dashboards',
            ),
            const NavigationDestination(
              icon: Icon(Icons.menu_book_outlined),
              selectedIcon: Icon(Icons.menu_book),
              label: 'Reader',
            ),
            NavigationDestination(
              icon: Badge(
                isLabelVisible: pendingInvites > 0,
                backgroundColor: colorScheme.secondary,
                label: Text('$pendingInvites'),
                child: const Icon(Icons.layers_outlined),
              ),
              selectedIcon: Badge(
                isLabelVisible: pendingInvites > 0,
                backgroundColor: colorScheme.secondary,
                label: Text('$pendingInvites'),
                child: const Icon(Icons.layers),
              ),
              label: 'Niches',
            ),
            const NavigationDestination(
              icon: Icon(Icons.forum_outlined),
              selectedIcon: Icon(Icons.forum),
              label: 'Chat',
            ),
            NavigationDestination(
              icon: Badge(
                key: const Key('settings_version_badge'),
                isLabelVisible: hasVersionMismatch,
                backgroundColor: colorScheme.secondary,
                child: const Icon(Icons.settings_outlined),
              ),
              selectedIcon: Badge(
                key: const Key('settings_version_badge_selected'),
                isLabelVisible: hasVersionMismatch,
                backgroundColor: colorScheme.secondary,
                child: const Icon(Icons.settings),
              ),
              label: 'Settings',
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsScaffold extends ConsumerWidget {
  const _SettingsScaffold();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authControllerProvider);
    final themeMode = ref.watch(themeModeProvider);
    final user = authState.user;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final authLabel = switch (authState.authMode) {
      AuthMode.oidc => 'SSO (OIDC)',
      AuthMode.pat => 'Personal Access Token',
      null => 'Unknown',
    };

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: const Row(
          children: <Widget>[
            BrandLogo(height: 24, markOnly: true),
            SizedBox(width: 10),
            Text('Settings'),
          ],
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(color: colorScheme.outline, height: 1),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () =>
            ref.read(authControllerProvider.notifier).refreshServerHealth(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            if (authState.hasVersionMismatch &&
                authState.serverHealth != null) ...<Widget>[
              Card(
                key: const Key('version_mismatch_banner'),
                color: colorScheme.primaryContainer,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: colorScheme.secondary),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Icon(
                            Icons.system_update_alt_rounded,
                            color: colorScheme.secondary,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'App version mismatch',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: colorScheme.onPrimaryContainer,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'This app (v${AppConstants.appVersion}) does not match '
                        'your server '
                        '(v${normalizeAppVersion(authState.serverHealth!.version)}). '
                        'Please update the app to avoid compatibility issues.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        key: const Key('version_mismatch_update_button'),
                        style: FilledButton.styleFrom(
                          backgroundColor: colorScheme.secondary,
                          foregroundColor: colorScheme.onSecondary,
                        ),
                        onPressed: () async {
                          final uri = Uri.parse(AppConstants.releasesUrl);
                          final launched = await launchUrl(
                            uri,
                            mode: LaunchMode.externalApplication,
                          );
                          if (!launched && context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Could not open the releases page.',
                                ),
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.open_in_new_rounded, size: 18),
                        label: const Text('Download update'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
            Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      CircleAvatar(
                        backgroundColor: colorScheme.secondary.withValues(
                          alpha: 0.15,
                        ),
                        foregroundColor: colorScheme.secondary,
                        child: const Icon(Icons.person_outline),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              user?.displayLabel ?? 'Signed in',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (user?.email != null &&
                                user!.email!.isNotEmpty) ...<Widget>[
                              const SizedBox(height: 2),
                              Text(
                                user.email!,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      Chip(label: Text(user?.role ?? 'user')),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Divider(),
                  const SizedBox(height: 12),
                  _InfoRow(label: 'Server', value: authState.serverUrl ?? '-'),
                  if (authState.serverHealth != null) ...<Widget>[
                    const SizedBox(height: 8),
                    _InfoRow(
                      label: 'Server version',
                      value:
                          'v${normalizeAppVersion(authState.serverHealth!.version)}',
                    ),
                  ],
                  const SizedBox(height: 8),
                  _InfoRow(label: 'Auth method', value: authLabel),
                  if (user != null) ...<Widget>[
                    const SizedBox(height: 8),
                    _InfoRow(
                      label: 'AI mode',
                      value: user.aiManagedByAdmin
                          ? (user.effectiveAiLabel ?? 'Managed by admin')
                          : 'Personal (BYOK)',
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Appearance',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<ThemeMode>(
                      key: const Key('theme_segmented_button'),
                      segments: const <ButtonSegment<ThemeMode>>[
                        ButtonSegment<ThemeMode>(
                          value: ThemeMode.system,
                          icon: Icon(Icons.brightness_auto_outlined, size: 18),
                          label: Text('System'),
                        ),
                        ButtonSegment<ThemeMode>(
                          value: ThemeMode.light,
                          icon: Icon(Icons.light_mode_outlined, size: 18),
                          label: Text('Light'),
                        ),
                        ButtonSegment<ThemeMode>(
                          value: ThemeMode.dark,
                          icon: Icon(Icons.dark_mode_outlined, size: 18),
                          label: Text('Dark'),
                        ),
                      ],
                      selected: <ThemeMode>{themeMode},
                      onSelectionChanged: (selection) {
                        ref
                            .read(themeModeProvider.notifier)
                            .setThemeMode(selection.first);
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Column(
              children: <Widget>[
                ListTile(
                  key: const Key('settings_feeds_tile'),
                  leading: const Icon(Icons.rss_feed_outlined),
                  title: const Text('Feeds & OPML'),
                  subtitle: const Text('Subscribe, discover, import/export'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const FeedsScreen(),
                    ),
                  ),
                ),
                const Divider(),
                ListTile(
                  key: const Key('settings_queue_tile'),
                  leading: const Icon(Icons.checklist_outlined),
                  title: const Text('Action Queue'),
                  subtitle: const Text('Monitor and cancel background jobs'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const QueueScreen(),
                    ),
                  ),
                ),
                const Divider(),
                ListTile(
                  key: const Key('settings_ai_tile'),
                  leading: const Icon(Icons.auto_awesome_outlined),
                  title: const Text('AI Providers & Tagging'),
                  subtitle: Text(
                    user?.aiManagedByAdmin == true
                        ? 'Managed by administrator'
                        : 'BYOK providers and auto-tagging',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const AiSettingsScreen(),
                    ),
                  ),
                ),
                const Divider(),
                ListTile(
                  key: const Key('settings_tokens_tile'),
                  leading: const Icon(Icons.key_outlined),
                  title: const Text('API Tokens'),
                  subtitle: const Text('Create and revoke Personal Access Tokens'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ApiTokensScreen(),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            key: const Key('sign_out_button'),
            onPressed: () =>
                ref.read(authControllerProvider.notifier).signOut(),
            icon: Icon(Icons.logout_rounded, color: colorScheme.error),
            label: Text(
              'Sign out',
              style: TextStyle(color: colorScheme.error),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            '${AppConstants.appName} Mobile v${AppConstants.appVersion}',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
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
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}
