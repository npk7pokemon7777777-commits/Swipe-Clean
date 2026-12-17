import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'presentation/providers/app_providers.dart';
import 'presentation/screens/duplicates_screen.dart';
import 'presentation/screens/home_screen.dart';
import 'presentation/screens/onboarding_screen.dart';
import 'presentation/screens/recycle_bin_screen.dart';
import 'presentation/screens/review_queue_screen.dart';
import 'presentation/screens/settings_screen.dart';
import 'presentation/theme/app_theme.dart';

class SwipeCleanApp extends ConsumerStatefulWidget {
  const SwipeCleanApp({super.key});

  @override
  ConsumerState<SwipeCleanApp> createState() => _SwipeCleanAppState();
}

class _SwipeCleanAppState extends ConsumerState<SwipeCleanApp> with WidgetsBindingObserver {
  int _tabIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(() => ref.read(swipeCleanProvider.notifier).initialize());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(swipeCleanProvider.notifier).refreshPermissionsAndScan();
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = ref.watch(swipeCleanProvider);

    return MaterialApp(
      title: 'SwipeClean',
      debugShowCheckedModeBanner: false,
      themeMode: appState.settings.themeMode,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      home: !appState.isInitialized
          ? const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            )
          : !appState.settings.onboardingCompleted
              ? OnboardingScreen(
                  onComplete: () => ref.read(swipeCleanProvider.notifier).completeOnboarding(),
                )
              : Scaffold(
                  body: IndexedStack(
                    index: _tabIndex,
                    children: [
                      HomeScreen(
                        onOpenReview: () => setState(() => _tabIndex = 1),
                        onOpenSettings: () => setState(() => _tabIndex = 4),
                      ),
                      const ReviewQueueScreen(),
                      const DuplicatesScreen(),
                      const RecycleBinScreen(),
                      const SettingsScreen(),
                    ],
                  ),
                  bottomNavigationBar: NavigationBar(
                    selectedIndex: _tabIndex,
                    onDestinationSelected: (idx) => setState(() => _tabIndex = idx),
                    destinations: [
                      const NavigationDestination(
                        icon: Icon(Icons.home_outlined),
                        selectedIcon: Icon(Icons.home_rounded),
                        label: 'Home',
                      ),
                      NavigationDestination(
                        icon: Badge(
                          isLabelVisible: appState.pendingQueue.isNotEmpty || appState.cloudQueue.isNotEmpty,
                          label: Text('${appState.pendingQueue.length + appState.cloudQueue.length}'),
                          child: const Icon(Icons.fact_check_outlined),
                        ),
                        selectedIcon: Badge(
                          isLabelVisible: appState.pendingQueue.isNotEmpty || appState.cloudQueue.isNotEmpty,
                          label: Text('${appState.pendingQueue.length + appState.cloudQueue.length}'),
                          child: const Icon(Icons.fact_check_rounded),
                        ),
                        label: 'Review',
                      ),
                      const NavigationDestination(
                        icon: Icon(Icons.filter_none_outlined),
                        selectedIcon: Icon(Icons.filter_none_rounded),
                        label: 'Duplicates',
                      ),
                      NavigationDestination(
                        icon: Badge(
                          isLabelVisible: appState.recycleBin.isNotEmpty,
                          label: Text('${appState.recycleBin.length}'),
                          child: const Icon(Icons.delete_outline_rounded),
                        ),
                        selectedIcon: Badge(
                          isLabelVisible: appState.recycleBin.isNotEmpty,
                          label: Text('${appState.recycleBin.length}'),
                          child: const Icon(Icons.delete_rounded),
                        ),
                        label: 'Bin',
                      ),
                      const NavigationDestination(
                        icon: Icon(Icons.settings_outlined),
                        selectedIcon: Icon(Icons.settings_rounded),
                        label: 'Settings',
                      ),
                    ],
                  ),
                ),
    );
  }
}
