import 'package:flutter/material.dart';

class InspectionLoadingDialogController {
  InspectionLoadingDialogController._(this._navigator, this._route);

  final NavigatorState _navigator;
  final DialogRoute<void> _route;
  bool _closed = false;

  Future<void> close() async {
    if (_closed) return;
    _closed = true;

    await Future<void>.delayed(Duration.zero);
    try {
      if (_route.isActive) {
        _navigator.removeRoute(_route);
      }
    } catch (_) {}
  }
}

Future<InspectionLoadingDialogController?> showInspectionLoadingDialog({
  required BuildContext context,
  required String message,
  bool compact = false,
}) async {
  if (!context.mounted) return null;

  final navigator = Navigator.of(context, rootNavigator: true);
  late final DialogRoute<void> route;

  route = DialogRoute<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) {
      return PopScope(
        canPop: false,
        child: Center(
          child: Card(
            child: Padding(
              padding: EdgeInsets.all(compact ? 20 : 24),
              child: compact
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(width: 12),
                        Text(message),
                      ],
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircularProgressIndicator(),
                        const SizedBox(height: 16),
                        Text(message),
                      ],
                    ),
            ),
          ),
        ),
      );
    },
  );

  // Keep the concrete route so fast operations can close the exact dialog
  // even if the builder context has not been assigned yet.
  navigator.push(route);
  await Future<void>.delayed(Duration.zero);
  return InspectionLoadingDialogController._(navigator, route);
}
