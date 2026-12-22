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
      builder: (context) => Padding(
        // Over the keyboard, or over the system's buttons without it.
        padding: EdgeInsets.only(
          bottom:
              MediaQuery.viewInsetsOf(context).bottom +
              MediaQuery.paddingOf(context).bottom,
        ),
        child: MediaQuery(
          data: MediaQuery.of(context)
              .removePadding(removeBottom: true)
              .removeViewInsets(removeBottom: true),
          child: Builder(builder: builder),
        ),
      ),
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

/// The inside of a sheet: its [children] scroll and [action] stays in sight
/// below them, however long the form is and with the keyboard open.
class SheetBody extends StatelessWidget {
  const SheetBody({required this.action, required this.children, super.key});

  final Widget action;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Flexible(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
        child: action,
      ),
    ],
  );
}
