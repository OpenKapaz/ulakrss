import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shared tab index state for [AppShell] so features (e.g. Niches -> Open in
/// Reader) can switch tabs without coupling directly to scaffold state.
class ShellTabNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void setTab(int index) {
    if (index != state) {
      state = index;
    }
  }
}

final shellTabIndexProvider = NotifierProvider<ShellTabNotifier, int>(
  ShellTabNotifier.new,
);
