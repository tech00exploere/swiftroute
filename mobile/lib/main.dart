import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swiftroute/core/network/dio_client.dart';
import 'package:swiftroute/core/router/url_strategy.dart';
import 'package:swiftroute/core/theme/app_theme.dart';
import 'package:swiftroute/core/theme/theme_provider.dart';
import 'package:swiftroute/router/app_router.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  configureUrlStrategy();
  // Wake up backend in background during startup video so auth/services respond immediately.
  unawaited(DioClient().warmUpServer());
  runApp(const ProviderScope(child: SwiftRouteApp()));
}

void unawaited(Future<void> future) {}

class ConsumerRouterApp extends ConsumerWidget {
  const ConsumerRouterApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final themeMode = ref.watch(themeModeProvider);
    return MaterialApp.router(
      title: 'SwiftRoute',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}

class SwiftRouteApp extends StatelessWidget {
  const SwiftRouteApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const ProviderScope(
      child: ConsumerRouterApp(),
    );
  }
}
