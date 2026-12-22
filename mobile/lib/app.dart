import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ulakrss/core/config/app_constants.dart';
import 'package:ulakrss/core/theme/app_theme.dart';
import 'package:ulakrss/core/theme/theme_provider.dart';
import 'package:ulakrss/core/widgets/brand_logo.dart';
import 'package:ulakrss/features/auth/presentation/login_screen.dart';
import 'package:ulakrss/features/auth/presentation/server_setup_screen.dart';
import 'package:ulakrss/features/auth/providers/auth_provider.dart';
import 'package:ulakrss/features/chat/providers/chat_provider.dart';
import 'package:ulakrss/features/dashboards/providers/dashboards_provider.dart';
import 'package:ulakrss/features/feeds/providers/feeds_provider.dart';
import 'package:ulakrss/features/niches/providers/niches_provider.dart';
import 'package:ulakrss/features/queue/providers/queue_provider.dart';
import 'package:ulakrss/features/reader/providers/reader_provider.dart';
import 'package:ulakrss/features/shell/presentation/app_shell.dart';
import 'package:ulakrss/features/shell/providers/shell_provider.dart';

/// Bridges Riverpod auth state changes into [GoRouter.refreshListenable]
/// without recreating the router on every rebuild.
class _RouterRefreshNotifier extends ChangeNotifier {
  void notify() => notifyListeners();
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier();
  ref
    ..onDispose(refreshNotifier.dispose)
    ..listen<AuthStatus>(
      authControllerProvider.select((state) => state.status),
      (previous, next) {
        if (previous == AuthStatus.authenticated &&
            (next == AuthStatus.unauthenticated ||
                next == AuthStatus.needsServer)) {
          // Clear user-scoped session state so stale chat history or feeds
          // never leak across sign-out / account switches.
          ref
            ..invalidate(chatControllerProvider)
            ..invalidate(dashboardsControllerProvider)
            ..invalidate(readerControllerProvider)
            ..invalidate(nichesControllerProvider)
            ..invalidate(feedsControllerProvider)
            ..invalidate(queueControllerProvider)
            ..invalidate(shellTabIndexProvider);
        }
        refreshNotifier.notify();
      },
    );

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final status = ref.read(authControllerProvider).status;
      final location = state.matchedLocation;

      return switch (status) {
        AuthStatus.booting => location == '/splash' ? null : '/splash',
        AuthStatus.needsServer => location == '/setup' ? null : '/setup',
        AuthStatus.unauthenticated => location == '/login' ? null : '/login',
        AuthStatus.authenticated =>
          location == '/dashboards' ? null : '/dashboards',
      };
    },
    routes: <RouteBase>[
      GoRoute(
        path: '/splash',
        builder: (context, state) => const _SplashScreen(),
      ),
      GoRoute(
        path: '/setup',
        builder: (context, state) => const ServerSetupScreen(),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/dashboards',
        builder: (context, state) => const AppShell(),
      ),
    ],
  );
});

class UlakRssApp extends ConsumerWidget {
  const UlakRssApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp.router(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}

class _SplashScreen extends StatelessWidget {
  const _SplashScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              BrandLogo(height: 92),
              SizedBox(height: 24),
              SizedBox(
                height: 22,
                width: 22,
                child: CircularProgressIndicator(strokeWidth: 2.2),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
