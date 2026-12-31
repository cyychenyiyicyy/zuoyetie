import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../application/providers/plugin_controller.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../domain/entities/extension_scene.dart';
import '../../../domain/entities/homework_db.dart';
import '../../../domain/entities/plugin_models.dart';
import '../board/subject_card.dart';
import 'extension_surface.dart';

extension on ColorScheme {
  Map<String, Color> get toSceneColors => {
    'primary': primary,
    'onPrimary': onPrimary,
    'surface': surface,
    'onSurface': onSurface,
    'outline': outline,
    'error': error,
  };
}

typedef ScenePlugin = ZuoyetiePluginManifest;

Fields sceneInputs(
  ScenePlugin plugin,
  PluginRegistryState state,
  HomeworkDb db,
  String date,
) {
  final entries = db.dayMap(date);
  final weather = state.plugins
      .where((p) => p.id == 'official.classroom-weather')
      .firstOrNull;
  final config = weather == null
      ? const <String, dynamic>{}
      : state.settingsFor(weather);
  return {
    'date': date,
    'reduce': db.prefs.reduceMotion ? 1 : 0,
    if (plugin.hasPermission('homework:read')) ...{
      'total': db.totalCountForDate(date),
      for (final e in entries.entries) ...{
        'count.${e.key}': e.value.length,
        'tasks.${e.key}': e.value
            .take(10)
            .map((i) => '${i.book} ${i.detail}')
            .join(' · ')
            .characters
            .take(128)
            .toString(),
      },
    },
    if (plugin.hasPermission('subjects:read'))
      for (final subject in db.allSubjects)
        'subject.${subject.id}': subject.name,
    if (plugin.hasPermission('theme:read')) 'class': db.control.className,
    if (plugin.hasPermission('settings:read')) ...{
      'weather': config['weatherText'] ?? '',
      'temperature': config['temperature'] ?? '',
      'skin': db.prefs.theme,
    },
    if (plugin.hasPermission('settings:register'))
      for (final setting in plugin.settings)
        'settings.${setting.key}': state.settingsFor(plugin)[setting.key],
    if (plugin.hasPermission('storage:kv'))
      for (final e in state.storageFor(plugin).entries)
        if (e.value is String || e.value is num || e.value is bool)
          'kv.${e.key}': e.value,
  };
}

List<Rect>? resolveSceneLayout(
  ExtensionScene scene,
  Fields inputs,
  int count,
  Size size,
) {
  if (size.width < 840 || size.height < 400) return null;
  final rule = scene.layouts
      .where((r) => count >= (r['min'] as int) && count <= (r['max'] as int))
      .firstOrNull;
  if (rule == null) return null;
  final result = <Rect>[];
  final scope = scene.scope({
    ...inputs,
    'count': count,
    'width': size.width,
    'height': size.height,
  });
  for (var i = 0; i < count + (rule['stage'] == null ? 0 : 1); i++) {
    scope.values['i'] = i;
    final b = sceneBox(rule[i < count ? 'card' : 'stage'], scope);
    if (b.left < 0 ||
        b.top < 0 ||
        b.right > 1.00001 ||
        b.bottom > 1.00001 ||
        b.width * size.width < 170 ||
        b.height * size.height < 90 ||
        result.any((r) => r.deflate(.0001).overlaps(b))) {
      return null;
    }
    result.add(b);
  }
  return result;
}

/// Host cards remain live and retain their editor, selection, and policy.
class ExtensionBoard extends StatefulWidget {
  const ExtensionBoard({
    super.key,
    required this.registry,
    required this.controller,
    required this.db,
    required this.date,
    required this.scale,
    required this.open,
    required this.readOnly,
    required this.fallback,
    this.hot,
    this.switchView,
    this.filtered,
  });
  final PluginRegistryState registry;
  final PluginController controller;
  final HomeworkDb db;
  final String date;
  final String? hot;
  final double scale;
  final ValueChanged<String> open;
  final VoidCallback? switchView;
  final bool readOnly;
  final Widget fallback;
  final Widget Function(HomeworkDb db, String? hot)? filtered;
  @override
  State<ExtensionBoard> createState() => _ExtensionBoardState();
}

class _ExtensionBoardState extends State<ExtensionBoard> {
  final failed = <ExtensionScene>{};
  @override
  void didUpdateWidget(ExtensionBoard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final active = widget.registry.activeExtensions;
    failed.removeWhere((e) => !active.any((p) => p.extension == e));
    if (!active.any((p) => p.approvalKey == owner) ||
        widget.date != oldWidget.date) {
      owner = filter = hot = null;
    }
    if (!active.contains(panel?.plugin)) panel = null;
  }

  String? hot, filter, owner;
  ({ScenePlugin plugin, Fields view})? panel;
  void _fail(ScenePlugin plugin) {
    if (!mounted) return;
    setState(() {
      failed.add(plugin.extension!);
      panel = null;
      filter = null;
      hot = null;
    });
  }

  void _act(ScenePlugin plugin, String action, String key, dynamic value) {
    if (!mounted ||
        !widget.registry.activeExtensions.contains(plugin) ||
        !plugin.hasPermission(ExtensionScene.actions[action] ?? '')) {
      return;
    }
    final id = value.toString();
    final subject = widget.db.dayMap(widget.date).containsKey(id);
    switch (action) {
      case 'set':
        if ((value is num && value.isFinite || value is String) &&
            id.length <= 256) {
          final next = {...widget.registry.storageFor(plugin), key: value};
          if (next.length <= 32) {
            widget.controller.updatePluginStorage(plugin.id, key, value);
          }
        }
      case 'open':
        if (subject && !widget.readOnly) widget.open(id);
      case 'view':
        if (!widget.readOnly && id == 'checkin') widget.switchView?.call();
      case 'highlight':
      case 'filter':
        setState(() {
          owner = plugin.approvalKey;
          if (action == 'filter') {
            filter = subject && filter != id ? id : null;
          } else {
            hot = subject && hot != id ? id : null;
          }
        });
      case 'modal':
      case 'page':
        final spec = plugin.extension!.views
            .where((v) => v['slot'] == action && v['id'] == id)
            .firstOrNull;
        if (spec != null) setState(() => panel = (plugin: plugin, view: spec));
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.registry.activeExtensions
        .where((p) => !failed.contains(p.extension))
        .toList();
    if (active.isEmpty) return widget.fallback;
    final inputs = {
      for (final p in active)
        p: {
          ...sceneInputs(p, widget.registry, widget.db, widget.date),
          if (p.hasPermission('theme:read'))
            for (final color in Theme.of(
              context,
            ).colorScheme.toSceneColors.entries)
              'theme.${color.key}':
                  '#${color.value.toARGB32().toRadixString(16).padLeft(8, '0')}',
        },
    };
    final specs = [
      for (final plugin in active)
        for (final view in plugin.extension!.views)
          (plugin: plugin, view: view),
    ];
    Widget surface(ScenePlugin p, Fields view, [Fields? extra]) =>
        ExtensionSurface(
          key: ObjectKey(view),
          scene: p.extension!,
          view: view,
          inputs: {...inputs[p]!, ...?extra},
          action: (a, k, v) => _act(p, a, k, v),
          onFault: () => _fail(p),
        );
    final subjects = widget.db.dayMap(widget.date);
    final hasOwner = active.any((p) => p.approvalKey == owner);
    final ids =
        subjects.keys
            .where(
              (id) =>
                  widget.db.subject(id) != null &&
                  (!hasOwner || !subjects.containsKey(filter) || filter == id),
            )
            .toList()
          ..sort((a, b) => subjects[b]!.length.compareTo(subjects[a]!.length));
    final controls = panel;
    final filtered = hasOwner && subjects.containsKey(filter)
        ? widget.db.copyWith(
            days: {
              ...widget.db.days,
              widget.date: {filter!: subjects[filter]!},
            },
          )
        : widget.db;
    final standard = hasOwner && (hot != null || filter != null)
        ? widget.filtered?.call(filtered, hot) ?? widget.fallback
        : widget.fallback;
    final top = <Widget>[], bottom = <Widget>[];
    final stage = specs.where((s) => s.view['slot'] == 'stage').firstOrNull;
    for (final s in specs) {
      final slot = s.view['slot'];
      if (slot == 'before' || slot == 'after') {
        (slot == 'before' ? top : bottom).add(surface(s.plugin, s.view));
      }
    }
    return LayoutBuilder(
      builder: (context, c) {
        final size = c.biggest;
        if (!size.isFinite || size.isEmpty) return widget.fallback;
        Rect pixels(Rect b) => Rect.fromLTWH(
          b.left * size.width,
          b.top * size.height,
          b.width * size.width,
          b.height * size.height,
        );
        final layout = active
            .where((p) => p.extension!.layouts.isNotEmpty)
            .firstOrNull;
        List<Rect>? bounds;
        if (layout != null && ids.isNotEmpty) {
          try {
            bounds = resolveSceneLayout(
              layout.extension!,
              inputs[layout]!,
              ids.length,
              size,
            );
          } catch (_) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _fail(layout);
            });
          }
        }
        final regions = bounds;
        final placed =
            regions != null && (stage == null || regions.length > ids.length);
        final layers = <Widget>[];
        void insert(String slot) {
          for (final spec in specs.where((s) => s.view['slot'] == slot)) {
            final plugin = spec.plugin;
            try {
              final frame = plugin.extension!.scope({
                ...inputs[plugin]!,
                'width': size.width,
                'height': size.height,
              });
              final rect = pixels(
                sceneBox(spec.view['box'] ?? [0, 0, 1, 1], frame),
              ).intersect(Offset.zero & size);
              if (!rect.isEmpty) {
                layers.add(
                  Positioned.fromRect(
                    rect: rect,
                    child: surface(plugin, spec.view),
                  ),
                );
              }
            } catch (_) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                _fail(plugin);
              });
            }
          }
        }

        insert('background');
        if (placed) {
          final gutter = math.min(10.0, size.width * .005);
          final font =
              (16 *
                      ZuoyetieTokens.screenScaleForWidth(size.width) *
                      widget.scale)
                  .clamp(11.0, 36.0);
          for (var i = 0; i < ids.length; i++) {
            final id = ids[i], db = widget.db;
            layers.add(
              Positioned.fromRect(
                rect: pixels(regions[i]).deflate(gutter),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    SubjectCard(
                      subject: db.subject(id)!,
                      items: subjects[id]!,
                      fontPx: font,
                      style: db.displayStyle(id),
                      managedStyle: db.hasManagedCard(id),
                      fitContent: true,
                      bgConfig: db.displayBackground(id),
                      isHot: widget.hot == id || hasOwner && hot == id,
                      showStickers: db.prefs.showCardStickers,
                      smartAvoidance: db.prefs.stickerSmartAvoidance,
                      highlightUrgentDue: db.prefs.highlightUrgentDue,
                      onTap: () => widget.open(id),
                    ),
                    for (final d in specs.where(
                      (s) => s.view['slot'] == 'card',
                    ))
                      surface(d.plugin, d.view, {
                        if (d.plugin.hasPermission('subjects:read'))
                          'subject': db.subject(id)!.name,
                      }),
                  ],
                ),
              ),
            );
          }
          if (stage != null) {
            layers.add(
              Positioned.fromRect(
                rect: pixels(regions.last).deflate(gutter),
                child: surface(stage.plugin, stage.view),
              ),
            );
          }
        } else {
          layers.add(
            Positioned.fill(
              child: Column(
                children: [
                  if (stage != null)
                    SizedBox(
                      height: math.min(230.0, size.height * .28),
                      width: size.width,
                      child: surface(stage.plugin, stage.view),
                    ),
                  Expanded(
                    child: SceneCardScope(
                      decorate: (id, child) => Stack(
                        fit: StackFit.passthrough,
                        children: [
                          child,
                          for (final d in specs.where(
                            (s) => s.view['slot'] == 'card',
                          ))
                            Positioned.fill(
                              child: surface(d.plugin, d.view, {
                                if (d.plugin.hasPermission('subjects:read'))
                                  'subject': widget.db.subject(id)?.name ?? '',
                              }),
                            ),
                        ],
                      ),
                      child: standard,
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        insert('overlay');
        insert('foreground');
        if (filter != null && hasOwner) {
          layers.add(
            Positioned(
              right: 0,
              top: 0,
              child: FilledButton(
                onPressed: () => setState(() => filter = null),
                child: const Text('显示全部'),
              ),
            ),
          );
        }
        if (controls != null && active.contains(controls.plugin)) {
          layers.add(
            Positioned.fill(
              child: Material(
                color: Colors.black54,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Padding(
                        padding: EdgeInsets.all(
                          controls.view['slot'] == 'page' ? 8 : 48,
                        ),
                        child: surface(controls.plugin, controls.view),
                      ),
                    ),
                    Positioned(
                      right: 4,
                      top: 4,
                      child: IconButton.filled(
                        onPressed: () => setState(() => panel = null),
                        icon: const Icon(Icons.close),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }
        final height = math.min(100.0, size.height * .13);
        return Column(
          children: [
            if (top.isNotEmpty)
              SizedBox(
                height: height,
                child: Row(children: [for (final v in top) Expanded(child: v)]),
              ),
            Expanded(
              child: FittedBox(
                fit: BoxFit.fill,
                child: SizedBox.fromSize(
                  size: size,
                  child: Stack(children: layers),
                ),
              ),
            ),
            if (bottom.isNotEmpty)
              SizedBox(
                height: height,
                child: Row(
                  children: [for (final v in bottom) Expanded(child: v)],
                ),
              ),
          ],
        );
      },
    );
  }
}
