import 'package:material_ui/material_ui.dart';

abstract final class Design {
  static const half = 4.0;
  static const gap = 8.0;
  static const inset = 16.0;
  static const section = 24.0;
  static const radius = 12.0;
  static const touch = 48.0;
  static const blue = Color(0xFF2563EB);
  static const entryFill = Color(0xFF166534);
  static const exitFill = Color(0xFFB91C1C);
  static const pagePadding = EdgeInsets.fromLTRB(inset, gap, inset, section);

  static ShapeBorder shape(Color border) => RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(radius),
    side: BorderSide(color: border),
  );

  static ThemeData theme(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final background = dark ? const Color(0xFF09090B) : const Color(0xFFF4F5F7);
    final secondaryBackground = dark
        ? const Color(0xFF111113)
        : const Color(0xFFFAFAFB);
    final card = dark ? const Color(0xFF18181B) : Colors.white;
    final elevated = dark ? const Color(0xFF27272A) : const Color(0xFFE8EBF0);
    final border = dark ? const Color(0xFF27272A) : const Color(0xFFD9DEE6);
    final primaryText = dark
        ? const Color(0xFFFAFAFA)
        : const Color(0xFF111827);
    final secondaryText = dark
        ? const Color(0xFFA1A1AA)
        : const Color(0xFF475569);
    final muted = dark ? const Color(0xFF71717A) : const Color(0xFF64748B);
    final scheme = ColorScheme.fromSeed(seedColor: blue, brightness: brightness)
        .copyWith(
          primary: blue,
          onPrimary: Colors.white,
          primaryContainer: dark
              ? const Color(0xFF172E54)
              : const Color(0xFFDCE8FF),
          onPrimaryContainer: dark
              ? const Color(0xFFB9D2FF)
              : const Color(0xFF1745A4),
          secondary: secondaryText,
          onSecondary: background,
          secondaryContainer: elevated,
          onSecondaryContainer: primaryText,
          surface: background,
          onSurface: primaryText,
          onSurfaceVariant: secondaryText,
          surfaceContainerLowest: background,
          surfaceContainerLow: secondaryBackground,
          surfaceContainer: card,
          surfaceContainerHigh: elevated,
          surfaceContainerHighest: elevated,
          outline: muted,
          outlineVariant: border,
          surfaceTint: Colors.transparent,
          error: dark ? const Color(0xFFFF7878) : const Color(0xFFAD2027),
          onError: Colors.white,
          errorContainer: dark
              ? const Color(0xFF451A1E)
              : const Color(0xFFFDE8E8),
          onErrorContainer: dark
              ? const Color(0xFFFFC0C0)
              : const Color(0xFF851B21),
        );
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: 'Inter',
      scaffoldBackgroundColor: background,
      dividerColor: border,
    );
    TextStyle type(
      double size,
      FontWeight weight, {
      Color? color,
      double? height,
    }) => TextStyle(
      fontFamily: 'Inter',
      fontSize: size,
      fontWeight: weight,
      color: color ?? primaryText,
      height: height ?? 1.3,
      letterSpacing: 0,
      fontVariations: [FontVariation('wght', weight.value.toDouble())],
    );
    final text = base.textTheme.copyWith(
      headlineMedium: type(28, FontWeight.w700),
      headlineSmall: type(26, FontWeight.w700),
      titleLarge: type(20, FontWeight.w600),
      titleMedium: type(16, FontWeight.w600),
      titleSmall: type(14, FontWeight.w600),
      bodyLarge: type(16, FontWeight.w400),
      bodyMedium: type(14, FontWeight.w400),
      bodySmall: type(12, FontWeight.w400, color: secondaryText),
      labelLarge: type(14, FontWeight.w600),
      labelMedium: type(12, FontWeight.w600),
      labelSmall: type(11, FontWeight.w600),
    );
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(gap),
    );
    final fieldBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(gap),
      borderSide: BorderSide(color: border),
    );
    return base.copyWith(
      textTheme: text,
      appBarTheme: AppBarThemeData(
        backgroundColor: background,
        foregroundColor: primaryText,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: text.headlineSmall,
      ),
      cardTheme: CardThemeData(
        color: card,
        elevation: 0,
        shape: shape(border),
        margin: EdgeInsets.zero,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(touch, touch),
          shape: buttonShape,
          textStyle: text.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(touch, touch),
          shape: buttonShape,
          side: BorderSide(color: scheme.outlineVariant),
          foregroundColor: primaryText,
          textStyle: text.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(touch, touch),
          shape: buttonShape,
          foregroundColor: dark
              ? scheme.onPrimaryContainer
              : const Color(0xFF1745A4),
          textStyle: text.labelLarge,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(touch, touch),
          shape: buttonShape,
        ),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: card,
        border: fieldBorder,
        enabledBorder: fieldBorder,
        focusedBorder: fieldBorder.copyWith(
          borderSide: const BorderSide(color: blue, width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: inset,
          vertical: 12,
        ),
        labelStyle: text.bodyMedium?.copyWith(color: secondaryText),
        hintStyle: text.bodyMedium?.copyWith(color: secondaryText),
        errorMaxLines: 3,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        shape: shape(border),
        titleTextStyle: text.titleLarge,
        contentTextStyle: text.bodyMedium,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: primaryText,
        unselectedLabelColor: secondaryText,
        indicatorColor: blue,
        dividerColor: border,
        labelStyle: text.labelLarge,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: card,
        shape: shape(border),
      ),
      popupMenuTheme: PopupMenuThemeData(color: card, shape: shape(border)),
      dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: elevated,
        contentTextStyle: text.bodyMedium,
        shape: shape(border),
      ),
    );
  }

  static TextStyle quantity(BuildContext context, {Color? color}) =>
      Theme.of(context).textTheme.headlineSmall!.copyWith(
        color: color,
        fontFeatures: const [FontFeature.tabularFigures()],
      );
}

class SectionHeading extends StatelessWidget {
  const SectionHeading(this.title, {super.key});
  final String title;
  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(title, style: Theme.of(context).textTheme.titleLarge),
  );
}

class ItemIcon extends StatelessWidget {
  const ItemIcon(this.icon, {super.key, this.color});
  final IconData icon;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(Design.gap),
      ),
      child: Padding(
        padding: const EdgeInsets.all(Design.gap),
        child: Icon(icon, size: 20, color: color ?? scheme.onSurfaceVariant),
      ),
    );
  }
}

class StatusTag extends StatelessWidget {
  const StatusTag(this.label, {super.key, required this.color});
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: color.withValues(alpha: .12),
      borderRadius: BorderRadius.circular(Design.half),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Design.gap,
        vertical: Design.half,
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color),
      ),
    ),
  );
}

class FeedbackPanel extends StatelessWidget {
  const FeedbackPanel({
    super.key,
    required this.icon,
    required this.title,
    this.description,
    this.actionLabel,
    this.onAction,
  });
  final IconData icon;
  final String title;
  final String? description;
  final String? actionLabel;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(Design.inset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          ItemIcon(icon),
          const SizedBox(height: Design.gap),
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          if (description case final message?)
            Padding(
              padding: const EdgeInsets.only(top: Design.half),
              child: Text(
                message,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          if (actionLabel case final label?)
            TextButton(onPressed: onAction, child: Text(label)),
        ],
      ),
    ),
  );
}

Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
  bool destructive = false,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('İptal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: destructive
                ? FilledButton.styleFrom(backgroundColor: Design.exitFill)
                : null,
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;
