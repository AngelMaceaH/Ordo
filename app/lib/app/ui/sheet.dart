import 'package:flutter/material.dart';
import 'package:ordo/app/shell.dart';
import 'package:ordo/app/theme.dart';

/// Opens a form over the whole app: from the bottom on phones, centered on
/// larger screens.
Future<T?> showOrdoSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) {
  if (MediaQuery.sizeOf(context).width < wideLayout) {
    return showModalBottomSheet<T>(
      context: context,
      // Over the navigation too, not only over the page.
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: builder,
    );
  }
  return showDialog<T>(
    context: context,
    builder: (context) => Dialog(
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.only(top: OrdoSpace.sm),
              child: builder(context),
            ),
            Positioned(
              top: OrdoSpace.sm,
              right: OrdoSpace.sm,
              child: IconButton(
                tooltip: 'Cerrar',
                icon: const Icon(Icons.close, size: 20),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
