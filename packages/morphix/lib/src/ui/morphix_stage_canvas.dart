// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../model/morphix_models.dart';

/// Resolves default or user-provided [ThemeData] for Light and Dark modes.
ThemeData resolveMorphixTheme({
  required bool isDark,
  ThemeData? lightTheme,
  ThemeData? darkTheme,
}) {
  if (isDark) {
    return darkTheme ??
        ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF3B82F6),
            brightness: Brightness.dark,
          ),
        );
  }
  return lightTheme ??
      ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2563EB),
          brightness: Brightness.light,
        ),
      );
}

/// Renders an isolated, alignment-consistent stage for a [MorphixStory].
class MorphixStageCanvas extends StatelessWidget {
  const MorphixStageCanvas({
    required this.component,
    required this.story,
    required this.stageState,
    this.lightTheme,
    this.darkTheme,
    super.key,
  });

  final MorphixComponent? component;
  final MorphixStory? story;
  final MorphixStageState stageState;
  final ThemeData? lightTheme;
  final ThemeData? darkTheme;

  @override
  Widget build(BuildContext context) {
    final effectiveTheme = resolveMorphixTheme(
      isDark: stageState.isDark,
      lightTheme: lightTheme,
      darkTheme: darkTheme,
    );
    final mediaQuery = MediaQuery.of(context);

    return Theme(
      data: effectiveTheme,
      child: MediaQuery(
        data: mediaQuery.copyWith(
          textScaler: TextScaler.linear(stageState.textScale),
        ),
        child: _StageBackdrop(
          background: stageState.background,
          isDark: stageState.isDark,
          surfaceColor: effectiveTheme.colorScheme.surface,
          child: Material(
            type: MaterialType.transparency,
            child: LayoutBuilder(
              builder: (context, constraints) {
                if (component == null || story == null) {
                  return _MissingComponentNotice(
                    componentId: stageState.componentId,
                  );
                }

                return Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Transform.scale(
                      scale: stageState.zoom,
                      alignment: Alignment.center,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: (constraints.maxWidth - 48).clamp(
                            120.0,
                            double.infinity,
                          ),
                        ),
                        child: Builder(
                          builder: (innerContext) => story!.builder(innerContext),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _StageBackdrop extends StatelessWidget {
  const _StageBackdrop({
    required this.background,
    required this.isDark,
    required this.surfaceColor,
    required this.child,
  });

  final MorphixCanvasBackground background;
  final bool isDark;
  final Color surfaceColor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (background == MorphixCanvasBackground.grid) {
      return SizedBox.expand(
        child: CustomPaint(
          painter: _CheckerboardPainter(isDark: isDark),
          child: child,
        ),
      );
    }

    final Color resolvedColor;
    switch (background) {
      case MorphixCanvasBackground.light:
        resolvedColor = const Color(0xFFFFFFFF);
      case MorphixCanvasBackground.dark:
        resolvedColor = const Color(0xFF0F172A);
      case MorphixCanvasBackground.surface:
        resolvedColor = surfaceColor;
      case MorphixCanvasBackground.grid:
        resolvedColor = surfaceColor;
    }

    return SizedBox.expand(
      child: ColoredBox(
        color: resolvedColor,
        child: child,
      ),
    );
  }
}

class _MissingComponentNotice extends StatelessWidget {
  const _MissingComponentNotice({required this.componentId});

  final String componentId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.layers_clear_outlined,
              size: 32,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(
              componentId.isEmpty
                  ? 'Nenhum componente disponível neste build.'
                  : 'Componente "$componentId" não existe neste build.',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 6),
            Text(
              'Isso é esperado quando o componente foi adicionado ou removido nesta PR.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CheckerboardPainter extends CustomPainter {
  const _CheckerboardPainter({required this.isDark});

  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    const tileSize = 14.0;
    final evenColor =
        isDark ? const Color(0xFF131720) : const Color(0xFFF8FAFC);
    final oddColor =
        isDark ? const Color(0xFF1A202C) : const Color(0xFFE2E8F0);

    final paintEven = Paint()..color = evenColor;
    final paintOdd = Paint()..color = oddColor;

    canvas.drawRect(Offset.zero & size, paintEven);

    final cols = (size.width / tileSize).ceil();
    final rows = (size.height / tileSize).ceil();
    for (var row = 0; row < rows; row++) {
      for (var col = 0; col < cols; col++) {
        if ((row + col).isOdd) {
          canvas.drawRect(
            Rect.fromLTWH(
              col * tileSize,
              row * tileSize,
              tileSize,
              tileSize,
            ),
            paintOdd,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CheckerboardPainter oldDelegate) {
    return oldDelegate.isDark != isDark;
  }
}
