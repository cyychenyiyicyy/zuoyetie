import 'dart:convert';
import 'dart:typed_data';
import '../../core/theme/theme_pack.dart';
import 'extension_scene.dart';

import 'package:material_ui/material_ui.dart';
import 'package:mortise/mortise.dart';

/// Complete catalog of Zuoyetie Plugin v3 permissions with human-readable Chinese labels.
/// Every capability is explicitly opt-in (empty permissions deny all; `*` is never accepted).
/// High-privilege write, interceptor, sync-provider and UI-override permissions additionally
/// require explicit local user consent per plugin version (or admin approval under Central Control).
const Map<String, String> kPluginPermissionLabels = <String, String>{
  'homework:read': '只读每日与近期多日作业及科目名',
  'homework:write': '新增、编辑、删除与批量同步作业条目',
  'subjects:read': '只读科目、作业本、常用词与备注快捷词',
  'subjects:write': '管理科目、作业本、常用词与备注快捷词',
  'checkin:read': '只读作业登记、缺交与请假概况',
  'checkin:write': '修改作业登记、缺交与请假状态',
  'dock:page': '注册底栏独立页面',
  'dock:button': '注册底栏快捷按钮',
  'dock:capsule': '注册底栏实时信息胶囊',
  'banner:top': '显示顶部信息提示条',
  'board:widget': '在看板区域渲染插件微件',
  'settings:register': '注册插件设置页和表单',
  'settings:read': '读取宿主基础偏好设置',
  'settings:write': '修改宿主基础偏好设置',
  'ui:notify': '弹出底部轻提示条',
  'ui:modal': '显示自定义对话框',
  'ui:slots': '向内置界面扩展插槽注入组件',
  'ui:override': '自定义或替换内置界面功能组件',
  'hooks:listen': '监听平台生命周期与用户操作事件',
  'hooks:intercept': '拦截并可拒绝或修改平台操作（如背景图审查、提交校验）',
  'sync:provider': '注册自定义远程连接与云同步引擎',
  'clipboard:write': '复制文本到剪贴板',
  'storage:kv': '读写插件私有持久化存储',
  'network:fetch': '运行时发起网络请求',
  'timer:schedule': '定时刷新与后台调度',
  'theme:read': '读取当前主题与集控学校信息',
  'theme:write': '切换界面主题、字号缩放与修改卡片样式',
  'runtime:node': '运行本地 TypeScript/Node.js 脚本（集控下需管理员显式放行）',
  'script': '在隔离 QuickJS 沙箱中运行扩展脚本',
  'ui:overlay': '显示浮层提示与背景装饰',
  'ui:route': '注册扩展子页面与路由',
  'ui:layout': '自定义看板卡片排布',
  'ui:motion': '启用扩展动效与过渡动画',
  'host:read': '只读作业帖看板概况（日期、科目与数量）',
  'host:command': '调用宿主声明的安全命令',
  'net:fetch': '受控 HTTPS 域名访问',
};

/// Permissions that mutate host data, intercept user actions, replace built-in UI,
/// or supply a custom remote sync transport — require explicit per-version consent.
const Set<String> kSensitivePluginPermissions = <String>{
  'homework:write',
  'subjects:write',
  'checkin:write',
  'settings:write',
  'theme:write',
  'hooks:intercept',
  'sync:provider',
  'ui:override',
};

/// All lifecycle & operation hook events supported by the Zuoyetie Plugin v3 host.
const Set<String> kPluginHookEvents = <String>{
  'cardStyle.beforeSetBackground',
  'cardStyle.beforeAddSticker',
  'cardStyle.beforeSave',
  'homework.beforeAdd',
  'homework.afterAdd',
  'homework.beforeUpdate',
  'homework.afterUpdate',
  'homework.beforeDelete',
  'homework.afterDelete',
  'theme.beforeChange',
  'theme.afterChange',
  'sync.beforePush',
  'sync.afterPush',
  'sync.onPull',
  'app.onStartup',
};

/// All non-destructive UI extension slots across the entire application.
const Set<String> kPluginUiSlots = <String>{
  'titleBar.trailing',
  'board.top',
  'board.center',
  'board.bottom',
  'subjectCard.header',
  'subjectCard.footer',
  'dock.leading',
  'dock.trailing',
  'editor.top',
  'editor.footer',
  'miniWindow.top',
};

/// All built-in UI surfaces that a plugin with `ui:override` can customize or replace.
const Map<String, String> kPluginUiOverrideTargetLabels = <String, String>{
  'titleBar': '顶部窗口标题栏',
  'boardEmpty': '空看板引导界面',
  'boardView': '主作业看板区域',
  'subjectCard': '科目作业卡片',
  'aiOrderCard': 'AI 完成顺序建议卡片',
  'bottomDock': '底部浮动工具栏',
  'checkinBoard': '缺交登记看板',
  'miniWindow': '置顶小窗模式界面',
  'syncPanel': '连接与同步面板',
  'homeworkEditorExtra': '添加作业扩展区域',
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

/// Lifecycle or operation hook registered by a plugin (`before` can intercept/reject/modify;
/// `after` observes completed mutations).
class PluginHookSpec {
  const PluginHookSpec({
    required this.id,
    required this.event,
    this.mode = 'after',
    this.priority = 50,
    this.timeoutMs = 8000,
    this.label = '',
  });

  final String id;
  final String event;
  final String mode; // 'before' | 'after'
  final int priority; // 0..100, higher runs earlier
  final int timeoutMs; // 500..15000
  final String label;

  bool get isBefore => mode == 'before';

  factory PluginHookSpec.fromJson(dynamic raw) {
    final m = raw is Map ? raw : const <String, dynamic>{};
    final event = (m['event'] ?? '').toString().trim();
    final inferredMode = event.contains('.before') ? 'before' : 'after';
    final rawMode = (m['mode'] ?? inferredMode).toString().trim().toLowerCase();
    final mode = rawMode == 'before' ? 'before' : 'after';
    final rawPri = m['priority'];
    final priority = rawPri is num ? rawPri.toInt().clamp(0, 100) : 50;
    final rawTimeout = m['timeoutMs'];
    final timeoutMs = rawTimeout is num
        ? rawTimeout.toInt().clamp(500, 15000)
        : 8000;
    return PluginHookSpec(
      id: (m['id'] ?? '').toString().trim(),
      event: event,
      mode: mode,
      priority: priority,
      timeoutMs: timeoutMs,
      label: (m['label'] ?? '').toString().trim(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'event': event,
    'mode': mode,
    if (priority != 50) 'priority': priority,
    if (timeoutMs != 8000) 'timeoutMs': timeoutMs,
    if (label.isNotEmpty) 'label': label,
  };
}

/// Decision returned after running a `before*` interceptor hook chain.
class PluginHookDecision {
  const PluginHookDecision({
    this.allow = true,
    this.plugin,
    this.rejectTitle,
    this.rejectMessage,
    this.modalTitle,
    this.modalBody,
    this.notice,
    this.isError = false,
    this.modified = const <String, dynamic>{},
  });

  final bool allow;
  final ZuoyetiePluginManifest? plugin;
  final String? rejectTitle;
  final String? rejectMessage;
  final String? modalTitle;
  final PluginUiNode? modalBody;
  final String? notice;
  final bool isError;
  final Map<String, dynamic> modified;
}

/// A non-destructive widget mounted into any named host UI extension slot.
class PluginUiSlotSpec {
  const PluginUiSlotSpec({
    required this.id,
    required this.slot,
    required this.body,
    this.order = 50,
    this.visible = true,
  });

  final String id;
  final String slot;
  final PluginUiNode body;
  final int order;
  final bool visible;

  factory PluginUiSlotSpec.fromJson(dynamic raw) {
    final m = raw is Map ? raw : const <String, dynamic>{};
    return PluginUiSlotSpec(
      id: (m['id'] ?? '').toString().trim(),
      slot: (m['slot'] ?? '').toString().trim(),
      body: PluginUiNode.fromJson(m['body']),
      order: m['order'] is num ? (m['order'] as num).toInt().clamp(0, 1000) : 50,
      visible: m['visible'] != false,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'slot': slot,
    if (order != 50) 'order': order,
    if (!visible) 'visible': visible,
    'body': body.toJson(),
  };
}

/// Full replacement / customization for a built-in host UI surface.
class PluginUiOverrideSpec {
  const PluginUiOverrideSpec({
    required this.id,
    required this.target,
    required this.body,
    this.label = '',
    this.visible = true,
  });

  final String id;
  final String target;
  final PluginUiNode body;
  final String label;
  final bool visible;

  factory PluginUiOverrideSpec.fromJson(dynamic raw) {
    final m = raw is Map ? raw : const <String, dynamic>{};
    return PluginUiOverrideSpec(
      id: (m['id'] ?? '').toString().trim(),
      target: (m['target'] ?? '').toString().trim(),
      body: PluginUiNode.fromJson(m['body']),
      label: (m['label'] ?? '').toString().trim(),
      visible: m['visible'] != false,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'target': target,
    if (label.isNotEmpty) 'label': label,
    if (!visible) 'visible': visible,
    'body': body.toJson(),
  };
}

/// Custom remote connection / cloud synchronization engine contributed by a plugin.
class PluginSyncProviderSpec {
  const PluginSyncProviderSpec({
    required this.id,
    required this.name,
    this.description = '',
    this.icon = 'sync',
    this.pushAction = 'sync.push',
    this.pullAction = 'sync.pull',
    this.testAction = 'sync.test',
    this.settingKeys = const <String>[],
  });

  final String id;
  final String name;
  final String description;
  final String icon;
  final String pushAction;
  final String pullAction;
  final String testAction;
  final List<String> settingKeys;

  factory PluginSyncProviderSpec.fromJson(dynamic raw) {
    final m = raw is Map ? raw : const <String, dynamic>{};
    return PluginSyncProviderSpec(
      id: (m['id'] ?? '').toString().trim(),
      name: (m['name'] ?? m['label'] ?? '').toString().trim(),
      description: (m['description'] ?? m['subtitle'] ?? '').toString().trim(),
      icon: (m['icon'] ?? 'sync').toString().trim(),
      pushAction: (m['pushAction'] ?? 'sync.push').toString().trim(),
      pullAction: (m['pullAction'] ?? 'sync.pull').toString().trim(),
      testAction: (m['testAction'] ?? 'sync.test').toString().trim(),
      settingKeys: m['settingKeys'] is List
          ? (m['settingKeys'] as List).whereType<String>().toList()
          : const <String>[],
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'name': name,
    if (description.isNotEmpty) 'description': description,
    if (icon != 'sync') 'icon': icon,
    if (pushAction != 'sync.push') 'pushAction': pushAction,
    if (pullAction != 'sync.pull') 'pullAction': pullAction,
    if (testAction != 'sync.test') 'testAction': testAction,
    if (settingKeys.isNotEmpty) 'settingKeys': settingKeys,
  };
}

/// Action command returned by a declarative button, hook, sync provider, or external TS/JS runtime.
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
    this.homeworkMutations = const <Map<String, dynamic>>[],
    this.checkinMutations = const <Map<String, dynamic>>[],
    this.prefsPatches = const <String, dynamic>{},
    this.navigateDate,
    this.pageBodyOverride,
    this.overridePageKey,
    this.boardCardUpdates = const <String, PluginBoardCardSpec?>{},
    this.uiSlotUpdates = const <String, PluginUiSlotSpec?>{},
    this.uiOverrideUpdates = const <String, PluginUiOverrideSpec?>{},
    this.allow,
    this.rejectTitle,
    this.rejectMessage,
    this.modified = const <String, dynamic>{},
    this.syncResult,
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
  final List<Map<String, dynamic>> homeworkMutations;
  final List<Map<String, dynamic>> checkinMutations;
  final Map<String, dynamic> prefsPatches;
  final String? navigateDate;
  final PluginUiNode? pageBodyOverride;
  final String? overridePageKey;
  final Map<String, PluginBoardCardSpec?> boardCardUpdates;
  final Map<String, PluginUiSlotSpec?> uiSlotUpdates;
  final Map<String, PluginUiOverrideSpec?> uiOverrideUpdates;
  final bool? allow;
  final String? rejectTitle;
  final String? rejectMessage;
  final Map<String, dynamic> modified;
  final Map<String, dynamic>? syncResult;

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

  static Map<String, PluginUiSlotSpec?> parseUiSlotUpdates(dynamic raw) {
    if (raw is! Map) return const <String, PluginUiSlotSpec?>{};
    final validId = RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9._-]{0,63}$');
    final out = <String, PluginUiSlotSpec?>{};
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
        final spec = PluginUiSlotSpec.fromJson(merged);
        if (kPluginUiSlots.contains(spec.slot)) {
          out[id] = spec;
        }
      }
      if (out.length >= 16) break;
    }
    return out;
  }

  static Map<String, PluginUiOverrideSpec?> parseUiOverrideUpdates(dynamic raw) {
    if (raw is! Map) return const <String, PluginUiOverrideSpec?>{};
    final validId = RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9._-]{0,63}$');
    final out = <String, PluginUiOverrideSpec?>{};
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
        final spec = PluginUiOverrideSpec.fromJson(merged);
        if (kPluginUiOverrideTargetLabels.containsKey(spec.target)) {
          out[id] = spec;
        }
      }
      if (out.length >= 12) break;
    }
    return out;
  }

  static List<Map<String, dynamic>> _parseMapList(dynamic raw) {
    if (raw is! List) return const <Map<String, dynamic>>[];
    return <Map<String, dynamic>>[
      for (final item in raw)
        if (item is Map) Map<String, dynamic>.from(item),
    ];
  }

  factory PluginActionResult.fromJson(dynamic raw) {
    if (raw is! Map) return const PluginActionResult();
    final patches = raw['settingPatches'];
    final storage = raw['storagePatches'];
    final addHw = raw['addHomework'];
    final prefs = raw['prefsPatches'];
    final mod = raw['modified'];
    final syncRes = raw['syncResult'];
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
      homeworkMutations: _parseMapList(raw['homeworkMutations']),
      checkinMutations: _parseMapList(raw['checkinMutations']),
      prefsPatches: prefs is Map
          ? Map<String, dynamic>.from(prefs)
          : const <String, dynamic>{},
      navigateDate: raw['navigateDate']?.toString(),
      pageBodyOverride: raw['pageBodyOverride'] != null
          ? PluginUiNode.fromJson(raw['pageBodyOverride'])
          : null,
      overridePageKey: raw['overridePageKey']?.toString(),
      boardCardUpdates: cardUpdates,
      uiSlotUpdates: parseUiSlotUpdates(raw['uiSlotUpdates']),
      uiOverrideUpdates: parseUiOverrideUpdates(raw['uiOverrideUpdates']),
      allow: raw['allow'] is bool ? raw['allow'] as bool : null,
      rejectTitle: raw['rejectTitle']?.toString(),
      rejectMessage: raw['rejectMessage']?.toString(),
      modified: mod is Map
          ? Map<String, dynamic>.from(mod)
          : const <String, dynamic>{},
      syncResult: syncRes is Map ? Map<String, dynamic>.from(syncRes) : null,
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
/// Read-only tombstone describing a legacy `.ztp` / `manifest.json` plugin
/// directory left on disk from pre-v2.1.0 versions. Never executed; surfaced
/// so users upgrading to v2.1.0 see a clear migration notice and can remove it.
class DeprecatedLegacyPlugin {
  const DeprecatedLegacyPlugin({
    required this.id,
    required this.name,
    this.version = '',
    this.sourceDir,
  });

  final String id;
  final String name;
  final String version;
  final String? sourceDir;
}

/// Immutable metadata linking a unified plugin entry to a verified Mortise package.
class MortiseExtensionMeta {
  const MortiseExtensionMeta({
    required this.package,
    required this.archiveBytes,
    this.themePack,
    this.hasDescriptor = false,
  });

  final MortisePackage package;
  final Uint8List archiveBytes;
  final ThemePack? themePack;
  final bool hasDescriptor;

  String get digest => package.digest;
  bool get hasScript => package.source != null;
  bool get isThemeOnly =>
      package.source == null && (package.theme.isNotEmpty || themePack != null);
}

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
    this.hooks = const <PluginHookSpec>[],
    this.uiSlots = const <PluginUiSlotSpec>[],
    this.uiOverrides = const <PluginUiOverrideSpec>[],
    this.syncProviders = const <PluginSyncProviderSpec>[],
    this.settings = const <PluginSettingSpec>[],
    this.runtimeScript,
    this.sourceDir,
    this.isBuiltin = false,
    this.defaultEnabled = true,
    this.extension,
    this.mortise,
    this.verifiedBundle,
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
  final List<PluginHookSpec> hooks;
  final List<PluginUiSlotSpec> uiSlots;
  final List<PluginUiOverrideSpec> uiOverrides;
  final List<PluginSyncProviderSpec> syncProviders;
  final List<PluginSettingSpec> settings;
  final String? runtimeScript;
  final String? sourceDir;
  final bool isBuiltin;
  final bool defaultEnabled;
  final int refreshIntervalSec;
  final ExtensionScene? extension;
  final MortiseExtensionMeta? mortise;
  final String? verifiedBundle;

  bool get isMortise => mortise != null;
  String get approvalKey => mortise?.digest ?? extension?.digest ?? version;

  factory ZuoyetiePluginManifest.fromMortise(
    MortisePackage package, {
    required Uint8List archiveBytes,
    String? sourceDir,
    String? verifiedBundle,
    Map<String, dynamic>? rawManifest,
  }) {
    if (package.grants.contains('net:fetch') &&
        (package.domains == null || package.domains!.isEmpty)) {
      throw const FormatException(
        'Mortise net:fetch requires a non-empty domains allowlist',
      );
    }

    ThemePack? parsedThemePack;
    final themeAssetBytes = package.assets['assets/theme.json'];
    if (themeAssetBytes != null && package.grants.contains('theme:write')) {
      try {
        final decoded = jsonDecode(utf8.decode(themeAssetBytes));
        if (decoded is Map) {
          parsedThemePack = ThemePack.fromExtension(
            Map<String, dynamic>.from(decoded),
          );
        }
      } catch (_) {
        parsedThemePack = null;
      }
    }

    Map<String, dynamic>? descriptor;
    final descriptorBytes = package.assets['assets/zuoyetie.json'];
    if (descriptorBytes != null) {
      final decoded = jsonDecode(utf8.decode(descriptorBytes));
      if (decoded is! Map) {
        throw const FormatException('assets/zuoyetie.json must be a JSON object');
      }
      descriptor = Map<String, dynamic>.from(decoded);
    }

    final mergedPerms = <String>[...package.grants];
    if (descriptor != null && descriptor['permissions'] is List) {
      for (final rawPerm in descriptor['permissions'] as List) {
        final perm = rawPerm.toString().trim();
        if (perm == 'runtime:node') {
          throw const FormatException(
            'Mortise extensions cannot request runtime:node',
          );
        }
        if (perm.isEmpty || !kPluginPermissionLabels.containsKey(perm)) {
          throw FormatException('Unsupported Zuoyetie permission: $perm');
        }
        if (!mergedPerms.contains(perm)) mergedPerms.add(perm);
      }
    }

    ZuoyetiePluginManifest? parsedSurfaces;
    if (descriptor != null) {
      final synthetic = <String, dynamic>{
        ...descriptor,
        'id': package.id,
        'name': (descriptor['name'] ?? package.id).toString(),
        'version': package.version.toString(),
        'permissions': mergedPerms,
      };
      synthetic.remove('runtimeScript');
      synthetic.remove('backgroundServices');
      synthetic.remove('extension');
      parsedSurfaces = ZuoyetiePluginManifest.fromJson(
        synthetic,
        sourceDir: sourceDir,
        verifiedBundle: verifiedBundle,
      );
      if (parsedSurfaces == null) {
        throw const FormatException(
          'Invalid declarative extension surfaces in assets/zuoyetie.json',
        );
      }
    }

    final descriptorName = descriptor?['name']?.toString().trim() ?? '';
    final themeTitle =
        parsedThemePack?.name.trim() ??
        package.theme['title']?.toString().trim() ??
        '';
    final manifestName = rawManifest?['name']?.toString().trim() ?? '';
    final displayName = descriptorName.isNotEmpty
        ? descriptorName
        : (themeTitle.isNotEmpty
              ? themeTitle
              : (manifestName.isNotEmpty ? manifestName : package.id));
    final descriptorDesc = descriptor?['description']?.toString().trim() ?? '';
    final manifestDesc = rawManifest?['description']?.toString().trim() ?? '';
    final desc = descriptorDesc.isNotEmpty
        ? descriptorDesc
        : (manifestDesc.isNotEmpty
              ? manifestDesc
              : (package.source == null
                    ? 'Mortise 纯主题扩展包'
                    : 'Mortise 跨平台脚本与界面扩展包'));
    final author = (descriptor?['author'] ??
            rawManifest?['author'] ??
            (parsedThemePack?.author.isNotEmpty == true
                ? parsedThemePack!.author
                : 'Mortise'))
        .toString()
        .trim();
    final icon = (descriptor?['icon'] ??
            rawManifest?['icon'] ??
            (package.source == null ? 'palette' : 'extension'))
        .toString()
        .trim();

    return ZuoyetiePluginManifest(
      id: package.id,
      name: displayName,
      version: package.version.toString(),
      author: author.isEmpty ? 'Mortise' : author,
      description: desc,
      icon: icon.isEmpty ? 'extension' : icon,
      permissions: List<String>.unmodifiable(mergedPerms),
      settingsPages: parsedSurfaces?.settingsPages ?? const [],
      dockPages: parsedSurfaces?.dockPages ?? const <PluginDockPageSpec>[],
      dockButtons:
          parsedSurfaces?.dockButtons ?? const <PluginDockButtonSpec>[],
      dockCapsules:
          parsedSurfaces?.dockCapsules ?? const <PluginDockCapsuleSpec>[],
      boardCards: parsedSurfaces?.boardCards ?? const <PluginBoardCardSpec>[],
      hooks: parsedSurfaces?.hooks ?? const <PluginHookSpec>[],
      uiSlots: parsedSurfaces?.uiSlots ?? const <PluginUiSlotSpec>[],
      uiOverrides:
          parsedSurfaces?.uiOverrides ?? const <PluginUiOverrideSpec>[],
      syncProviders:
          parsedSurfaces?.syncProviders ?? const <PluginSyncProviderSpec>[],
      settings: parsedSurfaces?.settings ?? const <PluginSettingSpec>[],
      sourceDir: sourceDir,
      verifiedBundle: verifiedBundle,
      defaultEnabled: parsedSurfaces?.defaultEnabled ?? true,
      refreshIntervalSec: parsedSurfaces?.refreshIntervalSec ?? 0,
      mortise: MortiseExtensionMeta(
        package: package,
        archiveBytes: archiveBytes,
        themePack: parsedThemePack,
        hasDescriptor: descriptor != null,
      ),
    );
  }

  String fullPageKey(String pageId) => '$id::$pageId';
  String fullButtonKey(String buttonId) => '$id::$buttonId';
  String fullCapsuleKey(String capsuleId) => '$id::$capsuleId';
  String fullBoardCardKey(String cardId) => '$id::$cardId';
  String fullSlotKey(String slotId) => '$id::$slotId';
  String fullOverrideKey(String overrideId) => '$id::$overrideId';
  String fullSyncProviderKey(String providerId) => '$id::$providerId';

  /// Strict explicit permission check: empty permissions deny all, `*` wildcard
  /// is never honored, and every platform capability must be explicitly listed.
  bool hasPermission(String permission) {
    if (permission == '*' || !kPluginPermissionLabels.containsKey(permission)) {
      return false;
    }
    return permissions.contains(permission);
  }

  /// Sensitive capabilities (data writes, interceptors, UI overrides, custom sync)
  /// require explicit per-version user consent before taking effect.
  List<String> get sensitivePermissions => permissions
      .where(
        (p) =>
            mortise != null ||
            extension != null ||
            kSensitivePluginPermissions.contains(p),
      )
      .toList();

  bool get requiresPrivilegedConsent => sensitivePermissions.isNotEmpty;

  Map<String, dynamic> defaultSettingsMap() => <String, dynamic>{
    for (final s in settings)
      if (s.key.isNotEmpty && s.defaultValue != null) s.key: s.defaultValue,
  };

  static ZuoyetiePluginManifest? tryParseJson(
    String rawJson, {
    String? sourceDir,
    String? verifiedBundle,
    bool isBuiltin = false,
  }) {
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map) return null;
      return fromJson(decoded, sourceDir: sourceDir, isBuiltin: isBuiltin, verifiedBundle: verifiedBundle);
    } catch (_) {
      return null;
    }
  }

  static ZuoyetiePluginManifest? fromJson(
    dynamic raw, {
    String? sourceDir,
    String? verifiedBundle,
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
    final rawHooks = raw['hooks'] ?? const <dynamic>[];
    final rawUiSlots = raw['uiSlots'] ?? const <dynamic>[];
    final rawUiOverrides = raw['uiOverrides'] ?? const <dynamic>[];
    final rawSyncProviders = raw['syncProviders'] ?? const <dynamic>[];
    if (rawPages is! List ||
        rawPages.length > 12 ||
        rawServices is! List ||
        rawServices.length > 4 ||
        rawBoardCards is! List ||
        rawBoardCards.length > 8 ||
        rawHooks is! List ||
        rawHooks.length > 24 ||
        rawUiSlots is! List ||
        rawUiSlots.length > 16 ||
        rawUiOverrides is! List ||
        rawUiOverrides.length > 10 ||
        rawSyncProviders is! List ||
        rawSyncProviders.length > 4) {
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

    // Parse v3 hooks (before/after interceptors & listeners)
    final hooks = <PluginHookSpec>[];
    for (final item in rawHooks) {
      if (item is! Map || item['id'] is! String || item['event'] is! String) {
        return null;
      }
      final hook = PluginHookSpec.fromJson(item);
      if (!validId.hasMatch(hook.id) ||
          !kPluginHookEvents.contains(hook.event) ||
          (item['mode'] != null && item['mode'] != (hook.event.contains('.before') ? 'before' : 'after')) ||
          hooks.any((h) => h.id == hook.id)) {
        return null;
      }
      if (hook.isBefore && !perms.contains('hooks:intercept')) return null;
      if (!hook.isBefore &&
          !perms.contains('hooks:listen') &&
          !perms.contains('hooks:intercept')) {
        return null;
      }
      hooks.add(hook);
    }

    // Parse v3 UI extension slots
    if (rawUiSlots.isNotEmpty && !perms.contains('ui:slots')) return null;
    final uiSlots = <PluginUiSlotSpec>[];
    for (final item in rawUiSlots) {
      if (item is! Map ||
          item['id'] is! String ||
          item['slot'] is! String ||
          item['body'] is! Map) {
        return null;
      }
      final slot = PluginUiSlotSpec.fromJson(item);
      if (!validId.hasMatch(slot.id) ||
          !kPluginUiSlots.contains(slot.slot) ||
          uiSlots.any((s) => s.id == slot.id)) {
        return null;
      }
      uiSlots.add(slot);
    }

    // Parse v3 UI full component overrides
    if (rawUiOverrides.isNotEmpty && !perms.contains('ui:override')) {
      return null;
    }
    final uiOverrides = <PluginUiOverrideSpec>[];
    for (final item in rawUiOverrides) {
      if (item is! Map ||
          item['id'] is! String ||
          item['target'] is! String ||
          item['body'] is! Map) {
        return null;
      }
      final ov = PluginUiOverrideSpec.fromJson(item);
      if (!validId.hasMatch(ov.id) ||
          !kPluginUiOverrideTargetLabels.containsKey(ov.target) ||
          uiOverrides.any((o) => o.id == ov.id || o.target == ov.target)) {
        return null;
      }
      uiOverrides.add(ov);
    }

    // Parse v3 custom remote sync providers
    if (rawSyncProviders.isNotEmpty && !perms.contains('sync:provider')) {
      return null;
    }
    final syncProviders = <PluginSyncProviderSpec>[];
    for (final item in rawSyncProviders) {
      if (item is! Map || item['id'] is! String) return null;
      final sp = PluginSyncProviderSpec.fromJson(item);
      if (!validId.hasMatch(sp.id) ||
          sp.name.isEmpty ||
          syncProviders.any((s) => s.id == sp.id)) {
        return null;
      }
      if (item.containsKey('settingKeys') &&
          (item['settingKeys'] is! List ||
              (item['settingKeys'] as List).any(
                (k) => !settings.any((s) => s.key == k),
              ))) {
        return null;
      }
      syncProviders.add(sp);
    }

    ExtensionScene? extension;
    if (raw.containsKey('extension')) {
      try {
        extension = ExtensionScene.parse(Map<String, dynamic>.from(raw));
      } catch (_) {
        return null;
      }
    }
    return ZuoyetiePluginManifest(
      extension: extension,
      verifiedBundle: verifiedBundle,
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
      hooks: hooks,
      uiSlots: uiSlots,
      uiOverrides: uiOverrides,
      syncProviders: syncProviders,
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
    'schemaVersion': (extension != null || hooks.isNotEmpty ||
            uiSlots.isNotEmpty ||
            uiOverrides.isNotEmpty ||
            syncProviders.isNotEmpty)
        ? 3
        : 2,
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
    if (hooks.isNotEmpty) 'hooks': hooks.map((h) => h.toJson()).toList(),
    if (uiSlots.isNotEmpty)
      'uiSlots': uiSlots.map((s) => s.toJson()).toList(),
    if (uiOverrides.isNotEmpty)
      'uiOverrides': uiOverrides.map((o) => o.toJson()).toList(),
    if (syncProviders.isNotEmpty)
      'syncProviders': syncProviders.map((s) => s.toJson()).toList(),
    'settings': settings.map((s) => s.toJson()).toList(),
    if (runtimeScript != null && runtimeScript!.isNotEmpty)
      'runtimeScript': runtimeScript,
    if (refreshIntervalSec > 0) 'refreshIntervalSec': refreshIntervalSec,
    if (extension != null) 'extension': extension!.source,
    'defaultEnabled': defaultEnabled,
  };
}
