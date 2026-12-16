import 'dart:math' as math;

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

  /// Entry point for the generated catalog, including Flutter web multi-view.
  void run() {
    if (Uri.base.queryParameters['gallery'] == '1') {
      runWidget(_GalleryViews(this));
    } else {
      runApp(this);
    }
  }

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
          ? TickerMode(
              enabled: uri.queryParameters['pauseMotion'] != '1',
              child: uri.queryParameters['thumbnail'] == '1'
                  ? _thumbnail(
                      componentById[initialState.componentId], initialState)
                  : MorphixEmbedStage(
                      components: components,
                      componentById: componentById,
                      initialState: initialState,
                      lightTheme: lightTheme,
                      darkTheme: darkTheme,
                      themePresets: themePresets,
                      bridge: bridge,
                      captureMode: uri.queryParameters['morphixCapture'] == '1',
                    ),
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

  // Scale inside Flutter so a phone-sized page never needs a phone-sized
  // backing canvas in a small card. Keep the story's logical layout intact.
  Widget _thumbnail(MorphixComponent? component, MorphixStageState state) {
    final viewport = component?.viewport ??
        (component?.isPage == true ||
                component?.tags.contains('morphix:flow') == true
            ? const Size(390, 844)
            : null);
    final bounds = viewport == null
        ? const Size(390, 240)
        : Size(viewport.width + 48, viewport.height + 48);
    return LayoutBuilder(builder: (context, constraints) {
      final size = constraints.biggest;
      if (size.isEmpty) return const SizedBox.shrink();
      final scale =
          math.min(size.width / bounds.width, size.height / bounds.height);
      final logical = size / scale;
      return FittedBox(
        child: SizedBox.fromSize(
          size: logical,
          child: MediaQuery(
            data: MediaQuery.of(context).copyWith(size: logical),
            child: MorphixStageCanvas(
              component: component,
              story: component?.storyById(state.storyId),
              stageState: state,
              lightTheme: lightTheme,
              darkTheme: darkTheme,
              themePresets: themePresets,
            ),
          ),
        ),
      );
    });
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

class _GalleryViews extends StatefulWidget {
  const _GalleryViews(this.catalog);
  final MorphixApp catalog;

  @override
  State<_GalleryViews> createState() => _GalleryViewsState();
}

class _GalleryViewsState extends State<_GalleryViews>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // A resize or a newly visible card must not rebuild unrelated stories.
  final _views = <int, Widget>{};

  @override
  void didChangeMetrics() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final catalog = widget.catalog;
    final views = WidgetsBinding.instance.platformDispatcher.views;
    final ids = views.map((view) => view.viewId).toSet();
    _views.removeWhere((id, _) => !ids.contains(id));
    return ViewCollection(views: [
      for (final view in views)
        _views.putIfAbsent(
            view.viewId,
            () => View(
                  key: ValueKey(view.viewId),
                  view: view,
                  child: MorphixApp(
                    components: catalog.components,
                    lightTheme: catalog.lightTheme,
                    darkTheme: catalog.darkTheme,
                    themePresets: catalog.themePresets,
                    initialUri: galleryViewUri(view.viewId),
                  ),
                )),
    ]);
  }
}
