// Flutter 3.24 requires APIs deprecated by newer Flutter versions.
// ignore_for_file: deprecated_member_use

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
    this.onInvalidKnobs,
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

  /// Called when the current knob values make the story's constructor throw
  /// (typically an `assert`). Receives the message and the last knob values
  /// that built fine (null when none did) so the host can revert to them.
  final MorphixInvalidCallback? onInvalidKnobs;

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
                                    builder: (innerContext) {
                                      try {
                                        return item.buildWidget(
                                          innerContext,
                                          MorphixKnobs(),
                                        );
                                      } catch (e) {
                                        return MorphixInvalidNotice(
                                          message: morphixDescribeError(e),
                                        );
                                      }
                                    },
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }

                return Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Transform.scale(
                      scale: stageState.zoom,
                      alignment: Alignment.center,
                      child: _framed(
                        component!.viewport,
                        maxWidth: (constraints.maxWidth - 48).clamp(
                          120.0,
                          double.infinity,
                        ),
                        child: _SizeReporter(
                          onSize: onContentSize,
                          child: MorphixSafeStory(
                            key: ValueKey(
                              '${stageState.componentId}/${story!.id}',
                            ),
                            story: story!,
                            knobValues: stageState.knobValues,
                            onKnobsDiscovered: onKnobsDiscovered,
                            onInvalid: onInvalidKnobs,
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

  /// Pages are drawn on a device-sized surface (with the matching
  /// `MediaQuery.size`); components keep the size of their content.
  Widget _framed(
    Size? viewport, {
    required double maxWidth,
    required Widget child,
  }) {
    if (viewport == null) {
      return ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      );
    }
    return Builder(
      builder: (context) => ClipRect(
        child: SizedBox(
          width: viewport.width,
          height: viewport.height,
          child: MediaQuery(
            data: MediaQuery.of(context).copyWith(size: viewport),
            // Keep routes pushed by a page inside the preview and its theme.
            // Changing stories resets navigation; theme and knob updates do not.
            child: Navigator(
              key: ValueKey((stageState.componentId, stageState.storyId)),
              pages: [MaterialPage<void>(child: child)],
              onPopPage: (route, result) => route.didPop(result),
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
  const _StoryGalleryCard({required this.story, required this.child});

  final MorphixStory story;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow.withOpacity(0.72),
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
      child: ColoredBox(color: resolvedColor, child: child),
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
    final evenColor = isDark
        ? const Color(0xFF131720)
        : const Color(0xFFF8FAFC);
    final oddColor = isDark ? const Color(0xFF1A202C) : const Color(0xFFE2E8F0);

    final paintEven = Paint()..color = evenColor;
    final paintOdd = Paint()..color = oddColor;

    canvas.drawRect(Offset.zero & size, paintEven);

    final cols = (size.width / tileSize).ceil();
    final rows = (size.height / tileSize).ceil();
    for (var row = 0; row < rows; row++) {
      for (var col = 0; col < cols; col++) {
        if ((row + col).isOdd) {
          canvas.drawRect(
            Rect.fromLTWH(col * tileSize, row * tileSize, tileSize, tileSize),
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

/// Reports that the story could not be built with the current knobs.
/// [revertTo] holds the last knob values that built fine, or null.
typedef MorphixInvalidCallback = void Function(
  String? message,
  Map<String, dynamic>? revertTo,
);

/// A readable message for an error thrown while building a story, e.g. the
/// message of a failed `assert` in a widget constructor.
String morphixDescribeError(Object error) {
  if (error is AssertionError) {
    final message = error.message;
    if (message != null && '$message'.trim().isNotEmpty) {
      return '$message'.trim();
    }
  }
  return error.toString().replaceFirst(RegExp(r'^[A-Za-z]*Error: '), '');
}

/// Builds a story and survives an invalid knob combination.
///
/// When the constructor throws (e.g. a failed `assert`), it keeps showing the
/// last combination that built fine, with a notice carrying the message, and
/// tells the host through [onInvalid] so it can revert the knob.
class MorphixSafeStory extends StatefulWidget {
  const MorphixSafeStory({
    required this.story,
    required this.knobValues,
    this.onKnobsDiscovered,
    this.onInvalid,
    super.key,
  });

  final MorphixStory story;
  final Map<String, dynamic> knobValues;
  final ValueChanged<List<MorphixKnobDescriptor>>? onKnobsDiscovered;
  final MorphixInvalidCallback? onInvalid;

  @override
  State<MorphixSafeStory> createState() => _MorphixSafeStoryState();
}

class _MorphixSafeStoryState extends State<MorphixSafeStory> {
  Map<String, dynamic>? _lastValid;
  String? _reported;

  @override
  Widget build(BuildContext context) {
    final knobs = MorphixKnobs(values: widget.knobValues);
    Widget? built;
    String? error;
    try {
      built = widget.story.buildWidget(context, knobs);
      _lastValid = Map<String, dynamic>.of(widget.knobValues);
    } catch (e) {
      error = morphixDescribeError(e);
    }

    if (error == null) {
      _notify(knobs.descriptors, null, null);
      return built!;
    }

    Widget? fallback;
    var descriptors = knobs.descriptors;
    final revert = _lastValid;
    if (revert != null) {
      try {
        final fallbackKnobs = MorphixKnobs(values: revert);
        fallback = widget.story.buildWidget(context, fallbackKnobs);
        descriptors = fallbackKnobs.descriptors;
      } catch (_) {
        fallback = null;
      }
    }
    _notify(descriptors, error, fallback == null ? null : revert);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        MorphixInvalidNotice(
          message: error,
          showingLastValid: fallback != null,
        ),
        if (fallback != null) ...[const SizedBox(height: 12), fallback],
      ],
    );
  }

  void _notify(
    List<MorphixKnobDescriptor> descriptors,
    String? error,
    Map<String, dynamic>? revertTo,
  ) {
    final discovered = widget.onKnobsDiscovered;
    final invalid = widget.onInvalid;
    final first = _reported != error;
    _reported = error;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      discovered?.call(descriptors);
      if (first && (error != null || invalid != null)) {
        invalid?.call(error, revertTo);
      }
    });
  }
}

/// Card shown instead of the red error screen when a story is invalid.
class MorphixInvalidNotice extends StatelessWidget {
  const MorphixInvalidNotice({
    required this.message,
    this.showingLastValid = false,
    super.key,
  });

  final String message;
  final bool showingLastValid;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      constraints: const BoxConstraints(maxWidth: 420),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.errorContainer.withOpacity(0.5),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: scheme.error.withOpacity(0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Combinação inválida',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: scheme.onErrorContainer,
            ),
          ),
          const SizedBox(height: 4),
          Text(message, style: TextStyle(color: scheme.onErrorContainer)),
          if (showingLastValid) ...[
            const SizedBox(height: 4),
            Text(
              'Mostrando a última combinação válida.',
              style: TextStyle(
                fontSize: 12,
                color: scheme.onErrorContainer.withOpacity(0.8),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
