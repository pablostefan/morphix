// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../bridge/morphix_bridge.dart';
import '../model/morphix_models.dart';
import 'morphix_stage_canvas.dart';

/// Minimal chromeless stage displayed inside Morphix Studio iframes (`?embed=1`).
class MorphixEmbedStage extends StatefulWidget {
  const MorphixEmbedStage({
    required this.components,
    required this.componentById,
    required this.initialState,
    this.lightTheme,
    this.darkTheme,
    this.bridge,
    super.key,
  });

  final List<MorphixComponent> components;
  final Map<String, MorphixComponent> componentById;
  final MorphixStageState initialState;
  final ThemeData? lightTheme;
  final ThemeData? darkTheme;
  final MorphixBridge? bridge;

  @override
  State<MorphixEmbedStage> createState() => _MorphixEmbedStageState();
}

class _MorphixEmbedStageState extends State<MorphixEmbedStage> {
  late final MorphixBridge _bridge;
  late final bool _ownsBridge;
  late MorphixStageState _state;

  @override
  void initState() {
    super.initState();
    _ownsBridge = widget.bridge == null;
    _bridge = widget.bridge ?? MorphixBridge();
    _state = widget.initialState;
    _bridge.listen(_handleStudioMessage);
    _scheduleReadyNotification();
  }

  @override
  void dispose() {
    if (_ownsBridge) {
      _bridge.dispose();
    }
    super.dispose();
  }

  void _handleStudioMessage(Map<String, dynamic> message) {
    final type = message['type'];
    if (type == 'ping') {
      _sendReady();
      return;
    }
    if (type != 'sync') {
      return;
    }

    final nextComponentId = message['componentId'] is String
        ? message['componentId'] as String
        : _state.componentId;
    final component = widget.componentById[nextComponentId];

    final requestedStoryId = message['storyId'] is String
        ? message['storyId'] as String
        : _state.storyId;
    final nextStory = component?.storyById(requestedStoryId);

    final themeValue = message['theme'];
    final nextIsDark = themeValue is String
        ? themeValue.toLowerCase() == 'dark'
        : _state.isDark;

    final rawScale = message['textScale'];
    final nextScale = rawScale is num
        ? rawScale.toDouble()
        : (rawScale is String ? double.tryParse(rawScale) : null) ??
            _state.textScale;

    final rawBg = message['bg'];
    final nextBg = rawBg is String
        ? MorphixCanvasBackground.fromQuery(rawBg)
        : _state.background;

    final rawZoom = message['zoom'];
    final nextZoom = rawZoom is num
        ? rawZoom.toDouble()
        : (rawZoom is String ? double.tryParse(rawZoom) : null) ?? _state.zoom;

    if (!mounted) {
      return;
    }

    setState(() {
      _state = _state.copyWith(
        componentId: nextComponentId,
        storyId: nextStory?.id ?? requestedStoryId,
        isDark: nextIsDark,
        textScale: nextScale,
        background: nextBg,
        zoom: nextZoom,
      );
    });
    _scheduleReadyNotification();
  }

  void _scheduleReadyNotification() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      _sendReady();
    });
  }

  void _sendReady() {
    final component = widget.componentById[_state.componentId];
    final story = component?.storyById(_state.storyId);
    _bridge.postReady(<String, dynamic>{
      'type': 'ready',
      'componentId': _state.componentId,
      'storyId': story?.id ?? _state.storyId,
      'found': component != null,
      'components': widget.components.map((c) => c.toManifestJson()).toList(),
    });
  }

  @override
  Widget build(BuildContext context) {
    final component = widget.componentById[_state.componentId];
    final story = component?.storyById(_state.storyId);
    final effectiveState = story == null
        ? _state
        : _state.copyWith(storyId: story.id);

    return Scaffold(
      body: MorphixStageCanvas(
        component: component,
        story: story,
        stageState: effectiveState,
        lightTheme: widget.lightTheme,
        darkTheme: widget.darkTheme,
      ),
    );
  }
}
