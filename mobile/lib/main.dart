import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swiftroute/router/app_router.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: SwiftRouteApp()));
}

class ConsumerRouterApp extends ConsumerWidget {
  const ConsumerRouterApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    return MaterialApp.router(
      title: 'SwiftRoute',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepOrange),
        useMaterial3: true,
      ),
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