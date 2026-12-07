// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../model/morphix_knobs.dart';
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

/// Resolves active [ThemeData] taking multi-brand [themePresets] into account.
ThemeData resolveMorphixPresetTheme({
  required bool isDark,
  ThemeData? lightTheme,
  ThemeData? darkTheme,
  List<MorphixThemePreset> themePresets = const <MorphixThemePreset>[],
  String? brandId,
}) {
  if (themePresets.isNotEmpty) {
    final preset = themePresets.firstWhere(
      (item) => item.id == brandId,
      orElse: () => themePresets.first,
    );
    if (isDark) {
      return preset.darkTheme ??
          darkTheme ??
          ThemeData(
            useMaterial3: preset.lightTheme.useMaterial3,
            colorScheme: ColorScheme.fromSeed(
              seedColor: preset.lightTheme.colorScheme.primary,
              brightness: Brightness.dark,
            ),
          );
    }
    return preset.lightTheme;
  }

  return resolveMorphixTheme(
    isDark: isDark,
    lightTheme: lightTheme,
    darkTheme: darkTheme,
  );
}

/// Renders an isolated, alignment-consistent stage for a [MorphixStory]
/// or the all-stories overview gallery (`morphixAllStoriesId`).
class MorphixStageCanvas extends StatelessWidget {
  const MorphixStageCanvas({
    required this.component,
    required this.story,
    required this.stageState,
    this.lightTheme,
    this.darkTheme,
    this.themePresets = const <MorphixThemePreset>[],
    this.onKnobsDiscovered,
    this.onContentSize,
    super.key,
  });

  final MorphixComponent? component;
  final MorphixStory? story;
  final MorphixStageState stageState;
  final ThemeData? lightTheme;
  final ThemeData? darkTheme;
  final List<MorphixThemePreset> themePresets;
  final ValueChanged<List<MorphixKnobDescriptor>>? onKnobsDiscovered;

  /// Reports the unscaled size of the rendered story (not called for the
  /// all-stories gallery). Morphix Studio uses it to fit the zoom.
  final ValueChanged<Size>? onContentSize;

  @override
  Widget build(BuildContext context) {
    final effectiveTheme = resolveMorphixPresetTheme(
      isDark: stageState.isDark,
      lightTheme: lightTheme,
      darkTheme: darkTheme,
      themePresets: themePresets,
      brandId: stageState.brandId,
    );
    final mediaQuery = MediaQuery.of(context);
    final isAllStories = stageState.storyId == morphixAllStoriesId;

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
                if (component == null || (!isAllStories && story == null)) {
                  _notifyKnobsPostFrame(const <MorphixKnobDescriptor>[]);
                  return _MissingComponentNotice(
                    componentId: stageState.componentId,
                  );
                }

                if (isAllStories) {
                  _notifyKnobsPostFrame(const <MorphixKnobDescriptor>[]);
                  return Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: Transform.scale(
                        scale: stageState.zoom,
                        alignment: Alignment.center,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: (constraints.maxWidth - 40).clamp(
                              160.0,
                              double.infinity,
                            ),
                          ),
                          child: Wrap(
                            alignment: WrapAlignment.center,
                            runAlignment: WrapAlignment.center,
                            spacing: 18,
                            runSpacing: 18,
                            children: [
                              for (final item in component!.stories)
                                _StoryGalleryCard(
                                  story: item,
                                  child: Builder(
                                    builder: (innerContext) => item.buildWidget(
                                      innerContext,
                                      MorphixKnobs(),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }

                final knobs = MorphixKnobs(values: stageState.knobValues);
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
                        child: _SizeReporter(
                          onSize: onContentSize,
                          child: Builder(
                            builder: (innerContext) {
                              final built = story!.buildWidget(
                                innerContext,
                                knobs,
                              );
                              _notifyKnobsPostFrame(knobs.descriptors);
                              return built;
                            },
                          ),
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

  void _notifyKnobsPostFrame(List<MorphixKnobDescriptor> descriptors) {
    final callback = onKnobsDiscovered;
    if (callback == null) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      callback(descriptors);
    });
  }
}

/// Calls [onSize] after layout whenever the child's size changes.
class _SizeReporter extends SingleChildRenderObjectWidget {
  const _SizeReporter({required this.onSize, required super.child});

  final ValueChanged<Size>? onSize;

  @override
  _RenderSizeReporter createRenderObject(BuildContext context) =>
      _RenderSizeReporter(onSize);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderSizeReporter renderObject,
  ) {
    renderObject.onSize = onSize;
  }
}

class _RenderSizeReporter extends RenderProxyBox {
  _RenderSizeReporter(this.onSize);

  ValueChanged<Size>? onSize;
  Size? _lastReported;

  @override
  void performLayout() {
    super.performLayout();
    final callback = onSize;
    if (callback == null || _lastReported == size) {
      return;
    }
    _lastReported = size;
    final reported = size;
    WidgetsBinding.instance.addPostFrameCallback((_) => callback(reported));
  }
}

class _StoryGalleryCard extends StatelessWidget {
  const _StoryGalleryCard({
    required this.story,
    required this.child,
  });

  final MorphixStory story;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              story.name,
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 12),
          child,
        ],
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
