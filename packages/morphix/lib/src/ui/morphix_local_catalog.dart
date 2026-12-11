// Flutter 3.24 requires APIs deprecated by newer Flutter versions.
// ignore_for_file: deprecated_member_use

import 'dart:convert';

import 'package:flutter/material.dart';

import '../bridge/morphix_bridge.dart';
import '../model/morphix_knobs.dart';
import '../model/morphix_models.dart';
import 'morphix_stage_canvas.dart';

enum _LocalViewportPreset {
  auto('Auto', null),
  mobile('Mobile 375×667', Size(375, 667)),
  tablet('Tablet 768×1024', Size(768, 1024)),
  desktop('Desktop 1280×800', Size(1280, 800));

  const _LocalViewportPreset(this.label, this.size);

  final String label;
  final Size? size;
}

/// Interactive developer catalog rendered when running standalone (`flutter run`)
/// without `?embed=1`.
class MorphixLocalCatalog extends StatefulWidget {
  const MorphixLocalCatalog({
    required this.title,
    required this.components,
    required this.componentById,
    required this.initialState,
    this.lightTheme,
    this.darkTheme,
    this.themePresets = const <MorphixThemePreset>[],
    this.bridge,
    super.key,
  });

  final String title;
  final List<MorphixComponent> components;
  final Map<String, MorphixComponent> componentById;
  final MorphixStageState initialState;
  final ThemeData? lightTheme;
  final ThemeData? darkTheme;
  final List<MorphixThemePreset> themePresets;
  final MorphixBridge? bridge;

  @override
  State<MorphixLocalCatalog> createState() => _MorphixLocalCatalogState();
}

class _MorphixLocalCatalogState extends State<MorphixLocalCatalog> {
  late final MorphixBridge _bridge;
  late final bool _ownsBridge;
  late MorphixStageState _state;
  String _searchQuery = '';
  _LocalViewportPreset _viewport = _LocalViewportPreset.auto;
  List<MorphixKnobDescriptor> _discoveredKnobs =
      const <MorphixKnobDescriptor>[];
  String _knobsSignature = '';

  @override
  void initState() {
    super.initState();
    _ownsBridge = widget.bridge == null;
    _bridge = widget.bridge ?? MorphixBridge();
    _state = widget.initialState;
  }

  @override
  void dispose() {
    if (_ownsBridge) {
      _bridge.dispose();
    }
    super.dispose();
  }

  void _selectComponent(MorphixComponent component, {String? storyId}) {
    final isAll = storyId == morphixAllStoriesId;
    final story = isAll ? null : component.storyById(storyId);
    final nextStoryId = isAll ? morphixAllStoriesId : story!.id;

    setState(() {
      _state = _state.copyWith(
        componentId: component.id,
        storyId: nextStoryId,
        isDark: (story?.defaultDark ?? false) ? true : _state.isDark,
        knobValues: const <String, dynamic>{},
      );
    });
    _bridge.replaceUrlQuery(<String, String>{
      'component': component.id,
      'story': nextStoryId,
    });
  }

  void _selectStoryId(MorphixComponent component, String storyId) {
    final isAll = storyId == morphixAllStoriesId;
    final story = isAll ? null : component.storyById(storyId);
    final nextStoryId = isAll ? morphixAllStoriesId : story!.id;

    setState(() {
      _state = _state.copyWith(
        storyId: nextStoryId,
        isDark: (story?.defaultDark ?? false) ? true : _state.isDark,
        knobValues: const <String, dynamic>{},
      );
    });
    _bridge.replaceUrlQuery(<String, String>{
      'component': _state.componentId,
      'story': nextStoryId,
    });
  }

  void _onKnobsDiscovered(List<MorphixKnobDescriptor> descriptors) {
    final sig = jsonEncode(descriptors.map((d) => d.toJson()).toList());
    if (sig == _knobsSignature || !mounted) {
      return;
    }
    setState(() {
      _knobsSignature = sig;
      _discoveredKnobs = descriptors;
    });
  }

  void _onInvalidKnobs(String? message, Map<String, dynamic>? revertTo) {
    if (!mounted || message == null) {
      return;
    }
    if (revertTo != null) {
      setState(() => _state = _state.copyWith(knobValues: revertTo));
    }
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Combinação inválida: $message'),
          duration: const Duration(seconds: 4),
        ),
      );
  }

  void _updateKnobValue(String id, dynamic value) {
    final nextValues = Map<String, dynamic>.from(_state.knobValues);
    nextValues[id] = value;
    setState(() {
      _state = _state.copyWith(knobValues: nextValues);
    });
  }

  void _resetKnobs() {
    setState(() {
      _state = _state.copyWith(knobValues: const <String, dynamic>{});
    });
  }

  List<MorphixComponent> get _filteredComponents {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) {
      return widget.components;
    }
    return widget.components.where((component) {
      if (component.title.toLowerCase().contains(q) ||
          component.id.toLowerCase().contains(q) ||
          component.category.toLowerCase().contains(q) ||
          component.description.toLowerCase().contains(q)) {
        return true;
      }
      return component.tags.any((tag) => tag.toLowerCase().contains(q));
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final selected =
        widget.componentById[_state.componentId] ??
        (widget.components.isNotEmpty ? widget.components.first : null);
    final isAllStories = _state.storyId == morphixAllStoriesId;
    final selectedStory = selected == null
        ? null
        : (isAllStories
              ? selected.stories.first
              : selected.storyById(_state.storyId));

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 880;
        final showKnobsAside =
            constraints.maxWidth >= 1120 &&
            _discoveredKnobs.isNotEmpty &&
            !isAllStories;
        final sidebar = _buildSidebar(closeDrawerOnSelect: !isWide);

        return Scaffold(
          appBar: AppBar(
            title: Row(
              children: [
                const Icon(Icons.layers_rounded, size: 20),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    selected == null
                        ? widget.title
                        : '${widget.title} · ${selected.title}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            actions: [
              _EnvironmentToolbar(
                state: _state,
                viewport: _viewport,
                themePresets: widget.themePresets,
                onStateChanged: (next) => setState(() => _state = next),
                onViewportChanged: (next) => setState(() => _viewport = next),
              ),
              const SizedBox(width: 8),
            ],
          ),
          drawer: isWide ? null : Drawer(child: SafeArea(child: sidebar)),
          body: Row(
            children: [
              if (isWide)
                SizedBox(
                  width: 280,
                  child: Material(
                    color: Theme.of(context).colorScheme.surfaceContainerLow,
                    child: sidebar,
                  ),
                ),
              if (isWide) const VerticalDivider(width: 1),
              Expanded(
                child: selected == null || selectedStory == null
                    ? const Center(
                        child: Text(
                          'Nenhum componente registrado no catálogo.',
                        ),
                      )
                    : _buildWorkspace(
                        context,
                        selected,
                        selectedStory,
                        isAllStories: isAllStories,
                        showBottomKnobs:
                            !showKnobsAside &&
                            _discoveredKnobs.isNotEmpty &&
                            !isAllStories,
                      ),
              ),
              if (showKnobsAside) ...[
                const VerticalDivider(width: 1),
                SizedBox(
                  width: 280,
                  child: _LocalKnobsPanel(
                    knobs: _discoveredKnobs,
                    onChanged: _updateKnobValue,
                    onReset: _resetKnobs,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildSidebar({required bool closeDrawerOnSelect}) {
    final filtered = _filteredComponents;
    final grouped = <String, List<MorphixComponent>>{};
    for (final component in filtered) {
      grouped
          .putIfAbsent(component.category, () => <MorphixComponent>[])
          .add(component);
    }
    final categories = grouped.keys.toList()..sort();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          child: TextField(
            key: const Key('morphix-sidebar-search'),
            decoration: const InputDecoration(
              hintText: 'Buscar componente...',
              prefixIcon: Icon(Icons.search, size: 18),
              isDense: true,
              border: OutlineInputBorder(),
            ),
            onChanged: (value) => setState(() => _searchQuery = value),
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('Nenhum componente encontrado.'),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  children: [
                    for (final category in categories) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 10, 10, 4),
                        child: Text(
                          category.toUpperCase(),
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                letterSpacing: 0.8,
                                fontWeight: FontWeight.w700,
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                        ),
                      ),
                      for (final component in grouped[category]!)
                        _ComponentNavTile(
                          key: Key('morphix-nav-${component.id}'),
                          component: component,
                          isSelected: component.id == _state.componentId,
                          onTap: () {
                            _selectComponent(component);
                            if (closeDrawerOnSelect &&
                                Navigator.of(context).canPop()) {
                              Navigator.of(context).pop();
                            }
                          },
                        ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildWorkspace(
    BuildContext context,
    MorphixComponent component,
    MorphixStory story, {
    required bool isAllStories,
    required bool showBottomKnobs,
  }) {
    final theme = Theme.of(context);
    final viewportSize = _viewport.size;
    final activeStoryId = isAllStories ? morphixAllStoriesId : story.id;
    final effectiveState = _state.copyWith(storyId: activeStoryId);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            border: Border(
              bottom: BorderSide(color: theme.colorScheme.outlineVariant),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  Text(
                    component.title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      component.id,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                  if (component.figmaUrl != null &&
                      component.figmaUrl!.isNotEmpty)
                    Tooltip(
                      message: component.figmaUrl!,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'Figma',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onPrimaryContainer,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              if (component.description.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  component.description,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final candidate in component.stories)
                    ChoiceChip(
                      key: Key('morphix-story-${candidate.id}'),
                      label: Text(candidate.name),
                      selected: !isAllStories && candidate.id == story.id,
                      onSelected: (_) =>
                          _selectStoryId(component, candidate.id),
                    ),
                  if (component.stories.length > 1)
                    ChoiceChip(
                      key: const Key('morphix-story-__all__'),
                      label: Text('Todas (${component.stories.length})'),
                      selected: isAllStories,
                      onSelected: (_) =>
                          _selectStoryId(component, morphixAllStoriesId),
                    ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: Container(
            color: theme.colorScheme.surfaceContainerLowest,
            padding: const EdgeInsets.all(16),
            child: Center(
              child: viewportSize == null
                  ? DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: theme.colorScheme.outlineVariant,
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: MorphixStageCanvas(
                          component: component,
                          story: story,
                          stageState: effectiveState,
                          lightTheme: widget.lightTheme,
                          darkTheme: widget.darkTheme,
                          themePresets: widget.themePresets,
                          onKnobsDiscovered: _onKnobsDiscovered,
                          onInvalidKnobs: _onInvalidKnobs,
                        ),
                      ),
                    )
                  : SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Text(
                                '${viewportSize.width.toInt()} × ${viewportSize.height.toInt()}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontFamily: 'monospace',
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                            SizedBox(
                              width: viewportSize.width,
                              height: viewportSize.height,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: theme.colorScheme.outline,
                                    width: 1.5,
                                  ),
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(13),
                                  child: MorphixStageCanvas(
                                    component: component,
                                    story: story,
                                    stageState: effectiveState,
                                    lightTheme: widget.lightTheme,
                                    darkTheme: widget.darkTheme,
                                    themePresets: widget.themePresets,
                                    onKnobsDiscovered: _onKnobsDiscovered,
                                    onInvalidKnobs: _onInvalidKnobs,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
          ),
        ),
        if (showBottomKnobs)
          SizedBox(
            height: 220,
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(color: theme.colorScheme.outlineVariant),
                ),
              ),
              child: _LocalKnobsPanel(
                knobs: _discoveredKnobs,
                onChanged: _updateKnobValue,
                onReset: _resetKnobs,
              ),
            ),
          ),
      ],
    );
  }
}

class _LocalKnobsPanel extends StatelessWidget {
  const _LocalKnobsPanel({
    required this.knobs,
    required this.onChanged,
    required this.onReset,
  });

  final List<MorphixKnobDescriptor> knobs;
  final void Function(String id, dynamic value) onChanged;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerLow,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Knobs (${knobs.length})',
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton(onPressed: onReset, child: const Text('Resetar')),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.all(14),
              itemCount: knobs.length,
              separatorBuilder: (_, __) => const SizedBox(height: 14),
              itemBuilder: (context, index) {
                final knob = knobs[index];
                switch (knob.type) {
                  case MorphixKnobType.text:
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(knob.label, style: theme.textTheme.labelMedium),
                        const SizedBox(height: 6),
                        TextFormField(
                          key: ValueKey('local-knob-${knob.id}'),
                          initialValue: knob.value.toString(),
                          decoration: const InputDecoration(
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (v) => onChanged(knob.id, v),
                        ),
                      ],
                    );
                  case MorphixKnobType.boolean:
                    final current = knob.value == true;
                    return SwitchListTile(
                      key: Key('local-knob-${knob.id}'),
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(
                        knob.label,
                        style: theme.textTheme.labelMedium,
                      ),
                      value: current,
                      onChanged: (v) => onChanged(knob.id, v),
                    );
                  case MorphixKnobType.number:
                    final min = knob.min ?? 0;
                    final max = knob.max ?? 100;
                    final val = (knob.value as num).toDouble().clamp(min, max);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                knob.label,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelMedium,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              val.toStringAsFixed(1),
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontFamily: 'monospace',
                              ),
                            ),
                          ],
                        ),
                        Slider(
                          key: Key('local-knob-${knob.id}'),
                          min: min,
                          max: max,
                          value: val,
                          onChanged: (v) => onChanged(knob.id, v),
                        ),
                      ],
                    );
                  case MorphixKnobType.options:
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(knob.label, style: theme.textTheme.labelMedium),
                        const SizedBox(height: 6),
                        DropdownButtonFormField<String>(
                          key: Key('local-knob-${knob.id}'),
                          value: knob.value.toString(),
                          isDense: true,
                          decoration: const InputDecoration(
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          items: [
                            for (final opt in knob.options)
                              DropdownMenuItem(value: opt, child: Text(opt)),
                          ],
                          onChanged: (v) {
                            if (v != null) onChanged(knob.id, v);
                          },
                        ),
                      ],
                    );
                }
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ComponentNavTile extends StatelessWidget {
  const _ComponentNavTile({
    required this.component,
    required this.isSelected,
    required this.onTap,
    super.key,
  });

  final MorphixComponent component;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Material(
        color: isSelected
            ? theme.colorScheme.primaryContainer.withOpacity(0.55)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        component.title,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: isSelected
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                      Text(
                        component.id,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontFamily: 'monospace',
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${component.stories.length}',
                    style: theme.textTheme.labelSmall,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EnvironmentToolbar extends StatelessWidget {
  const _EnvironmentToolbar({
    required this.state,
    required this.viewport,
    required this.themePresets,
    required this.onStateChanged,
    required this.onViewportChanged,
  });

  final MorphixStageState state;
  final _LocalViewportPreset viewport;
  final List<MorphixThemePreset> themePresets;
  final ValueChanged<MorphixStageState> onStateChanged;
  final ValueChanged<_LocalViewportPreset> onViewportChanged;

  @override
  Widget build(BuildContext context) {
    final activePreset = themePresets.length > 1
        ? themePresets.firstWhere(
            (p) => p.id == state.brandId,
            orElse: () => themePresets.first,
          )
        : null;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (activePreset != null)
          PopupMenuButton<String>(
            key: const Key('morphix-brand-selector'),
            tooltip: 'Marca / Tema',
            initialValue: activePreset.id,
            onSelected: (brandId) =>
                onStateChanged(state.copyWith(brandId: brandId)),
            itemBuilder: (_) => [
              for (final preset in themePresets)
                PopupMenuItem<String>(
                  key: Key('morphix-brand-${preset.id}'),
                  value: preset.id,
                  child: Text(preset.name),
                ),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.palette_outlined, size: 17),
                  const SizedBox(width: 4),
                  Text(activePreset.name),
                ],
              ),
            ),
          ),
        IconButton(
          key: const Key('morphix-toggle-theme'),
          tooltip: state.isDark ? 'Tema claro' : 'Tema escuro',
          onPressed: () =>
              onStateChanged(state.copyWith(isDark: !state.isDark)),
          icon: Icon(
            state.isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
          ),
        ),
        PopupMenuButton<double>(
          tooltip: 'Escala de texto',
          initialValue: state.textScale,
          onSelected: (value) =>
              onStateChanged(state.copyWith(textScale: value)),
          itemBuilder: (_) => const [
            PopupMenuItem(value: 1.0, child: Text('Texto 1.0x')),
            PopupMenuItem(value: 1.25, child: Text('Texto 1.25x')),
            PopupMenuItem(value: 1.5, child: Text('Texto 1.5x')),
            PopupMenuItem(value: 2.0, child: Text('Texto 2.0x')),
          ],
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Text('${state.textScale}x'),
          ),
        ),
        PopupMenuButton<MorphixCanvasBackground>(
          tooltip: 'Fundo do palco',
          initialValue: state.background,
          onSelected: (value) =>
              onStateChanged(state.copyWith(background: value)),
          itemBuilder: (_) => [
            for (final bg in MorphixCanvasBackground.values)
              PopupMenuItem(value: bg, child: Text('Fundo: ${bg.label}')),
          ],
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Icon(Icons.grid_on_rounded, size: 18),
          ),
        ),
        PopupMenuButton<_LocalViewportPreset>(
          tooltip: 'Viewport',
          initialValue: viewport,
          onSelected: onViewportChanged,
          itemBuilder: (_) => [
            for (final preset in _LocalViewportPreset.values)
              PopupMenuItem(value: preset, child: Text(preset.label)),
          ],
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Icon(Icons.devices_rounded, size: 18),
          ),
        ),
      ],
    );
  }
}
