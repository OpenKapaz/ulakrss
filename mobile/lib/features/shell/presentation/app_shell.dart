import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ulakrss/core/config/app_constants.dart';
import 'package:ulakrss/core/storage/token_storage.dart';
import 'package:ulakrss/core/theme/theme_provider.dart';
import 'package:ulakrss/core/widgets/brand_logo.dart';
import 'package:ulakrss/features/auth/providers/auth_provider.dart';
import 'package:ulakrss/features/dashboards/presentation/dashboards_screen.dart';
import 'package:ulakrss/features/reader/presentation/reader_screen.dart';

/// Main bottom-navigation shell defaulting to Smart Dashboards (index 0).
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _selectedIndex = 0;

  static const List<Widget> _pages = <Widget>[
    DashboardsScreen(),
    ReaderScreen(),
    _SectionPlaceholderScaffold(
      title: 'Niches',
      subtitle:
          'Dynamic topic slices across feeds, categories, and tags with invite-based sharing.',
      icon: Icons.layers_outlined,
      milestoneLabel: 'Milestone 3',
    ),
    _SectionPlaceholderScaffold(
      title: 'Agent Chat',
      subtitle:
          'Interactive SSE chat scoped by timeframe, feeds, and tags with read-only archives.',
      icon: Icons.forum_outlined,
      milestoneLabel: 'Milestone 3',
    ),
    _SettingsScaffold(),
  ];

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: IndexedStack(index: _selectedIndex, children: _pages),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: colorScheme.outline)),
        ),
        child: NavigationBar(
          selectedIndex: _selectedIndex,
          onDestinationSelected: (index) =>
              setState(() => _selectedIndex = index),
          destinations: const <NavigationDestination>[
            NavigationDestination(
              icon: Icon(Icons.dashboard_outlined),
              selectedIcon: Icon(Icons.dashboard),
              label: 'Dashboards',
            ),
            NavigationDestination(
              icon: Icon(Icons.menu_book_outlined),
              selectedIcon: Icon(Icons.menu_book),
              label: 'Reader',
            ),
            NavigationDestination(
              icon: Icon(Icons.layers_outlined),
              selectedIcon: Icon(Icons.layers),
              label: 'Niches',
            ),
            NavigationDestination(
              icon: Icon(Icons.forum_outlined),
              selectedIcon: Icon(Icons.forum),
              label: 'Chat',
            ),
            NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              selectedIcon: Icon(Icons.settings),
              label: 'Settings',
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionPlaceholderScaffold extends StatelessWidget {
  const _SectionPlaceholderScaffold({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.milestoneLabel,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final String milestoneLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: <Widget>[
            const BrandLogo(height: 24, markOnly: true),
            const SizedBox(width: 10),
            Text(title),
          ],
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(color: colorScheme.outline, height: 1),
        ),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: colorScheme.secondary.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(icon, size: 30, color: colorScheme.secondary),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      title,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      subtitle,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Chip(label: Text('Coming in $milestoneLabel')),
                  ],
                ),
              ),
            ),
          ),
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
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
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
          const Card(
            child: Column(
              children: <Widget>[
                ListTile(
                  leading: Icon(Icons.rss_feed_outlined),
                  title: Text('Feeds & OPML'),
                  subtitle: Text('Subscribe, discover, import/export'),
                  trailing: Chip(label: Text('M3')),
                ),
                Divider(),
                ListTile(
                  leading: Icon(Icons.checklist_outlined),
                  title: Text('Action Queue'),
                  subtitle: Text('Monitor and cancel background jobs'),
                  trailing: Chip(label: Text('M3')),
                ),
                Divider(),
                ListTile(
                  leading: Icon(Icons.key_outlined),
                  title: Text('API Tokens & AI Settings'),
                  subtitle: Text('Manage PATs and BYOK providers'),
                  trailing: Chip(label: Text('M3')),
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
