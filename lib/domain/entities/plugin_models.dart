import 'dart:convert';

import 'package:material_ui/material_ui.dart';

/// Complete catalog of Zuoyetie Plugin v2 permissions with human-readable Chinese labels.
/// Note (Section 6): Homework & check-in access is strictly READ-ONLY for plugins!
const Map<String, String> kPluginPermissionLabels = <String, String>{
  'homework:read': '只读每日与近期多日作业及科目名',
  'subjects:read': '只读科目、作业本与常用词',
  'checkin:read': '只读作业登记、缺交与请假概况',
  'dock:page': '注册底栏独立页面',
  'dock:button': '注册底栏快捷按钮',
  'dock:capsule': '注册底栏实时信息胶囊',
  'banner:top': '显示顶部信息提示条',
  'board:widget': '在看板区域渲染插件微件',
  'settings:register': '注册插件设置页和表单',
  'ui:notify': '弹出底部轻提示条',
  'ui:modal': '显示对话框',
  'clipboard:write': '复制文本到剪贴板',
  'storage:kv': '读写插件私有持久化存储',
  'network:fetch': '运行时发起网络请求',
  'timer:schedule': '定时刷新与后台调度',
  'theme:read': '读取当前主题与集控学校信息',
  'runtime:node': '运行本地 TypeScript/Node.js 脚本（集控下需管理员显式放行）',
};

/// Maps 75+ string icon tokens declared in plugin manifests / UI DSL to Material
/// Rounded [IconData], keeping all plugins 100% visually consistent with MD3.
IconData resolvePluginIcon(String? name) {
  return switch (name) {
    'extension' || 'plugin' => Icons.extension_rounded,
    'calendar' || 'schedule' => Icons.event_note_rounded,
    'timer' || 'countdown' => Icons.timer_rounded,
    'cleaning' || 'duty' => Icons.cleaning_services_rounded,
    'checklist' || 'task' => Icons.checklist_rounded,
    'copy' || 'export' => Icons.content_copy_rounded,
    'share' => Icons.share_rounded,
    'star' || 'sparkle' => Icons.auto_awesome_rounded,
    'notifications' || 'bell' => Icons.notifications_active_rounded,
    'book' => Icons.menu_book_rounded,
    'school' => Icons.school_rounded,
    'dashboard' => Icons.dashboard_rounded,
    'analytics' || 'chart' => Icons.insights_rounded,
    'barChart' => Icons.bar_chart_rounded,
    'pieChart' => Icons.pie_chart_rounded,
    'settings' || 'tune' => Icons.tune_rounded,
    'rocket' => Icons.rocket_launch_rounded,
    'flag' => Icons.flag_rounded,
    'bolt' => Icons.bolt_rounded,
    'info' => Icons.info_outline_rounded,
    'tree' || 'park' => Icons.park_rounded,
    'gift' => Icons.card_giftcard_rounded,
    'groups' || 'team' => Icons.groups_rounded,
    'person' || 'student' => Icons.person_rounded,
    'edit' => Icons.edit_note_rounded,
    'check' => Icons.check_circle_outline_rounded,
    'done' => Icons.task_alt_rounded,
    'refresh' => Icons.refresh_rounded,
    'sync' => Icons.sync_rounded,
    'sun' || 'sunny' || 'weather' => Icons.wb_sunny_rounded,
    'moon' || 'night' => Icons.dark_mode_rounded,
    'cloud' || 'cloudy' => Icons.cloud_rounded,
    'rain' => Icons.water_drop_rounded,
    'snow' => Icons.ac_unit_rounded,
    'thermometer' || 'temp' => Icons.thermostat_rounded,
    'air' || 'wind' => Icons.air_rounded,
    'clock' || 'time' => Icons.schedule_rounded,
    'alarm' => Icons.alarm_rounded,
    'pin' || 'location' => Icons.location_on_rounded,
    'campaign' || 'announce' => Icons.campaign_rounded,
    'warning' || 'alert' => Icons.warning_amber_rounded,
    'error' => Icons.error_outline_rounded,
    'verified' || 'shield' => Icons.verified_user_rounded,
    'lock' => Icons.lock_outline_rounded,
    'key' => Icons.vpn_key_rounded,
    'add' || 'plus' => Icons.add_circle_outline_rounded,
    'remove' || 'delete' => Icons.delete_outline_rounded,
    'search' => Icons.search_rounded,
    'filter' => Icons.filter_list_rounded,
    'list' => Icons.view_list_rounded,
    'table' => Icons.table_chart_rounded,
    'grid' => Icons.grid_view_rounded,
    'timeline' => Icons.timeline_rounded,
    'trophy' || 'award' => Icons.emoji_events_rounded,
    'celebration' => Icons.celebration_rounded,
    'heart' || 'favorite' => Icons.favorite_rounded,
    'thumbUp' => Icons.thumb_up_rounded,
    'music' || 'audio' => Icons.music_note_rounded,
    'mic' || 'voice' => Icons.mic_rounded,
    'volume' || 'speaker' => Icons.volume_up_rounded,
    'play' => Icons.play_arrow_rounded,
    'pause' => Icons.pause_rounded,
    'stop' => Icons.stop_rounded,
    'science' => Icons.science_rounded,
    'math' || 'calculate' => Icons.calculate_rounded,
    'language' || 'translate' => Icons.translate_rounded,
    'palette' || 'art' => Icons.palette_rounded,
    'sports' => Icons.sports_basketball_rounded,
    'link' => Icons.link_rounded,
    'wifi' || 'network' => Icons.wifi_rounded,
    'download' => Icons.download_rounded,
    'upload' => Icons.upload_rounded,
    'folder' => Icons.folder_rounded,
    'document' || 'file' => Icons.description_rounded,
    'note' => Icons.sticky_note_2_rounded,
    'qr' => Icons.qr_code_2_rounded,
    'help' => Icons.help_outline_rounded,
    'lightbulb' || 'idea' => Icons.lightbulb_outline_rounded,
    _ => Icons.extension_rounded,
  };
}

/// Supported setting control types that a plugin can register into Settings.
enum PluginSettingType {
  toggle,
  text,
  multiline,
  number,
  select,
  slider,
  time,
  color,
  list,
  action,
}

class PluginSettingOption {
  const PluginSettingOption({required this.value, required this.label});

  final String value;
  final String label;

  factory PluginSettingOption.fromJson(dynamic raw) {
    if (raw is Map) {
      final value = (raw['value'] ?? '').toString();
      final label = (raw['label'] ?? value).toString();
      return PluginSettingOption(value: value, label: label);
    }
    final s = raw.toString();
    return PluginSettingOption(value: s, label: s);
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'value': value,
    'label': label,
  };
}

class PluginSettingSpec {
  const PluginSettingSpec({
    required this.key,
    required this.type,
    required this.label,
    this.subtitle = '',
    this.defaultValue,
    this.options = const <PluginSettingOption>[],
    this.min = 0,
    this.max = 100,
    this.step = 1,
    this.actionId,
    this.actionLabel,
  });

  final String key;
  final PluginSettingType type;
  final String label;
  final String subtitle;
  final dynamic defaultValue;
  final List<PluginSettingOption> options;
  final double min;
  final double max;
  final double step;
  final String? actionId;
  final String? actionLabel;

  factory PluginSettingSpec.fromJson(dynamic raw) {
    final m = raw is Map ? raw : const <String, dynamic>{};
    final rawType = (m['type'] ?? 'toggle').toString().toLowerCase();
    final type = switch (rawType) {
      'text' || 'string' => PluginSettingType.text,
      'multiline' || 'textarea' => PluginSettingType.multiline,
      'number' || 'int' => PluginSettingType.number,
      'select' || 'enum' => PluginSettingType.select,
      'slider' || 'range' => PluginSettingType.slider,
      'time' => PluginSettingType.time,
      'color' => PluginSettingType.color,
      'list' || 'tags' => PluginSettingType.list,
      'action' || 'button' => PluginSettingType.action,
      _ => PluginSettingType.toggle,
    };
    final rawOptions = m['options'];
    final opts = rawOptions is List
        ? rawOptions.map(PluginSettingOption.fromJson).toList()
        : const <PluginSettingOption>[];
    return PluginSettingSpec(
      key: (m['key'] ?? '').toString().trim(),
      type: type,
      label: (m['label'] ?? m['title'] ?? '').toString().trim(),
      subtitle: (m['subtitle'] ?? m['description'] ?? '').toString().trim(),
      defaultValue: m['defaultValue'] ?? m['default'],
      options: opts,
      min: m['min'] is num ? (m['min'] as num).toDouble() : 0,
      max: m['max'] is num ? (m['max'] as num).toDouble() : 100,
      step: m['step'] is num ? (m['step'] as num).toDouble() : 1,
      actionId: m['actionId']?.toString(),
      actionLabel: m['actionLabel']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'key': key,
    'type': type.name,
    'label': label,
    if (subtitle.isNotEmpty) 'subtitle': subtitle,
    if (defaultValue != null) 'defaultValue': defaultValue,
    if (options.isNotEmpty) 'options': options.map((e) => e.toJson()).toList(),
    if (type == PluginSettingType.slider) ...<String, dynamic>{
      'min': min,
      'max': max,
      'step': step,
    },
    if (actionId != null) 'actionId': actionId,
    if (actionLabel != null) 'actionLabel': actionLabel,
  };
}

/// Declarative UI node rendered natively with ZuoyetieTokens so every plugin
/// page or modal automatically matches Zuoyetie's MD3 design language.
class PluginUiNode {
  const PluginUiNode({
    required this.type,
    this.props = const <String, dynamic>{},
    this.children = const <PluginUiNode>[],
  });

  final String type;
  final Map<String, dynamic> props;
  final List<PluginUiNode> children;

  factory PluginUiNode.fromJson(dynamic raw) {
    if (raw is! Map) {
      return PluginUiNode(type: 'text', props: {'text': raw?.toString() ?? ''});
    }
    final type = (raw['type'] ?? 'column').toString().trim();
    final rawProps = raw['props'];
    final props = <String, dynamic>{
      if (rawProps is Map)
        for (final e in rawProps.entries) e.key.toString(): e.value,
      for (final e in raw.entries)
        if (e.key != 'type' && e.key != 'props' && e.key != 'children')
          e.key.toString(): e.value,
    };
    final rawChildren = raw['children'];
    final children = rawChildren is List
        ? rawChildren.map(PluginUiNode.fromJson).toList()
        : const <PluginUiNode>[];
    return PluginUiNode(type: type, props: props, children: children);
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'type': type,
    if (props.isNotEmpty) 'props': props,
    if (children.isNotEmpty)
      'children': children.map((c) => c.toJson()).toList(),
  };
}

/// A page registered by a plugin into the bottom dock mode-switcher capsule.
class PluginDockPageSpec {
  const PluginDockPageSpec({
    required this.id,
    required this.label,
    required this.icon,
    required this.title,
    this.subtitle = '',
    this.settingKeys = const [],
    required this.body,
  });

  final String id;
  final String label;
  final String icon;
  final String title;
  final String subtitle;
  final List<String> settingKeys;
  final PluginUiNode body;

  factory PluginDockPageSpec.fromJson(dynamic raw) {
    final m = raw is Map ? raw : const <String, dynamic>{};
    return PluginDockPageSpec(
      id: (m['id'] ?? '').toString().trim(),
      label: (m['label'] ?? '插件页').toString().trim(),
      icon: (m['icon'] ?? 'extension').toString().trim(),
      title: (m['title'] ?? m['label'] ?? '插件页面').toString().trim(),
      subtitle: (m['subtitle'] ?? '').toString().trim(),
      settingKeys: (m['settingKeys'] is List)
          ? (m['settingKeys'] as List).whereType<String>().toList()
          : const [],
      body: PluginUiNode.fromJson(m['body']),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'label': label,
    'icon': icon,
    'title': title,
    if (subtitle.isNotEmpty) 'subtitle': subtitle,
    if (settingKeys.isNotEmpty) 'settingKeys': settingKeys,
    'body': body.toJson(),
  };
}

/// An action button registered by a plugin into the bottom dock tool capsule.
class PluginDockButtonSpec {
  const PluginDockButtonSpec({
    required this.id,
    required this.label,
    required this.icon,
    this.tooltip = '',
    required this.actionId,
    this.actionParams = const <String, dynamic>{},
    this.modalTitle,
    this.modalBody,
  });

  final String id;
  final String label;
  final String icon;
  final String tooltip;
  final String actionId;
  final Map<String, dynamic> actionParams;
  final String? modalTitle;
  final PluginUiNode? modalBody;

  factory PluginDockButtonSpec.fromJson(dynamic raw) {
    final m = raw is Map ? raw : const <String, dynamic>{};
    final rawParams = m['actionParams'];
    return PluginDockButtonSpec(
      id: (m['id'] ?? '').toString().trim(),
      label: (m['label'] ?? '扩展').toString().trim(),
      icon: (m['icon'] ?? 'extension').toString().trim(),
      tooltip: (m['tooltip'] ?? '').toString().trim(),
      actionId: (m['actionId'] ?? 'openModal').toString().trim(),
      actionParams: rawParams is Map
          ? Map<String, dynamic>.from(rawParams)
          : const <String, dynamic>{},
      modalTitle: m['modalTitle']?.toString(),
      modalBody: m['modalBody'] != null
          ? PluginUiNode.fromJson(m['modalBody'])
          : null,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'label': label,
    'icon': icon,
    if (tooltip.isNotEmpty) 'tooltip': tooltip,
    'actionId': actionId,
    if (actionParams.isNotEmpty) 'actionParams': actionParams,
    if (modalTitle != null) 'modalTitle': modalTitle,
    if (modalBody != null) 'modalBody': modalBody!.toJson(),
  };
}

/// A compact live-info pill registered by a plugin into the bottom dock bar.
class PluginDockCapsuleSpec {
  const PluginDockCapsuleSpec({
    required this.id,
    required this.icon,
    required this.title,
    this.subtitle = '',
    this.tooltip = '',
    this.tone = 'neutral',
    this.actionId,
    this.actionParams = const <String, dynamic>{},
    this.modalTitle,
    this.modalBody,
  });

  final String id;
  final String icon;
  final String title;
  final String subtitle;
  final String tooltip;
  final String tone; // 'neutral' | 'primary' | 'secondary' | 'tertiary'
  final String? actionId;
  final Map<String, dynamic> actionParams;
  final String? modalTitle;
  final PluginUiNode? modalBody;

  factory PluginDockCapsuleSpec.fromJson(dynamic raw) {
    final m = raw is Map ? raw : const <String, dynamic>{};
    final rawParams = m['actionParams'];
    return PluginDockCapsuleSpec(
      id: (m['id'] ?? '').toString().trim(),
      icon: (m['icon'] ?? 'info').toString().trim(),
      title: (m['title'] ?? m['label'] ?? '').toString().trim(),
      subtitle: (m['subtitle'] ?? '').toString().trim(),
      tooltip: (m['tooltip'] ?? '').toString().trim(),
      tone: (m['tone'] ?? 'neutral').toString().trim(),
      actionId: m['actionId']?.toString().trim(),
      actionParams: rawParams is Map
          ? Map<String, dynamic>.from(rawParams)
          : const <String, dynamic>{},
      modalTitle: m['modalTitle']?.toString(),
      modalBody: m['modalBody'] != null
          ? PluginUiNode.fromJson(m['modalBody'])
          : null,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'icon': icon,
    'title': title,
    if (subtitle.isNotEmpty) 'subtitle': subtitle,
    if (tooltip.isNotEmpty) 'tooltip': tooltip,
    'tone': tone,
    if (actionId != null && actionId!.isNotEmpty) 'actionId': actionId,
    if (actionParams.isNotEmpty) 'actionParams': actionParams,
    if (modalTitle != null) 'modalTitle': modalTitle,
    if (modalBody != null) 'modalBody': modalBody!.toJson(),
  };
}

/// A custom board card registered by a plugin into the main homework board
/// (similar to the AI completion order suggestion card, with full visual freedom).
class PluginBoardCardSpec {
  const PluginBoardCardSpec({
    required this.id,
    this.title = '',
    this.icon = '',
    this.placement = 'lightest',
    this.weight = 5.5,
    this.maxSubjects = 0,
    this.showWhenEmpty = false,
    this.scrollable = true,
    this.visible = true,
    this.style = const <String, dynamic>{},
    this.artBack = const <Map<String, dynamic>>[],
    this.artFront = const <Map<String, dynamic>>[],
    this.artViewBox = const <double>[400, 240],
    this.body,
    this.actionId,
    this.actionParams = const <String, dynamic>{},
    this.modalTitle,
    this.modalBody,
  });

  final String id;
  final String title;
  final String icon;
  final String placement; // 'lightest' | 'first' | 'last'
  final double weight; // 2.0 .. 14.0
  final int maxSubjects; // 0 = no limit
  final bool showWhenEmpty;
  final bool scrollable;
  final bool visible;
  final Map<String, dynamic> style;
  final List<Map<String, dynamic>> artBack;
  final List<Map<String, dynamic>> artFront;
  final List<double> artViewBox;
  final PluginUiNode? body;
  final String? actionId;
  final Map<String, dynamic> actionParams;
  final String? modalTitle;
  final PluginUiNode? modalBody;

  int get flexWeight => (weight.clamp(2.0, 14.0) * 10).round();

  static List<Map<String, dynamic>> _parseArtList(dynamic raw) {
    if (raw is! List) return const <Map<String, dynamic>>[];
    return <Map<String, dynamic>>[
      for (final item in raw)
        if (item is Map) Map<String, dynamic>.from(item),
    ];
  }

  static List<double> _parseViewBox(dynamic raw) {
    if (raw is List && raw.length >= 2 && raw[0] is num && raw[1] is num) {
      final w = (raw[0] as num).toDouble();
      final h = (raw[1] as num).toDouble();
      if (w.isFinite && h.isFinite && w >= 16 && h >= 16) {
        return <double>[w.clamp(16, 4096), h.clamp(16, 4096)];
      }
    }
    return const <double>[400, 240];
  }

  factory PluginBoardCardSpec.fromJson(dynamic raw) {
    final m = raw is Map ? raw : const <String, dynamic>{};
    final rawStyle = m['style'];
    final rawParams = m['actionParams'];
    final rawPlacement = (m['placement'] ?? 'lightest').toString().trim();
    final placement = switch (rawPlacement) {
      'first' || 'last' || 'lightest' => rawPlacement,
      _ => 'lightest',
    };
    final rawWeight = m['weight'];
    final weight = rawWeight is num && rawWeight.isFinite
        ? rawWeight.toDouble().clamp(2.0, 14.0)
        : 5.5;
    final rawMaxSub = m['maxSubjects'];
    final maxSubjects = rawMaxSub is num
        ? rawMaxSub.toInt().clamp(0, 50)
        : 0;
    return PluginBoardCardSpec(
      id: (m['id'] ?? '').toString().trim(),
      title: (m['title'] ?? '').toString().trim(),
      icon: (m['icon'] ?? '').toString().trim(),
      placement: placement,
      weight: weight,
      maxSubjects: maxSubjects,
      showWhenEmpty: m['showWhenEmpty'] == true,
      scrollable: m['scrollable'] != false,
      visible: m['visible'] != false,
      style: rawStyle is Map
          ? Map<String, dynamic>.from(rawStyle)
          : const <String, dynamic>{},
      artBack: _parseArtList(m['artBack']),
      artFront: _parseArtList(m['artFront']),
      artViewBox: _parseViewBox(m['artViewBox']),
      body: m['body'] != null ? PluginUiNode.fromJson(m['body']) : null,
      actionId: m['actionId']?.toString().trim(),
      actionParams: rawParams is Map
          ? Map<String, dynamic>.from(rawParams)
          : const <String, dynamic>{},
      modalTitle: m['modalTitle']?.toString(),
      modalBody: m['modalBody'] != null
          ? PluginUiNode.fromJson(m['modalBody'])
          : null,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    if (title.isNotEmpty) 'title': title,
    if (icon.isNotEmpty) 'icon': icon,
    if (placement != 'lightest') 'placement': placement,
    if (weight != 5.5) 'weight': weight,
    if (maxSubjects > 0) 'maxSubjects': maxSubjects,
    if (showWhenEmpty) 'showWhenEmpty': showWhenEmpty,
    if (!scrollable) 'scrollable': scrollable,
    if (!visible) 'visible': visible,
    if (style.isNotEmpty) 'style': style,
    if (artBack.isNotEmpty) 'artBack': artBack,
    if (artFront.isNotEmpty) 'artFront': artFront,
    if (artViewBox.length >= 2 &&
        (artViewBox[0] != 400 || artViewBox[1] != 240))
      'artViewBox': artViewBox,
    if (body != null) 'body': body!.toJson(),
    if (actionId != null && actionId!.isNotEmpty) 'actionId': actionId,
    if (actionParams.isNotEmpty) 'actionParams': actionParams,
    if (modalTitle != null) 'modalTitle': modalTitle,
    if (modalBody != null) 'modalBody': modalBody!.toJson(),
  };
}

/// Action command returned by a declarative button or external TS/JS runtime.
class PluginActionResult {
  const PluginActionResult({
    this.notice,
    this.isError = false,
    this.copyText,
    this.openPageKey,
    this.modalTitle,
    this.modalBody,
    this.settingPatches = const <String, dynamic>{},
    this.storagePatches = const <String, dynamic>{},
    this.addHomework,
    this.navigateDate,
    this.pageBodyOverride,
    this.overridePageKey,
    this.boardCardUpdates = const <String, PluginBoardCardSpec?>{},
  });

  final String? notice;
  final bool isError;
  final String? copyText;
  final String? openPageKey;
  final String? modalTitle;
  final PluginUiNode? modalBody;
  final Map<String, dynamic> settingPatches;
  final Map<String, dynamic> storagePatches;
  final Map<String, dynamic>? addHomework;
  final String? navigateDate;
  final PluginUiNode? pageBodyOverride;
  final String? overridePageKey;
  final Map<String, PluginBoardCardSpec?> boardCardUpdates;

  static Map<String, PluginBoardCardSpec?> parseBoardCardUpdates(dynamic raw) {
    if (raw is! Map) return const <String, PluginBoardCardSpec?>{};
    final validId = RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9._-]{0,63}$');
    final out = <String, PluginBoardCardSpec?>{};
    for (final entry in raw.entries) {
      final id = entry.key.toString().trim();
      if (!validId.hasMatch(id)) continue;
      if (entry.value == null) {
        out[id] = null;
      } else if (entry.value is Map) {
        final merged = <String, dynamic>{
          ...Map<String, dynamic>.from(entry.value as Map),
          'id': id,
        };
        out[id] = PluginBoardCardSpec.fromJson(merged);
      }
      if (out.length >= 8) break;
    }
    return out;
  }

  factory PluginActionResult.fromJson(dynamic raw) {
    if (raw is! Map) return const PluginActionResult();
    final patches = raw['settingPatches'];
    final storage = raw['storagePatches'];
    final addHw = raw['addHomework'];
    final cardUpdates = <String, PluginBoardCardSpec?>{
      ...parseBoardCardUpdates(raw['boardCardUpdates']),
    };
    if (raw['boardCardOverride'] is Map) {
      final cardMap = Map<String, dynamic>.from(raw['boardCardOverride'] as Map);
      final cid = (raw['overrideCardId'] ?? cardMap['id'] ?? '').toString().trim();
      if (RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9._-]{0,63}$').hasMatch(cid)) {
        cardMap['id'] = cid;
        cardUpdates[cid] = PluginBoardCardSpec.fromJson(cardMap);
      }
    }
    return PluginActionResult(
      notice: raw['notice']?.toString(),
      isError: raw['isError'] == true,
      copyText: raw['copyText']?.toString(),
      openPageKey: raw['openPageKey']?.toString(),
      modalTitle: raw['modalTitle']?.toString(),
      modalBody: raw['modalBody'] != null
          ? PluginUiNode.fromJson(raw['modalBody'])
          : null,
      settingPatches: patches is Map
          ? Map<String, dynamic>.from(patches)
          : const <String, dynamic>{},
      storagePatches: storage is Map
          ? Map<String, dynamic>.from(storage)
          : const <String, dynamic>{},
      addHomework: addHw is Map ? Map<String, dynamic>.from(addHw) : null,
      navigateDate: raw['navigateDate']?.toString(),
      pageBodyOverride: raw['pageBodyOverride'] != null
          ? PluginUiNode.fromJson(raw['pageBodyOverride'])
          : null,
      overridePageKey: raw['overridePageKey']?.toString(),
      boardCardUpdates: cardUpdates,
    );
  }
}

/// One supervised Node worker. Each service gets its own lifetime and state.
class PluginServiceSpec {
  const PluginServiceSpec(this.id, this.label, this.intervalSec);
  final String id, label;
  final int intervalSec;
  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    if (intervalSec > 0) 'intervalSec': intervalSec,
  };
}

/// Complete plugin manifest loaded from built-in specs, `<dataDir>/plugins/`, or Central Control.
class ZuoyetiePluginManifest {
  const ZuoyetiePluginManifest({
    required this.id,
    required this.name,
    required this.version,
    required this.author,
    this.description = '',
    this.icon = 'extension',
    this.permissions = const <String>[],
    this.settingsPages = const [],
    this.backgroundServices = const [],
    this.dockPages = const <PluginDockPageSpec>[],
    this.dockButtons = const <PluginDockButtonSpec>[],
    this.dockCapsules = const <PluginDockCapsuleSpec>[],
    this.boardCards = const <PluginBoardCardSpec>[],
    this.settings = const <PluginSettingSpec>[],
    this.runtimeScript,
    this.sourceDir,
    this.isBuiltin = false,
    this.defaultEnabled = true,
    this.refreshIntervalSec = 0,
  });

  final String id;
  final String name;
  final String version;
  final String author;
  final String description;
  final String icon;
  final List<String> permissions;
  final List<PluginDockPageSpec> settingsPages;
  final List<PluginServiceSpec> backgroundServices;
  final List<PluginDockPageSpec> dockPages;
  final List<PluginDockButtonSpec> dockButtons;
  final List<PluginDockCapsuleSpec> dockCapsules;
  final List<PluginBoardCardSpec> boardCards;
  final List<PluginSettingSpec> settings;
  final String? runtimeScript;
  final String? sourceDir;
  final bool isBuiltin;
  final bool defaultEnabled;
  final int refreshIntervalSec;

  String fullPageKey(String pageId) => '$id::$pageId';
  String fullButtonKey(String buttonId) => '$id::$buttonId';
  String fullCapsuleKey(String capsuleId) => '$id::$capsuleId';
  String fullBoardCardKey(String cardId) => '$id::$cardId';

  /// Section 6: Strict explicit permission check — empty permissions = deny all,
  /// no `*` wildcard, and homework/checkin writes are permanently disallowed.
  bool hasPermission(String permission) {
    if (permission == 'homework:write' || permission == 'checkin:write') {
      return false;
    }
    return permissions.contains(permission);
  }

  Map<String, dynamic> defaultSettingsMap() => <String, dynamic>{
    for (final s in settings)
      if (s.key.isNotEmpty && s.defaultValue != null) s.key: s.defaultValue,
  };

  static ZuoyetiePluginManifest? tryParseJson(
    String rawJson, {
    String? sourceDir,
    bool isBuiltin = false,
  }) {
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map) return null;
      return fromJson(decoded, sourceDir: sourceDir, isBuiltin: isBuiltin);
    } catch (_) {
      return null;
    }
  }

  static ZuoyetiePluginManifest? fromJson(
    dynamic raw, {
    String? sourceDir,
    bool isBuiltin = false,
  }) {
    if (raw is! Map) return null;
    final id = (raw['id'] ?? '').toString().trim();
    final name = (raw['name'] ?? '').toString().trim();
    if (id.isEmpty || name.isEmpty) return null;

    final perms = raw['permissions'] is List<dynamic>
        ? (raw['permissions'] as List<dynamic>)
              .map((e) => e.toString().trim())
              .where((e) => e.isNotEmpty)
              .toList()
        : const <String>[];
    final pages = raw['dockPages'] is List<dynamic>
        ? (raw['dockPages'] as List<dynamic>)
              .map(PluginDockPageSpec.fromJson)
              .where((p) => p.id.isNotEmpty)
              .toList()
        : const <PluginDockPageSpec>[];
    final buttons = raw['dockButtons'] is List<dynamic>
        ? (raw['dockButtons'] as List<dynamic>)
              .map(PluginDockButtonSpec.fromJson)
              .where((b) => b.id.isNotEmpty)
              .toList()
        : const <PluginDockButtonSpec>[];
    final capsules = raw['dockCapsules'] is List<dynamic>
        ? (raw['dockCapsules'] as List<dynamic>)
              .map(PluginDockCapsuleSpec.fromJson)
              .where((c) => c.id.isNotEmpty && c.title.isNotEmpty)
              .toList()
        : const <PluginDockCapsuleSpec>[];
    final settings = raw['settings'] is List<dynamic>
        ? (raw['settings'] as List<dynamic>)
              .map(PluginSettingSpec.fromJson)
              .where(
                (s) => s.key.isNotEmpty || s.type == PluginSettingType.action,
              )
              .toList()
        : const <PluginSettingSpec>[];

    final settingsPages = <PluginDockPageSpec>[];
    final services = <PluginServiceSpec>[];
    final validId = RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9._-]{0,63}$');
    final rawPages = raw['settingsPages'] ?? const <dynamic>[];
    final rawServices = raw['backgroundServices'] ?? const <dynamic>[];
    final rawBoardCards = raw['boardCards'] ?? const <dynamic>[];
    if (rawPages is! List ||
        rawPages.length > 12 ||
        rawServices is! List ||
        rawServices.length > 4 ||
        rawBoardCards is! List ||
        rawBoardCards.length > 8) {
      return null;
    }
    if (rawBoardCards.isNotEmpty && !perms.contains('board:widget')) {
      return null;
    }
    final boardCards = <PluginBoardCardSpec>[];
    for (final item in rawBoardCards) {
      if (item is! Map || item['id'] is! String) return null;
      final card = PluginBoardCardSpec.fromJson(item);
      if (!validId.hasMatch(card.id) ||
          boardCards.any((c) => c.id == card.id)) {
        return null;
      }
      if (card.body == null &&
          card.artBack.isEmpty &&
          card.artFront.isEmpty &&
          card.title.isEmpty) {
        return null;
      }
      boardCards.add(card);
    }
    if (rawPages.isNotEmpty && !perms.contains('settings:register')) {
      return null;
    }
    for (final item in rawPages) {
      if (item is! Map ||
          item['body'] is! Map ||
          item['id'] is! String ||
          item['label'] is! String) {
        return null;
      }
      final page = PluginDockPageSpec.fromJson(item);
      if (!validId.hasMatch(page.id) ||
          page.label.isEmpty ||
          settingsPages.any((p) => p.id == page.id)) {
        return null;
      }
      if (item.containsKey('settingKeys') &&
          (item['settingKeys'] is! List ||
              (item['settingKeys'] as List).any(
                (k) => !settings.any((s) => s.key == k),
              ))) {
        return null;
      }
      settingsPages.add(page);
    }
    if (rawServices.isNotEmpty &&
        (!(raw['runtimeScript'] is String &&
                (raw['runtimeScript'] as String).trim().isNotEmpty) ||
            ![
              'runtime:node',
              'timer:schedule',
              'network:fetch',
            ].every(perms.contains))) {
      return null;
    }
    for (final item in rawServices) {
      if (item is! Map) return null;
      final id = item['id'], sec = item['intervalSec'] ?? 0;
      if (id is! String ||
          !validId.hasMatch(id) ||
          services.any((s) => s.id == id) ||
          sec is! int ||
          (sec != 0 && (sec < 5 || sec > 86400))) {
        return null;
      }
      services.add(PluginServiceSpec(id, item['label']?.toString() ?? id, sec));
    }
    return ZuoyetiePluginManifest(
      settingsPages: settingsPages,
      backgroundServices: services,
      id: id,
      name: name,
      version: (raw['version'] ?? '1.0.0').toString().trim(),
      author: (raw['author'] ?? '社区开发者').toString().trim(),
      description: (raw['description'] ?? '').toString().trim(),
      icon: (raw['icon'] ?? 'extension').toString().trim(),
      permissions: perms,
      dockPages: pages,
      dockButtons: buttons,
      dockCapsules: capsules,
      boardCards: boardCards,
      settings: settings,
      runtimeScript: raw['runtimeScript']?.toString().trim(),
      sourceDir: sourceDir,
      isBuiltin: isBuiltin,
      defaultEnabled: raw['defaultEnabled'] != false,
      refreshIntervalSec: raw['refreshIntervalSec'] is num
          ? (raw['refreshIntervalSec'] as num).toInt().clamp(0, 86400)
          : 0,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'schemaVersion': 2,
    'id': id,
    'name': name,
    'version': version,
    'author': author,
    'description': description,
    'icon': icon,
    'permissions': permissions,
    if (settingsPages.isNotEmpty)
      'settingsPages': settingsPages.map((p) => p.toJson()).toList(),
    if (backgroundServices.isNotEmpty)
      'backgroundServices': backgroundServices.map((s) => s.toJson()).toList(),
    'dockPages': dockPages.map((p) => p.toJson()).toList(),
    'dockButtons': dockButtons.map((b) => b.toJson()).toList(),
    'dockCapsules': dockCapsules.map((c) => c.toJson()).toList(),
    if (boardCards.isNotEmpty)
      'boardCards': boardCards.map((c) => c.toJson()).toList(),
    'settings': settings.map((s) => s.toJson()).toList(),
    if (runtimeScript != null && runtimeScript!.isNotEmpty)
      'runtimeScript': runtimeScript,
    if (refreshIntervalSec > 0) 'refreshIntervalSec': refreshIntervalSec,
    'defaultEnabled': defaultEnabled,
  };
}
