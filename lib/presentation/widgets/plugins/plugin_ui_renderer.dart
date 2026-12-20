import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../application/providers/plugin_controller.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../domain/entities/homework_db.dart';
import '../../../domain/entities/plugin_models.dart';

typedef PluginActionCallback = void Function(
  String actionId,
  Map<String, dynamic> params,
);

/// Rich Material Design 3 declarative UI renderer supporting 28+ native components
/// (layout grids, tabs, accordions, tables, timelines, live countdowns, bar charts,
/// ring gauges, interactive checklists, form inputs, and homework/check-in bindings).
class PluginUiRenderer extends StatefulWidget {
  const PluginUiRenderer({
    super.key,
    required this.node,
    required this.plugin,
    required this.controller,
    required this.db,
    required this.activeDate,
    required this.onAction,
  });

  final PluginUiNode node;
  final ZuoyetiePluginManifest plugin;
  final PluginController controller;
  final HomeworkDb db;
  final String activeDate;
  final PluginActionCallback onAction;

  @override
  State<PluginUiRenderer> createState() => _PluginUiRendererState();
}

class _PluginUiRendererState extends State<PluginUiRenderer> {
  final Map<String, TextEditingController> _inputCtrls =
      <String, TextEditingController>{};
  final Map<String, dynamic> _formValues = <String, dynamic>{};
  final Map<String, int> _tabIndices = <String, int>{};

  @override
  void dispose() {
    for (final c in _inputCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _controllerFor(String key, String initial) {
    return _inputCtrls.putIfAbsent(
      key,
      () => TextEditingController(text: initial),
    );
  }

  String _txt(dynamic value) => widget.controller.resolveTemplate(
    (value ?? '').toString(),
    plugin: widget.plugin,
    db: widget.db,
    activeDate: widget.activeDate,
  );

  void _emitAction(String actionId, Map<String, dynamic> rawParams) {
    if (actionId.isEmpty) return;
    final merged = <String, dynamic>{
      ...rawParams,
      if (_formValues.isNotEmpty || _inputCtrls.isNotEmpty)
        'form': <String, dynamic>{
          ..._formValues,
          for (final e in _inputCtrls.entries) e.key: e.value.text,
        },
    };
    widget.onAction(actionId, merged);
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(child: _renderNode(context, widget.node, 'root'));
  }

  Widget _renderNode(BuildContext context, PluginUiNode n, String path) {
    final t = ZuoyetieTokens.of(context);
    switch (n.type) {
      case 'column':
        final gap = (n.props['gap'] is num)
            ? (n.props['gap'] as num).toDouble().clamp(0.0, 40.0)
            : 12.0;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (var i = 0; i < n.children.length; i++) ...<Widget>[
              _renderNode(context, n.children[i], '$path.c$i'),
              if (i < n.children.length - 1) SizedBox(height: gap),
            ],
          ],
        );

      case 'row':
      case 'wrap':
        final gap = (n.props['gap'] is num)
            ? (n.props['gap'] as num).toDouble().clamp(0.0, 32.0)
            : 10.0;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            for (var i = 0; i < n.children.length; i++)
              _renderNode(context, n.children[i], '$path.r$i'),
          ],
        );

      case 'grid':
      case 'statGrid':
        if (n.children.isEmpty) return const SizedBox.shrink();
        final requestedCols = n.props['columns'] is num
            ? (n.props['columns'] as num).toInt().clamp(1, 4)
            : 4;
        final gap = n.props['gap'] is num
            ? (n.props['gap'] as num).toDouble().clamp(6.0, 28.0)
            : 14.0;
        return LayoutBuilder(
          builder: (context, constraints) {
            final cols = constraints.maxWidth >= 680 ? requestedCols : 1;
            if (cols <= 1) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (var i = 0; i < n.children.length; i++) ...<Widget>[
                    _renderNode(context, n.children[i], '$path.g$i'),
                    if (i < n.children.length - 1) SizedBox(height: gap),
                  ],
                ],
              );
            }
            final rows = <List<(int, PluginUiNode)>>[];
            for (var i = 0; i < n.children.length; i += cols) {
              final end = i + cols > n.children.length
                  ? n.children.length
                  : i + cols;
              rows.add(<(int, PluginUiNode)>[
                for (var j = i; j < end; j++) (j, n.children[j]),
              ]);
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (var r = 0; r < rows.length; r++) ...<Widget>[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      for (var i = 0; i < rows[r].length; i++) ...<Widget>[
                        Expanded(
                          child: _renderNode(
                            context,
                            rows[r][i].$2,
                            '$path.g${rows[r][i].$1}',
                          ),
                        ),
                        if (i < rows[r].length - 1) SizedBox(width: gap),
                      ],
                    ],
                  ),
                  if (r < rows.length - 1) SizedBox(height: gap),
                ],
              ],
            );
          },
        );

      case 'card':
        return _buildCard(context, t, n, path);

      case 'tabs':
        return _buildTabs(context, t, n, path);

      case 'accordion':
        return _buildAccordion(context, t, n, path);

      case 'scrollBox':
        final maxH = n.props['maxHeight'] is num
            ? (n.props['maxHeight'] as num).toDouble().clamp(80.0, 720.0)
            : 260.0;
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxH),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (var i = 0; i < n.children.length; i++) ...<Widget>[
                  _renderNode(context, n.children[i], '$path.sb$i'),
                  if (i < n.children.length - 1) const SizedBox(height: 10),
                ],
              ],
            ),
          ),
        );

      case 'spacer':
        final h = n.props['height'] is num
            ? (n.props['height'] as num).toDouble().clamp(4.0, 80.0)
            : 12.0;
        return SizedBox(height: h);

      case 'statCard':
        return _buildStatCard(t, n);

      case 'section':
        return _buildSectionCard(context, t, n, path);

      case 'notice':
        return _buildNoticeCard(t, n);

      case 'listTile':
        final actionId = (n.props['actionId'] ?? '').toString();
        final rawParams = n.props['actionParams'];
        final params = rawParams is Map
            ? Map<String, dynamic>.from(rawParams)
            : const <String, dynamic>{};
        return ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 2,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          onTap: actionId.isNotEmpty
              ? () => _emitAction(actionId, params)
              : null,
          leading: n.props['icon'] != null
              ? Icon(
                  resolvePluginIcon(n.props['icon']?.toString()),
                  color: t.primary,
                )
              : null,
          title: Text(
            _txt(n.props['title']),
            style: TextStyle(fontWeight: FontWeight.w700, color: t.onSurface),
          ),
          subtitle: n.props['subtitle'] != null
              ? Text(
                  _txt(n.props['subtitle']),
                  style: TextStyle(color: t.onSurfaceVariant),
                )
              : null,
          trailing: n.props['badge'] != null
              ? _buildBadge(
                  t,
                  _txt(n.props['badge']),
                  tone: n.props['tone']?.toString(),
                )
              : null,
        );

      case 'kvList':
        return _buildKvList(t, n);

      case 'table':
        return _buildTable(t, n);

      case 'timeline':
        return _buildTimeline(t, n);

      case 'countdown':
        if (!widget.plugin.hasPermission('timer:schedule')) {
          return _buildPermissionBlockedBox(t, '需要 timer:schedule 权限');
        }
        return _LiveCountdownCard(
          title: _txt(n.props['title']),
          subtitle: _txt(n.props['subtitle']),
          targetDateStr: _txt(n.props['targetDate']),
          fallbackDays: int.tryParse(_txt(n.props['fallbackDays'])) ?? 0,
        );

      case 'barChart':
        return _buildBarChart(t, n);

      case 'ringProgress':
        return _buildRingProgress(t, n);

      case 'tagGroup':
        return _buildTagGroup(t, n);

      case 'avatar':
        return _buildAvatar(t, n);

      case 'emptyState':
        return _buildEmptyState(t, n);

      case 'badge':
        return _buildBadge(
          t,
          _txt(n.props['text'] ?? n.props['label']),
          tone: n.props['tone']?.toString(),
        );

      case 'progress':
        final v = (n.props['value'] is num)
            ? (n.props['value'] as num).toDouble().clamp(0.0, 1.0)
            : (double.tryParse(_txt(n.props['value']))?.clamp(0.0, 1.0) ?? 0.5);
        return ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: v,
            minHeight: 8,
            backgroundColor: t.surfaceContainerHighest,
            valueColor: AlwaysStoppedAnimation<Color>(t.primary),
          ),
        );

      case 'divider':
        return Divider(color: t.outlineVariant.withValues(alpha: 0.6));

      case 'button':
        return _buildButton(n);

      case 'textInput':
        return _buildTextInput(n, path);

      case 'switchInput':
        return _buildSwitchInput(t, n, path);

      case 'sliderInput':
        return _buildSliderInput(t, n, path);

      case 'selectInput':
        return _buildSelectInput(t, n, path);

      case 'checkboxList':
        return _buildCheckboxList(t, n);

      case 'homeworkSummary':
        return _buildHomeworkSummary(t);

      case 'checkinSummary':
        return _buildCheckinSummary(t);

      case 'text':
      default:
        final size = (n.props['size'] is num)
            ? (n.props['size'] as num).toDouble().clamp(11.0, 32.0)
            : 14.0;
        final muted = n.props['muted'] == true;
        final bold = n.props['bold'] == true;
        return Text(
          _txt(n.props['text']),
          style: TextStyle(
            fontSize: size,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
            color: muted ? t.onSurfaceVariant : t.onSurface,
            height: 1.45,
          ),
        );
    }
  }

  Widget _buildCard(
    BuildContext context,
    ZuoyetieTokens t,
    PluginUiNode n,
    String path,
  ) {
    final variant = (n.props['variant'] ?? 'filled').toString();
    final bg = switch (variant) {
      'outlined' => t.surfaceContainerLow,
      'primary' => t.primaryContainer.withValues(alpha: t.isDark ? 0.36 : 0.55),
      _ => t.surfaceContainer,
    };
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: variant == 'primary'
              ? t.primary.withValues(alpha: 0.3)
              : t.outlineVariant.withValues(alpha: 0.55),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (var i = 0; i < n.children.length; i++) ...<Widget>[
            _renderNode(context, n.children[i], '$path.k$i'),
            if (i < n.children.length - 1) const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }

  Widget _buildTabs(
    BuildContext context,
    ZuoyetieTokens t,
    PluginUiNode n,
    String path,
  ) {
    if (n.children.isEmpty) return const SizedBox.shrink();
    final current = (_tabIndices[path] ?? 0).clamp(0, n.children.length - 1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            for (var i = 0; i < n.children.length; i++)
              ChoiceChip(
                avatar: n.children[i].props['icon'] != null
                    ? Icon(
                        resolvePluginIcon(
                          n.children[i].props['icon']?.toString(),
                        ),
                        size: 16,
                      )
                    : null,
                label: Text(
                  _txt(n.children[i].props['label'] ?? '标签 ${i + 1}'),
                ),
                selected: current == i,
                onSelected: (_) => setState(() => _tabIndices[path] = i),
              ),
          ],
        ),
        const SizedBox(height: 12),
        _renderNode(context, n.children[current], '$path.t$current'),
      ],
    );
  }

  Widget _buildAccordion(
    BuildContext context,
    ZuoyetieTokens t,
    PluginUiNode n,
    String path,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: t.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: t.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: n.props['expanded'] == true,
          leading: n.props['icon'] != null
              ? Icon(
                  resolvePluginIcon(n.props['icon']?.toString()),
                  color: t.primary,
                )
              : null,
          title: Text(
            _txt(n.props['title']),
            style: TextStyle(fontWeight: FontWeight.w700, color: t.onSurface),
          ),
          subtitle: n.props['subtitle'] != null
              ? Text(
                  _txt(n.props['subtitle']),
                  style: TextStyle(color: t.onSurfaceVariant),
                )
              : null,
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: <Widget>[
            for (var i = 0; i < n.children.length; i++) ...<Widget>[
              _renderNode(context, n.children[i], '$path.a$i'),
              if (i < n.children.length - 1) const SizedBox(height: 10),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildKvList(ZuoyetieTokens t, PluginUiNode n) {
    final items = n.props['items'] is List<dynamic>
        ? n.props['items'] as List<dynamic>
        : const <dynamic>[];
    if (items.isEmpty) return const SizedBox.shrink();
    return Container(
      decoration: BoxDecoration(
        color: t.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: <Widget>[
          for (var i = 0; i < items.length; i++) ...<Widget>[
            if (items[i] is Map<dynamic, dynamic>)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: <Widget>[
                    Text(
                      _txt(
                        (items[i] as Map<dynamic, dynamic>)['key'] ??
                            (items[i] as Map<dynamic, dynamic>)['label'],
                      ),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: t.onSurfaceVariant,
                      ),
                    ),
                    const Spacer(),
                    Flexible(
                      child: Text(
                        _txt((items[i] as Map<dynamic, dynamic>)['value']),
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: t.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (i < items.length - 1)
              Divider(
                height: 1,
                color: t.outlineVariant.withValues(alpha: 0.4),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildTable(ZuoyetieTokens t, PluginUiNode n) {
    final columns = n.props['columns'] is List<dynamic>
        ? (n.props['columns'] as List<dynamic>).map(_txt).toList()
        : const <String>[];
    final rows = n.props['rows'] is List<dynamic>
        ? n.props['rows'] as List<dynamic>
        : const <dynamic>[];
    if (columns.isEmpty) return const SizedBox.shrink();
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: t.outlineVariant.withValues(alpha: 0.65)),
          borderRadius: BorderRadius.circular(16),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            headingRowColor: WidgetStatePropertyAll<Color>(t.surfaceContainer),
            columns: <DataColumn>[
              for (final col in columns)
                DataColumn(
                  label: Text(
                    col,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: t.onSurface,
                    ),
                  ),
                ),
            ],
            rows: <DataRow>[
              for (final r in rows)
                if (r is List)
                  DataRow(
                    cells: <DataCell>[
                      for (var i = 0; i < columns.length; i++)
                        DataCell(
                          Text(
                            i < r.length ? _txt(r[i]) : '',
                            style: TextStyle(color: t.onSurface),
                          ),
                        ),
                    ],
                  ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTimeline(ZuoyetieTokens t, PluginUiNode n) {
    final items = n.props['items'] is List<dynamic>
        ? n.props['items'] as List<dynamic>
        : const <dynamic>[];
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (var i = 0; i < items.length; i++)
          if (items[i] is Map<dynamic, dynamic>)
            _buildTimelineRow(
              t,
              items[i] as Map<dynamic, dynamic>,
              isLast: i == items.length - 1,
            ),
      ],
    );
  }

  Widget _buildTimelineRow(
    ZuoyetieTokens t,
    Map<dynamic, dynamic> item, {
    required bool isLast,
  }) {
    final status = (item['status'] ?? 'upcoming').toString();
    final dotColor = switch (status) {
      'done' => const Color(0xFF2E9E5B),
      'active' => t.primary,
      _ => t.outlineVariant,
    };
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SizedBox(
            width: 68,
            child: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                _txt(item['time']),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: status == 'active' ? t.primary : t.onSurfaceVariant,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ),
          ),
          SizedBox(
            width: 24,
            child: Column(
              children: <Widget>[
                Container(
                  width: 12,
                  height: 12,
                  margin: const EdgeInsets.only(top: 4),
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      color: t.outlineVariant.withValues(alpha: 0.6),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(left: 8, bottom: isLast ? 0 : 14),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: status == 'active'
                      ? t.primaryContainer.withValues(
                          alpha: t.isDark ? 0.32 : 0.45,
                        )
                      : t.surfaceContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      _txt(item['title']),
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                        color: t.onSurface,
                      ),
                    ),
                    if (item['subtitle'] != null &&
                        _txt(item['subtitle']).isNotEmpty) ...<Widget>[
                      const SizedBox(height: 3),
                      Text(
                        _txt(item['subtitle']),
                        style: TextStyle(
                          fontSize: 12.5,
                          color: t.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBarChart(ZuoyetieTokens t, PluginUiNode n) {
    final items = n.props['items'] is List<dynamic>
        ? n.props['items'] as List<dynamic>
        : const <dynamic>[];
    if (items.isEmpty) return const SizedBox.shrink();
    var maxVal = 1.0;
    final parsed = <({String label, double value, String display})>[];
    for (final raw in items) {
      if (raw is! Map) continue;
      final v = raw['value'] is num
          ? (raw['value'] as num).toDouble()
          : (double.tryParse(_txt(raw['value'])) ?? 0.0);
      if (v > maxVal) maxVal = v;
      parsed.add((
        label: _txt(raw['label']),
        value: v.clamp(0.0, double.infinity),
        display: raw['display'] != null ? _txt(raw['display']) : '${v.round()}',
      ));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final entry in parsed)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: <Widget>[
                SizedBox(
                  width: 76,
                  child: Text(
                    entry.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: t.onSurface,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: (entry.value / maxVal).clamp(0.0, 1.0),
                      minHeight: 12,
                      backgroundColor: t.surfaceContainerHighest,
                      valueColor: AlwaysStoppedAnimation<Color>(t.primary),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 44,
                  child: Text(
                    entry.display,
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: t.primary,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildRingProgress(ZuoyetieTokens t, PluginUiNode n) {
    final v = n.props['value'] is num
        ? (n.props['value'] as num).toDouble().clamp(0.0, 1.0)
        : (double.tryParse(_txt(n.props['value']))?.clamp(0.0, 1.0) ?? 0.0);
    return Row(
      children: <Widget>[
        SizedBox(
          width: 68,
          height: 68,
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              CircularProgressIndicator(
                value: v,
                strokeWidth: 7,
                backgroundColor: t.surfaceContainerHighest,
                valueColor: AlwaysStoppedAnimation<Color>(t.primary),
              ),
              Text(
                '${(v * 100).round()}%',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  color: t.onSurface,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                _txt(n.props['label']),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: t.onSurface,
                ),
              ),
              if (n.props['hint'] != null) ...<Widget>[
                const SizedBox(height: 3),
                Text(
                  _txt(n.props['hint']),
                  style: TextStyle(fontSize: 12.5, color: t.onSurfaceVariant),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTagGroup(ZuoyetieTokens t, PluginUiNode n) {
    final tags = n.props['tags'] is List<dynamic>
        ? n.props['tags'] as List<dynamic>
        : const <dynamic>[];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: <Widget>[
        for (final tag in tags)
          _buildBadge(
            t,
            tag is Map ? _txt(tag['label']) : _txt(tag),
            tone: tag is Map ? tag['tone']?.toString() : null,
          ),
      ],
    );
  }

  Widget _buildAvatar(ZuoyetieTokens t, PluginUiNode n) {
    final label = _txt(n.props['label']);
    final iconName = n.props['icon']?.toString();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        CircleAvatar(
          radius: 18,
          backgroundColor: t.primaryContainer,
          foregroundColor: t.onPrimaryContainer,
          child: iconName != null
              ? Icon(resolvePluginIcon(iconName), size: 18)
              : Text(
                  label.isNotEmpty ? label.substring(0, 1) : '?',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
        ),
        if (label.isNotEmpty) ...<Widget>[
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(fontWeight: FontWeight.w700, color: t.onSurface),
          ),
        ],
      ],
    );
  }

  Widget _buildEmptyState(ZuoyetieTokens t, PluginUiNode n) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
      decoration: BoxDecoration(
        color: t.surfaceContainer,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: <Widget>[
          Icon(
            resolvePluginIcon(n.props['icon']?.toString() ?? 'info'),
            size: 36,
            color: t.onSurfaceVariant,
          ),
          const SizedBox(height: 8),
          Text(
            _txt(n.props['title'] ?? '暂无内容'),
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 15,
              color: t.onSurface,
            ),
          ),
          if (n.props['subtitle'] != null) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              _txt(n.props['subtitle']),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: t.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTextInput(PluginUiNode n, String path) {
    final name = (n.props['name'] ?? path).toString();
    final ctrl = _controllerFor(name, _txt(n.props['defaultValue'] ?? ''));
    final maxLines = n.props['multiline'] == true ? 3 : 1;
    return TextField(
      controller: ctrl,
      maxLines: maxLines,
      decoration: InputDecoration(
        labelText: _txt(n.props['label']),
        hintText: _txt(n.props['placeholder'] ?? ''),
        isDense: true,
      ),
    );
  }

  Widget _buildSwitchInput(ZuoyetieTokens t, PluginUiNode n, String path) {
    final name = (n.props['name'] ?? path).toString();
    final storageKey = n.props['storageKey']?.toString();
    final storageVal = storageKey != null
        ? widget.controller.currentStorageFor(widget.plugin)[storageKey]
        : null;
    final val =
        (_formValues[name] ?? storageVal ?? n.props['defaultValue']) == true;
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(
        _txt(n.props['label']),
        style: TextStyle(fontWeight: FontWeight.w700, color: t.onSurface),
      ),
      subtitle: n.props['subtitle'] != null
          ? Text(
              _txt(n.props['subtitle']),
              style: TextStyle(color: t.onSurfaceVariant),
            )
          : null,
      value: val,
      onChanged: (next) {
        setState(() => _formValues[name] = next);
        if (storageKey != null) {
          _emitAction('setStorage', <String, dynamic>{
            'key': storageKey,
            'value': next,
          });
        }
      },
    );
  }

  Widget _buildSliderInput(ZuoyetieTokens t, PluginUiNode n, String path) {
    final name = (n.props['name'] ?? path).toString();
    final min = n.props['min'] is num
        ? (n.props['min'] as num).toDouble()
        : 0.0;
    final max = n.props['max'] is num
        ? (n.props['max'] as num).toDouble()
        : 100.0;
    final safeMax = max > min ? max : min + 1.0;
    final raw = _formValues[name] ?? n.props['defaultValue'] ?? min;
    final current = (raw is num ? raw.toDouble() : min).clamp(min, safeMax);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                _txt(n.props['label']),
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: t.onSurface,
                ),
              ),
            ),
            Text(
              '${current.round()}',
              style: TextStyle(fontWeight: FontWeight.w800, color: t.primary),
            ),
          ],
        ),
        Slider(
          value: current,
          min: min,
          max: safeMax,
          onChanged: (v) => setState(() => _formValues[name] = v.round()),
        ),
      ],
    );
  }

  Widget _buildSelectInput(ZuoyetieTokens t, PluginUiNode n, String path) {
    final name = (n.props['name'] ?? path).toString();
    final rawOpts = n.props['options'] is List<dynamic>
        ? n.props['options'] as List<dynamic>
        : const <dynamic>[];
    final opts = rawOpts.map(PluginSettingOption.fromJson).toList();
    if (opts.isEmpty) return const SizedBox.shrink();
    final cur =
        (_formValues[name] ?? n.props['defaultValue'] ?? opts.first.value)
            .toString();
    final valid = opts.any((o) => o.value == cur) ? cur : opts.first.value;
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            _txt(n.props['label']),
            style: TextStyle(fontWeight: FontWeight.w700, color: t.onSurface),
          ),
        ),
        DropdownButton<String>(
          value: valid,
          items: <DropdownMenuItem<String>>[
            for (final o in opts)
              DropdownMenuItem<String>(value: o.value, child: Text(o.label)),
          ],
          onChanged: (v) {
            if (v != null) setState(() => _formValues[name] = v);
          },
        ),
      ],
    );
  }

  Widget _buildCheckboxList(ZuoyetieTokens t, PluginUiNode n) {
    if (!widget.plugin.hasPermission('storage:kv')) {
      return _buildPermissionBlockedBox(t, '此清单组件需要插件声明 storage:kv 权限');
    }
    final storageKey = (n.props['storageKey'] ?? 'checklist').toString();
    final rawItems = n.props['items'] is List<dynamic>
        ? n.props['items'] as List<dynamic>
        : const <dynamic>[];
    final checkedRaw = widget.controller.currentStorageFor(
      widget.plugin,
    )[storageKey];
    final checkedIds = checkedRaw is List
        ? checkedRaw.map((e) => e.toString()).toSet()
        : <String>{};
    return Column(
      children: <Widget>[
        for (var i = 0; i < rawItems.length; i++)
          Builder(
            builder: (_) {
              final raw = rawItems[i];
              final id = raw is Map
                  ? (raw['id'] ?? 'item-$i').toString()
                  : 'item-$i';
              final label = raw is Map ? _txt(raw['label']) : _txt(raw);
              final sub = raw is Map && raw['subtitle'] != null
                  ? _txt(raw['subtitle'])
                  : '';
              final checked = checkedIds.contains(id);
              return CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: checked,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(
                  label,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: checked ? t.onSurfaceVariant : t.onSurface,
                    decoration: checked ? TextDecoration.lineThrough : null,
                  ),
                ),
                subtitle: sub.isNotEmpty
                    ? Text(
                        sub,
                        style: TextStyle(
                          fontSize: 12,
                          color: t.onSurfaceVariant,
                        ),
                      )
                    : null,
                onChanged: (_) => _emitAction(
                  'toggleChecklistItem',
                  <String, dynamic>{'storageKey': storageKey, 'itemId': id},
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _buildPermissionBlockedBox(ZuoyetieTokens t, String reason) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: t.errorContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.lock_outline_rounded, size: 18, color: t.error),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              reason,
              style: TextStyle(fontSize: 13, color: t.onErrorContainer),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCheckinSummary(ZuoyetieTokens t) {
    if (!widget.plugin.hasPermission('checkin:read')) {
      return _buildPermissionBlockedBox(t, '该插件未声明 checkin:read 权限，已禁止读取登记数据');
    }
    final rec = widget.db.checkin.recordFor(widget.activeDate);
    var missingCount = 0;
    for (final list in rec.missingByItem.values) {
      missingCount += list.length;
    }
    final unregistered = rec.registeredItems.isEmpty && missingCount == 0;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: t.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  '当日登记联动（共 ${widget.db.checkin.seatConfig.seatCount} 座）',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    color: t.onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '请假 ${rec.leaveSeats.length} 人  ·  已登记 ${rec.registeredItems.length} 项  ·  未交累计 $missingCount 人次',
                  style: TextStyle(fontSize: 12.5, color: t.onSurfaceVariant),
                ),
              ],
            ),
          ),
          _buildBadge(
            t,
            unregistered
                ? '未登记'
                : (missingCount == 0 ? '全员已交' : '$missingCount 未交'),
            tone: unregistered
                ? 'primary'
                : (missingCount == 0 ? 'secondary' : 'error'),
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard(ZuoyetieTokens t, PluginUiNode n) {
    final tone = (n.props['tone'] ?? 'primary').toString();
    final (Color bg, Color fg) = switch (tone) {
      'secondary' => (t.secondaryContainer, t.onSecondaryContainer),
      'tertiary' => (t.tertiaryContainer, t.onTertiaryContainer),
      'error' => (t.errorContainer, t.onErrorContainer),
      _ => (t.primaryContainer, t.onPrimaryContainer),
    };
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: t.surfaceContainerLow,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: t.outlineVariant.withValues(alpha: 0.72)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  resolvePluginIcon(n.props['icon']?.toString()),
                  size: 20,
                  color: fg,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _txt(n.props['label']),
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: t.onSurfaceVariant,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            _txt(n.props['value']),
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: t.onSurface,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
          if (n.props['hint'] != null &&
              _txt(n.props['hint']).isNotEmpty) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              _txt(n.props['hint']),
              style: TextStyle(fontSize: 12.5, color: t.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSectionCard(
    BuildContext context,
    ZuoyetieTokens t,
    PluginUiNode n,
    String path,
  ) {
    final badge = _txt(n.props['badge']);
    return Material(
      color: t.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: t.outlineVariant.withValues(alpha: 0.72)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(
                  resolvePluginIcon(n.props['icon']?.toString()),
                  size: 20,
                  color: t.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _txt(n.props['title']),
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                      color: t.onSurface,
                    ),
                  ),
                ),
                if (badge.isNotEmpty) _buildBadge(t, badge),
              ],
            ),
            if (n.children.isNotEmpty) ...<Widget>[
              const SizedBox(height: 14),
              for (var i = 0; i < n.children.length; i++) ...<Widget>[
                _renderNode(context, n.children[i], '$path.s$i'),
                if (i < n.children.length - 1) const SizedBox(height: 12),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildNoticeCard(ZuoyetieTokens t, PluginUiNode n) {
    final tone = (n.props['tone'] ?? 'primary').toString();
    final (Color bg, Color fg) = switch (tone) {
      'error' => (t.errorContainer.withValues(alpha: 0.55), t.error),
      'tertiary' => (
        t.tertiaryContainer.withValues(alpha: 0.55),
        t.onTertiaryContainer,
      ),
      _ => (
        t.primaryContainer.withValues(alpha: t.isDark ? 0.35 : 0.55),
        t.primary,
      ),
    };
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: fg.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(
            resolvePluginIcon(n.props['icon']?.toString()),
            size: 20,
            color: fg,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  _txt(n.props['title']),
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: t.onSurface,
                  ),
                ),
                if (n.props['body'] != null &&
                    _txt(n.props['body']).isNotEmpty) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    _txt(n.props['body']),
                    style: TextStyle(
                      fontSize: 13,
                      color: t.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBadge(ZuoyetieTokens t, String label, {String? tone}) {
    final (Color bg, Color fg) = switch (tone) {
      'primary' => (t.primaryContainer, t.onPrimaryContainer),
      'tertiary' => (t.tertiaryContainer, t.onTertiaryContainer),
      'error' => (t.errorContainer, t.onErrorContainer),
      _ => (t.secondaryContainer, t.onSecondaryContainer),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg),
      ),
    );
  }

  Widget _buildButton(PluginUiNode n) {
    final label = _txt(n.props['label']);
    final icon = n.props['icon'] != null
        ? Icon(resolvePluginIcon(n.props['icon']?.toString()), size: 18)
        : null;
    final actionId = (n.props['actionId'] ?? '').toString();
    final rawParams = n.props['actionParams'];
    final params = rawParams is Map
        ? Map<String, dynamic>.from(rawParams)
        : const <String, dynamic>{};
    final variant = (n.props['variant'] ?? 'tonal').toString();

    void handle() => _emitAction(actionId, params);

    if (variant == 'filled') {
      return icon != null
          ? FilledButton.icon(onPressed: handle, icon: icon, label: Text(label))
          : FilledButton(onPressed: handle, child: Text(label));
    }
    if (variant == 'outlined') {
      return icon != null
          ? OutlinedButton.icon(
              onPressed: handle,
              icon: icon,
              label: Text(label),
            )
          : OutlinedButton(onPressed: handle, child: Text(label));
    }
    return icon != null
        ? FilledButton.tonalIcon(
            onPressed: handle,
            icon: icon,
            label: Text(label),
          )
        : FilledButton.tonal(onPressed: handle, child: Text(label));
  }

  Widget _buildHomeworkSummary(ZuoyetieTokens t) {
    if (!widget.plugin.hasPermission('homework:read')) {
      return _buildPermissionBlockedBox(t, '该插件未声明 homework:read 权限，已禁止读取作业');
    }
    final dayMap = widget.db.dayMap(widget.activeDate);
    if (dayMap.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: t.surfaceContainer,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          '当前日期暂未布置作业。',
          style: TextStyle(color: t.onSurfaceVariant, fontSize: 13.5),
        ),
      );
    }
    final activeSubjects = [
      for (final s in widget.db.allSubjects)
        if ((dayMap[s.id]?.isNotEmpty ?? false)) s,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (var i = 0; i < activeSubjects.length; i++) ...<Widget>[
          Builder(
            builder: (_) {
              final s = activeSubjects[i];
              final items = dayMap[s.id]!;
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: t.surfaceContainer,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: t.outlineVariant.withValues(alpha: 0.45),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: t.subjectIconBackground(
                              s.accentForTheme(t.themeId),
                            ),
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Icon(
                            s.icon,
                            size: 14,
                            color: t.subjectIconForeground(
                              s.accentForTheme(t.themeId),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          s.name,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: t.onSurface,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '${items.length} 项',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: t.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    for (var idx = 0; idx < items.length; idx++)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          '${idx + 1}. ${items[idx].book.isNotEmpty ? '${items[idx].book} ' : ''}${items[idx].detail}${items[idx].due.isNotEmpty ? '（${items[idx].due}）' : ''}',
                          style: TextStyle(
                            fontSize: 13.5,
                            color: t.onSurface,
                            height: 1.38,
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
          if (i < activeSubjects.length - 1) const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _LiveCountdownCard extends StatefulWidget {
  const _LiveCountdownCard({
    required this.title,
    required this.subtitle,
    required this.targetDateStr,
    required this.fallbackDays,
  });

  final String title;
  final String subtitle;
  final String targetDateStr;
  final int fallbackDays;

  @override
  State<_LiveCountdownCard> createState() => _LiveCountdownCardState();
}

class _LiveCountdownCardState extends State<_LiveCountdownCard> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final parsed = DateTime.tryParse(widget.targetDateStr.trim());
    final now = DateTime.now();
    int days;
    int hours = 0;
    if (parsed != null) {
      final diff = parsed.difference(now);
      if (diff.isNegative) {
        days = 0;
      } else {
        days = diff.inDays;
        hours = diff.inHours % 24;
      }
    } else {
      days = widget.fallbackDays.clamp(0, 9999);
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: t.primaryContainer.withValues(alpha: t.isDark ? 0.36 : 0.55),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: t.primary.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  widget.title.isNotEmpty ? widget.title : '目标倒计时',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: t.onPrimaryContainer,
                  ),
                ),
                if (widget.subtitle.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    widget.subtitle,
                    style: TextStyle(
                      fontSize: 13,
                      color: t.onPrimaryContainer.withValues(alpha: 0.82),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: <Widget>[
                Text(
                  '$days',
                  style: TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.w900,
                    color: t.primary,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  parsed != null && hours > 0 ? '天 $hours时' : '天',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: t.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
