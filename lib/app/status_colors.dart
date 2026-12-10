import 'package:material_ui/material_ui.dart';

Color movementAccent(BuildContext context, {required bool incoming}) {
  final theme = Theme.of(context);
  final dark = theme.brightness == Brightness.dark;
  return incoming
      ? (dark ? const Color(0xFF22C55E) : const Color(0xFF146238))
      : (dark ? const Color(0xFFEF4444) : const Color(0xFFB91C1C));
}

Color warningAccent(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? const Color(0xFFFBBF24)
    : const Color(0xFF805100);
