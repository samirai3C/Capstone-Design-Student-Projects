import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/deep_links/auth_links.dart';
import 'router.dart';
import 'theme.dart';

class BorrowSafeApp extends ConsumerWidget {
  const BorrowSafeApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(authLinkListenerProvider); // opens email links (verify / reset)
    return MaterialApp.router(
      title: 'BorrowSafe',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      routerConfig: ref.watch(routerProvider),
      builder: (context, child) => _PhoneFrame(child: child!),
    );
  }
}

/// BorrowSafe is a mobile-first app. On wide screens (desktop browsers,
/// tablets) it is shown at phone width, centered, instead of stretching.
class _PhoneFrame extends StatelessWidget {
  const _PhoneFrame({required this.child});

  static const maxWidth = 520.0;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    if (width <= maxWidth + 40) return child;
    return ColoredBox(
      color: AppColors.surfaceGrey,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: maxWidth),
          child: DecoratedBox(
            decoration: const BoxDecoration(
              color: AppColors.background,
              border: Border.symmetric(
                vertical: BorderSide(color: AppColors.border),
              ),
            ),
            child: MediaQuery(
              data: MediaQuery.of(context).copyWith(
                size: Size(maxWidth, MediaQuery.sizeOf(context).height),
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}
