// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../bridge/morphix_bridge.dart';
import '../model/morphix_models.dart';
import 'morphix_embed_stage.dart';
import 'morphix_local_catalog.dart';
import 'morphix_stage_canvas.dart';

/// Root widget for any Flutter Design System catalog built on Morphix.
///
/// Automatically switches between:
/// - **Embed Stage** when loaded with `?embed=1` inside Morphix Studio iframes.
/// - **Local Developer Catalog** when opened directly (`flutter run`).
class MorphixApp extends StatelessWidget {
  const MorphixApp({
    required this.components,
    this.title = 'Morphix Catalog',
    this.lightTheme,
    this.darkTheme,
    this.themePresets = const <MorphixThemePreset>[],
    this.initialUri,
    this.bridge,
    super.key,
  });

  final List<MorphixComponent> components;
  final String title;
  final ThemeData? lightTheme;
  final ThemeData? darkTheme;
  final List<MorphixThemePreset> themePresets;

  /// Optional URI override primarily useful in automated widget tests.
  final Uri? initialUri;

  /// Optional bridge override primarily useful in automated widget tests.
  final MorphixBridge? bridge;

  @override
  Widget build(BuildContext context) {
    final uri = initialUri ?? Uri.base;
    final componentById = <String, MorphixComponent>{
      for (final component in components) component.id: component,
    };

    final isEmbed = uri.queryParameters['embed'] == '1';
    final initialState = _resolveInitialState(
      uri: uri,
      components: components,
      componentById: componentById,
      themePresets: themePresets,
      isEmbed: isEmbed,
    );

    return MaterialApp(
      title: title,
      debugShowCheckedModeBanner: false,
      theme: resolveMorphixPresetTheme(
        isDark: false,
        lightTheme: lightTheme,
        darkTheme: darkTheme,
        themePresets: themePresets,
        brandId: initialState.brandId,
      ),
      darkTheme: resolveMorphixPresetTheme(
        isDark: true,
        lightTheme: lightTheme,
        darkTheme: darkTheme,
        themePresets: themePresets,
        brandId: initialState.brandId,
      ),
      home: isEmbed
          ? MorphixEmbedStage(
              components: components,
              componentById: componentById,
              initialState: initialState,
              lightTheme: lightTheme,
              darkTheme: darkTheme,
              themePresets: themePresets,
              bridge: bridge,
              captureMode: uri.queryParameters['morphixCapture'] == '1',
            )
          : MorphixLocalCatalog(
              title: title,
              components: components,
              componentById: componentById,
              initialState: initialState,
              lightTheme: lightTheme,
              darkTheme: darkTheme,
              themePresets: themePresets,
              bridge: bridge,
            ),
    );
  }

  static MorphixStageState _resolveInitialState({
    required Uri uri,
    required List<MorphixComponent> components,
    required Map<String, MorphixComponent> componentById,
    required List<MorphixThemePreset> themePresets,
    required bool isEmbed,
  }) {
    final query = uri.queryParameters;
    final fromQuery = query['component'];
    final pathSegments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    final fromPath =
        pathSegments.isNotEmpty && componentById.containsKey(pathSegments.last)
        ? pathSegments.last
        : null;

    final String componentId;
    if (fromQuery != null && fromQuery.isNotEmpty) {
      // In embed mode, preserve unknown IDs so Base vs Head cleanly displays
      // "component does not exist in this build" for newly added PR widgets.
      componentId = (isEmbed || componentById.containsKey(fromQuery))
          ? fromQuery
          : (components.isNotEmpty ? components.first.id : '');
    } else if (fromPath != null) {
      componentId = fromPath;
    } else {
      componentId = components.isNotEmpty ? components.first.id : '';
    }

    final component = componentById[componentId];
    final requestedStory = query['story'];
    final isAllStories =
        requestedStory == morphixAllStoriesId && component != null;
    final story = isAllStories ? null : component?.storyById(requestedStory);
    final themeQuery = query['theme']?.toLowerCase();
    final isDark = themeQuery == 'dark'
        ? true
        : (themeQuery == 'light' ? false : (story?.defaultDark ?? false));
    final textScale = double.tryParse(query['textScale'] ?? '') ?? 1.0;
    final background = MorphixCanvasBackground.fromQuery(query['bg']);
    final parsedZoom = double.tryParse(query['zoom'] ?? '') ?? 1.0;
    final zoom = parsedZoom > 0 ? parsedZoom : 1.0;

    final rawBrand = query['brand']?.trim();
    String? brandId;
    if (themePresets.isNotEmpty) {
      if (rawBrand != null &&
          rawBrand.isNotEmpty &&
          themePresets.any((p) => p.id == rawBrand)) {
        brandId = rawBrand;
      } else {
        brandId = themePresets.first.id;
      }
    }

    return MorphixStageState(
      componentId: componentId,
      storyId: isAllStories
          ? morphixAllStoriesId
          : (story?.id ?? (requestedStory ?? 'default')),
      isDark: isDark,
      textScale: textScale,
      background: background,
      zoom: zoom,
      brandId: brandId,
    );
  }
}
