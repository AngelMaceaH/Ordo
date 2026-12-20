import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/router.dart';
import 'package:ordo/app/theme.dart';

class OrdoApp extends ConsumerWidget {
  const OrdoApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'Ordo',
      debugShowCheckedModeBanner: false,
      theme: OrdoTheme.light(),
      darkTheme: OrdoTheme.dark(),
      routerConfig: ref.watch(routerProvider),
    );
  }
}
