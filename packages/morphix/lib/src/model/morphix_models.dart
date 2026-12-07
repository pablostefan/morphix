// ignore: deprecated_member_use
import 'package:flutter/material.dart';

typedef MorphixWidgetBuilder = Widget Function(BuildContext context);

/// Converts any display string (e.g., `"Primary Action"`) into a URL-safe
/// snake_case identifier (`"primary_action"`).
String morphixSlugify(String input, {String fallback = 'default'}) {
  final lower = input.trim().toLowerCase();
  final replaced = lower.replaceAll(RegExp(r'[^a-z0-9]+'), '_');
  final trimmed = replaced.replaceAll(RegExp(r'^_+|_+$'), '');
  return trimmed.isEmpty ? fallback : trimmed;
}

/// Stage backdrop options synchronized between Morphix Studio and Flutter embed.
enum MorphixCanvasBackground {
  surface,
  light,
  dark,
  grid;

  static MorphixCanvasBackground fromQuery(String? value) {
    switch (value?.trim().toLowerCase()) {
      case 'light':
        return MorphixCanvasBackground.light;
      case 'dark':
        return MorphixCanvasBackground.dark;
      case 'grid':
        return MorphixCanvasBackground.grid;
      case 'surface':
      default:
        return MorphixCanvasBackground.surface;
    }
  }

  String get queryValue => name;

  String get label {
    switch (this) {
      case MorphixCanvasBackground.surface:
        return 'Tema';
      case MorphixCanvasBackground.light:
        return 'Claro';
      case MorphixCanvasBackground.dark:
        return 'Escuro';
      case MorphixCanvasBackground.grid:
        return 'Grid';
    }
  }
}

/// A single visual variant/state of a [MorphixComponent].
class MorphixStory {
  const MorphixStory({
    required this.id,
    required this.name,
    required this.builder,
    this.defaultDark = false,
  });

  final String id;
  final String name;
  final MorphixWidgetBuilder builder;
  final bool defaultDark;

  Map<String, dynamic> toManifestJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'defaultDark': defaultDark,
      };
}

/// A registered design system component and its preview stories.
class MorphixComponent {
  const MorphixComponent({
    required this.id,
    required this.title,
    required this.stories,
    this.description = '',
    this.category = 'General',
    this.tags = const <String>[],
    this.sourcePaths = const <String>[],
  }) : assert(stories.length > 0, 'MorphixComponent requires at least one story.');

  final String id;
  final String title;
  final String description;
  final String category;
  final List<String> tags;
  final List<String> sourcePaths;
  final List<MorphixStory> stories;

  MorphixStory storyById(String? storyId) {
    if (storyId == null || storyId.isEmpty) {
      return stories.first;
    }
    final normalized = morphixSlugify(storyId);
    for (final story in stories) {
      if (story.id == storyId || story.id == normalized) {
        return story;
      }
    }
    return stories.first;
  }

  Map<String, dynamic> toManifestJson() => <String, dynamic>{
        'id': id,
        'title': title,
        'description': description,
        'category': category,
        'tags': tags,
        'sourcePaths': sourcePaths,
        'stories': stories.map((story) => story.toManifestJson()).toList(),
      };
}

/// Active rendering parameters applied to the component stage.
class MorphixStageState {
  MorphixStageState({
    required this.componentId,
    required this.storyId,
    this.isDark = false,
    double textScale = 1.0,
    this.background = MorphixCanvasBackground.surface,
    double zoom = 1.0,
  })  : textScale = textScale.clamp(0.5, 3.0).toDouble(),
        zoom = zoom.clamp(0.5, 2.5).toDouble();

  final String componentId;
  final String storyId;
  final bool isDark;
  final double textScale;
  final MorphixCanvasBackground background;
  final double zoom;

  MorphixStageState copyWith({
    String? componentId,
    String? storyId,
    bool? isDark,
    double? textScale,
    MorphixCanvasBackground? background,
    double? zoom,
  }) {
    return MorphixStageState(
      componentId: componentId ?? this.componentId,
      storyId: storyId ?? this.storyId,
      isDark: isDark ?? this.isDark,
      textScale: textScale ?? this.textScale,
      background: background ?? this.background,
      zoom: zoom ?? this.zoom,
    );
  }
}
