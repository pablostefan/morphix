import 'dart:convert';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../bridge/morphix_bridge.dart';
import '../model/morphix_knobs.dart';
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
    this.themePresets = const <MorphixThemePreset>[],
    this.bridge,
    this.captureMode = false,
    super.key,
  });

  final List<MorphixComponent> components;
  final Map<String, MorphixComponent> componentById;
  final MorphixStageState initialState;
  final ThemeData? lightTheme;
  final ThemeData? darkTheme;
  final List<MorphixThemePreset> themePresets;
  final MorphixBridge? bridge;
  final bool captureMode;

  @override
  State<MorphixEmbedStage> createState() => _MorphixEmbedStageState();
}

class _MorphixEmbedStageState extends State<MorphixEmbedStage> {
  late final MorphixBridge _bridge;
  late final bool _ownsBridge;
  void Function(FlutterErrorDetails details)? _previousFlutterErrorHandler;
  void Function(FlutterErrorDetails details)? _captureFlutterErrorHandler;
  bool _renderErrorSent = false;
  late MorphixStageState _state;
  List<MorphixKnobDescriptor> _discoveredKnobs =
      const <MorphixKnobDescriptor>[];
  String _lastKnobsSchemaSignature = '';
  Size? _contentSize;
  String? _invalidMessage;
  Map<String, dynamic>? _lastInvalidRevert;

  @override
  void initState() {
    super.initState();
    _ownsBridge = widget.bridge == null;
    _bridge = widget.bridge ?? MorphixBridge();
    _state = widget.initialState;
    if (widget.captureMode) {
      _previousFlutterErrorHandler = FlutterError.onError;
      _captureFlutterErrorHandler = (details) {
        if (!_renderErrorSent && mounted) {
          _renderErrorSent = true;
          _bridge.postReady(<String, dynamic>{
            'type': 'renderError',
            'code': 'flutter_render_error',
            'componentId': _state.componentId,
            'storyId': _state.storyId,
            'theme': _state.isDark ? 'dark' : 'light',
          });
        }
        final previous = _previousFlutterErrorHandler;
        if (previous != null) {
          previous(details);
        } else {
          FlutterError.presentError(details);
        }
      };
      FlutterError.onError = _captureFlutterErrorHandler;
    }
    _bridge.listen(_handleStudioMessage);
    _scheduleReadyNotification();
  }

  @override
  void dispose() {
    final captureHandler = _captureFlutterErrorHandler;
    if (captureHandler != null &&
        identical(FlutterError.onError, captureHandler)) {
      FlutterError.onError = _previousFlutterErrorHandler;
    }
    if (_ownsBridge) {
      _bridge.dispose();
    }
    super.dispose();
  }

  String? _resolveBrandId(String? requested) {
    if (widget.themePresets.isEmpty) {
      return null;
    }
    final trimmed = requested?.trim();
    if (trimmed != null &&
        trimmed.isNotEmpty &&
        widget.themePresets.any((p) => p.id == trimmed)) {
      return trimmed;
    }
    if (_state.brandId != null &&
        widget.themePresets.any((p) => p.id == _state.brandId)) {
      return _state.brandId;
    }
    return widget.themePresets.first.id;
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
    final bool isAllStories =
        requestedStoryId == morphixAllStoriesId && component != null;
    final nextStory = isAllStories
        ? null
        : component?.storyById(requestedStoryId);
    final resolvedStoryId = isAllStories
        ? morphixAllStoriesId
        : (nextStory?.id ?? requestedStoryId);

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
    final parsedZoom = rawZoom is num
        ? rawZoom.toDouble()
        : (rawZoom is String ? double.tryParse(rawZoom) : null) ?? _state.zoom;
    final nextZoom = parsedZoom > 0
        ? parsedZoom.clamp(0.25, 4.0).toDouble()
        : 1.0;

    final rawBrand = message['brand'];
    final nextBrandId = _resolveBrandId(rawBrand is String ? rawBrand : null);

    final componentOrStoryChanged =
        nextComponentId != _state.componentId ||
        resolvedStoryId != _state.storyId;
    final renderSelectionChanged =
        componentOrStoryChanged || nextIsDark != _state.isDark;
    if (componentOrStoryChanged) {
      _invalidMessage = null;
      _lastInvalidRevert = null;
    }
    if (renderSelectionChanged) {
      _renderErrorSent = false;
    }

    Map<String, dynamic> nextKnobValues;
    final rawKnobs = message['knobs'];
    if (rawKnobs is Map) {
      nextKnobValues = Map<String, dynamic>.from(rawKnobs);
    } else if (componentOrStoryChanged) {
      nextKnobValues = const <String, dynamic>{};
    } else {
      nextKnobValues = _state.knobValues;
    }

    if (!mounted) {
      return;
    }

    setState(() {
      _state = _state.copyWith(
        componentId: nextComponentId,
        storyId: resolvedStoryId,
        isDark: nextIsDark,
        textScale: nextScale,
        background: nextBg,
        zoom: nextZoom,
        knobValues: nextKnobValues,
        brandId: nextBrandId,
        clearBrandId: nextBrandId == null,
      );
    });
    _scheduleReadyNotification();
  }

  static Object? _finiteOrNull(Object? value) =>
      value is num && !value.isFinite ? null : value;

  void _onKnobsDiscovered(List<MorphixKnobDescriptor> descriptors) {
    final schemaSig = jsonEncode(<String, dynamic>{
      'componentId': _state.componentId,
      'storyId': _state.storyId,
      'knobs': descriptors
          .map(
            (d) => <String, dynamic>{
              'id': d.id,
              'label': d.label,
              'type': d.type.name,
              'defaultValue': _finiteOrNull(d.defaultValue),
              'min': _finiteOrNull(d.min),
              'max': _finiteOrNull(d.max),
              'step': _finiteOrNull(d.step),
              'options': d.options,
            },
          )
          .toList(),
    });

    _discoveredKnobs = descriptors;
    if (schemaSig != _lastKnobsSchemaSignature) {
      _lastKnobsSchemaSignature = schemaSig;
      _sendReady();
    }
  }

  void _onInvalidKnobs(String? message, Map<String, dynamic>? revertTo) {
    if (!mounted) {
      return;
    }
    // Keep the stage on the last valid values; the Studio reverts its knob
    // and shows the message (it is part of the next ready message).
    if (message != null && revertTo != null) {
      setState(() => _state = _state.copyWith(knobValues: revertTo));
    }
    _invalidMessage = message;
    _lastInvalidRevert = revertTo;
    _sendReady();
  }

  void _onContentSize(Size size) {
    if (!size.width.isFinite || !size.height.isFinite) {
      return;
    }
    final rounded = Size(
      size.width.roundToDouble(),
      size.height.roundToDouble(),
    );
    if (_contentSize == rounded || !mounted) {
      return;
    }
    _contentSize = rounded;
    _sendReady();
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
    final isAllStories = _state.storyId == morphixAllStoriesId;
    final story = isAllStories ? null : component?.storyById(_state.storyId);
    final resolvedBrand = _resolveBrandId(_state.brandId);
    _bridge.postReady(<String, dynamic>{
      'type': 'ready',
      'componentId': _state.componentId,
      'storyId': isAllStories
          ? morphixAllStoriesId
          : (story?.id ?? _state.storyId),
      'found': component != null,
      'theme': _state.isDark ? 'dark' : 'light',
      if (resolvedBrand != null) 'brand': resolvedBrand,
      'brands': widget.themePresets.map((p) => p.toJson()).toList(),
      'knobs': _discoveredKnobs.map((k) => k.toJson()).toList(),
      if (_invalidMessage != null)
        'invalid': <String, dynamic>{
          'message': _invalidMessage,
          if (_lastInvalidRevert != null) 'revertKnobs': _lastInvalidRevert,
        },
      if (_contentSize != null && !isAllStories) ...<String, dynamic>{
        'contentWidth': _contentSize!.width,
        'contentHeight': _contentSize!.height,
      },
    });
  }

  @override
  Widget build(BuildContext context) {
    final component = widget.componentById[_state.componentId];
    final isAllStories = _state.storyId == morphixAllStoriesId;
    final story = component == null
        ? null
        : (isAllStories
              ? component.stories.first
              : component.storyById(_state.storyId));
    final effectiveStoryId = isAllStories
        ? morphixAllStoriesId
        : (story?.id ?? _state.storyId);
    final effectiveState = _state.copyWith(storyId: effectiveStoryId);

    return Scaffold(
      body: MorphixStageCanvas(
        component: component,
        story: story,
        stageState: effectiveState,
        lightTheme: widget.lightTheme,
        darkTheme: widget.darkTheme,
        themePresets: widget.themePresets,
        onKnobsDiscovered: _onKnobsDiscovered,
        onContentSize: _onContentSize,
        onInvalidKnobs: _onInvalidKnobs,
      ),
    );
  }
}
