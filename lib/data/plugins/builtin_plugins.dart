import '../../domain/entities/plugin_models.dart';

/// Built-in official TypeScript-SDK showcase plugins so users can immediately
/// experience bottom-dock page switching, dock buttons, unified MD3 plugin UI,
/// and plugin settings out of the box (including on Web and clean installs).
final List<ZuoyetiePluginManifest> kBuiltinPlugins = <ZuoyetiePluginManifest>[
  const ZuoyetiePluginManifest(
    id: 'official.class-countdown',
    name: '班级倒计时与值日',
    version: '1.0.0',
    author: 'Zuoyetie Official (TypeScript SDK)',
    description: '在底栏胶囊注册「值日与倒计时」页面、快捷简报按钮与统一风格设置项。',
    icon: 'timer',
    isBuiltin: true,
    defaultEnabled: false,
    permissions: <String>[
      'homework:read',
      'clipboard:write',
      'dock:page',
      'dock:button',
      'settings:register',
      'ui:notify',
      'ui:modal',
      'timer:schedule',
    ],
    dockPages: <PluginDockPageSpec>[
      PluginDockPageSpec(
        id: 'hub',
        label: '班级助手',
        icon: 'timer',
        title: '班级倒计时与值日助手',
        subtitle: '由 TypeScript 插件 SDK 渲染，自动继承作业帖统一视觉体系',
        body: PluginUiNode(
          type: 'column',
          props: <String, dynamic>{'gap': 16},
          children: <PluginUiNode>[
            PluginUiNode(
              type: 'statGrid',
              children: <PluginUiNode>[
                PluginUiNode(
                  type: 'statCard',
                  props: <String, dynamic>{
                    'icon': 'flag',
                    'label': '{{settings.examName}}',
                    'value': '还有 {{settings.daysLeft}} 天',
                    'hint': '保持节奏，每天清完当日任务',
                    'tone': 'primary',
                  },
                ),
                PluginUiNode(
                  type: 'statCard',
                  props: <String, dynamic>{
                    'icon': 'duty',
                    'label': '今日值日小组',
                    'value': '{{settings.dutyGroup}}',
                    'hint': '放学前检查黑板、门窗与卫生角',
                    'tone': 'secondary',
                  },
                ),
                PluginUiNode(
                  type: 'statCard',
                  props: <String, dynamic>{
                    'icon': 'book',
                    'label': '当前日期作业',
                    'value': '{{homework.subjectCount}} 科 · {{homework.totalCount}} 项',
                    'hint': '{{date.display}}',
                    'tone': 'tertiary',
                  },
                ),
              ],
            ),
            PluginUiNode(
              type: 'section',
              props: <String, dynamic>{
                'title': '今日班务提醒',
                'icon': 'bell',
                'badge': '{{settings.remindTime}} 提醒',
              },
              children: <PluginUiNode>[
                PluginUiNode(
                  type: 'notice',
                  props: <String, dynamic>{
                    'icon': 'sparkle',
                    'title': '{{settings.slogan}}',
                    'body': '可在「设置 -> 插件扩展」中随时修改倒计时天数、值日小组与口号，页面实时同步。',
                  },
                ),
                PluginUiNode(
                  type: 'row',
                  props: <String, dynamic>{'gap': 10},
                  children: <PluginUiNode>[
                    PluginUiNode(
                      type: 'button',
                      props: <String, dynamic>{
                        'label': '复制今日班务与作业摘要',
                        'icon': 'copy',
                        'variant': 'filled',
                        'actionId': 'copySummary',
                      },
                    ),
                    PluginUiNode(
                      type: 'button',
                      props: <String, dynamic>{
                        'label': '发送测试提醒',
                        'icon': 'bell',
                        'variant': 'tonal',
                        'actionId': 'notify',
                        'actionParams': <String, dynamic>{
                          'message': '距离{{settings.examName}}还有 {{settings.daysLeft}} 天，今日值日：{{settings.dutyGroup}}',
                        },
                      },
                    ),
                    PluginUiNode(
                      type: 'button',
                      props: <String, dynamic>{
                        'label': '返回作业看板',
                        'icon': 'dashboard',
                        'variant': 'outlined',
                        'actionId': 'switchToBoard',
                      },
                    ),
                  ],
                ),
              ],
            ),
            PluginUiNode(
              type: 'section',
              props: <String, dynamic>{
                'title': '当日作业实时联动',
                'icon': 'checklist',
                'badge': '{{homework.totalCount}} 条',
              },
              children: <PluginUiNode>[PluginUiNode(type: 'homeworkSummary')],
            ),
          ],
        ),
      ),
    ],
    dockButtons: <PluginDockButtonSpec>[
      PluginDockButtonSpec(
        id: 'quick-brief',
        label: '班务简报',
        icon: 'sparkle',
        tooltip: '查看今日作业与值日倒计时简报',
        actionId: 'openModal',
        modalTitle: '今日班务与作业简报',
        modalBody: PluginUiNode(
          type: 'column',
          props: <String, dynamic>{'gap': 12},
          children: <PluginUiNode>[
            PluginUiNode(
              type: 'notice',
              props: <String, dynamic>{
                'icon': 'flag',
                'title': '{{settings.examName}} · 还有 {{settings.daysLeft}} 天',
                'body': '今日值日：{{settings.dutyGroup}}  |  日期：{{date.display}}',
              },
            ),
            PluginUiNode(type: 'homeworkSummary'),
            PluginUiNode(
              type: 'row',
              props: <String, dynamic>{'gap': 10},
              children: <PluginUiNode>[
                PluginUiNode(
                  type: 'button',
                  props: <String, dynamic>{
                    'label': '复制文本发班级群',
                    'icon': 'copy',
                    'variant': 'filled',
                    'actionId': 'copySummary',
                  },
                ),
                PluginUiNode(
                  type: 'button',
                  props: <String, dynamic>{
                    'label': '打开完整插件页',
                    'icon': 'timer',
                    'variant': 'tonal',
                    'actionId': 'openPage',
                    'actionParams': <String, dynamic>{
                      'pageKey': 'official.class-countdown::hub',
                    },
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    ],
    settings: <PluginSettingSpec>[
      PluginSettingSpec(
        key: 'examName',
        type: PluginSettingType.text,
        label: '倒计时目标名称',
        subtitle: '显示在班级助手页面与简报弹窗顶部',
        defaultValue: '期末学业检测',
      ),
      PluginSettingSpec(
        key: 'daysLeft',
        type: PluginSettingType.slider,
        label: '剩余天数',
        subtitle: '拖动调整目标倒计时天数',
        defaultValue: 28,
        min: 1,
        max: 180,
        step: 1,
      ),
      PluginSettingSpec(
        key: 'dutyGroup',
        type: PluginSettingType.select,
        label: '今日值日小组',
        subtitle: '快速切换今天负责教室卫生的小组',
        defaultValue: '第三小组',
        options: <PluginSettingOption>[
          PluginSettingOption(value: '第一小组', label: '第一小组'),
          PluginSettingOption(value: '第二小组', label: '第二小组'),
          PluginSettingOption(value: '第三小组', label: '第三小组'),
          PluginSettingOption(value: '第四小组', label: '第四小组'),
        ],
      ),
      PluginSettingSpec(
        key: 'remindTime',
        type: PluginSettingType.text,
        label: '放学提醒时间',
        subtitle: '展示在班务卡片右上角',
        defaultValue: '17:20',
      ),
      PluginSettingSpec(
        key: 'slogan',
        type: PluginSettingType.text,
        label: '班级寄语',
        subtitle: '展示在班级助手提示条中',
        defaultValue: '今日事今日毕，认真书写每一项作业',
      ),
      PluginSettingSpec(
        key: 'enableBanner',
        type: PluginSettingType.toggle,
        label: '允许底栏快捷弹窗',
        subtitle: '在底部工具栏显示「班务简报」胶囊按钮',
        defaultValue: true,
      ),
    ],
  ),
  const ZuoyetiePluginManifest(
    id: 'official.classroom-weather',
    name: '今日天气胶囊',
    version: '1.0.0',
    author: 'Zuoyetie Official (TypeScript SDK)',
    description: '在底栏注册实时信息胶囊，展示今日天气、气温与穿衣提示，点击可查看天气详情。',
    icon: 'sun',
    isBuiltin: true,
    defaultEnabled: false,
    permissions: <String>[
      'dock:capsule',
      'settings:register',
      'ui:notify',
      'ui:modal',
      'timer:schedule',
    ],
    dockCapsules: <PluginDockCapsuleSpec>[
      PluginDockCapsuleSpec(
        id: 'today-weather',
        icon: 'sun',
        title: '{{settings.weatherText}} {{settings.temperature}}°C',
        subtitle: '{{settings.city}} · {{settings.airQuality}}',
        tooltip: '点击查看今日教室天气详情',
        tone: 'tertiary',
        actionId: 'openModal',
        modalTitle: '{{settings.city}} · 今日天气与穿衣提示',
        modalBody: PluginUiNode(
          type: 'column',
          props: <String, dynamic>{'gap': 14},
          children: <PluginUiNode>[
            PluginUiNode(
              type: 'statGrid',
              children: <PluginUiNode>[
                PluginUiNode(
                  type: 'statCard',
                  props: <String, dynamic>{
                    'icon': 'sun',
                    'label': '今日天气',
                    'value': '{{settings.weatherText}}',
                    'hint': '城市：{{settings.city}}',
                    'tone': 'primary',
                  },
                ),
                PluginUiNode(
                  type: 'statCard',
                  props: <String, dynamic>{
                    'icon': 'thermometer',
                    'label': '当前气温',
                    'value': '{{settings.temperature}}°C',
                    'hint': '空气质量：{{settings.airQuality}}',
                    'tone': 'tertiary',
                  },
                ),
              ],
            ),
            PluginUiNode(
              type: 'notice',
              props: <String, dynamic>{
                'icon': 'air',
                'title': '校园穿衣与通风建议',
                'body': '{{settings.tip}}',
              },
            ),
          ],
        ),
      ),
    ],
    settings: <PluginSettingSpec>[
      PluginSettingSpec(
        key: 'city',
        type: PluginSettingType.text,
        label: '所在城市',
        subtitle: '显示在底栏天气胶囊副标题中',
        defaultValue: '厦门',
      ),
      PluginSettingSpec(
        key: 'weatherText',
        type: PluginSettingType.select,
        label: '天气状况',
        subtitle: '可配合外部天气脚本自动更新',
        defaultValue: '晴',
        options: <PluginSettingOption>[
          PluginSettingOption(value: '晴', label: '晴'),
          PluginSettingOption(value: '多云', label: '多云'),
          PluginSettingOption(value: '小雨', label: '小雨'),
          PluginSettingOption(value: '小雪', label: '小雪'),
        ],
      ),
      PluginSettingSpec(
        key: 'temperature',
        type: PluginSettingType.slider,
        label: '当前气温 (°C)',
        subtitle: '实时反映在底栏天气胶囊上',
        defaultValue: 18,
        min: -10,
        max: 40,
        step: 1,
      ),
      PluginSettingSpec(
        key: 'airQuality',
        type: PluginSettingType.text,
        label: '空气质量标签',
        subtitle: '显示在城市旁',
        defaultValue: '空气优',
      ),
      PluginSettingSpec(
        key: 'tip',
        type: PluginSettingType.text,
        label: '穿衣与通风提示',
        subtitle: '点击天气胶囊后在详情弹窗中显示',
        defaultValue: '白天温暖舒适，早晚微凉，建议课间开窗通风并备一件薄外套。',
      ),
    ],
  ),
  const ZuoyetiePluginManifest(
    id: 'official.homework-exporter',
    name: '作业文本一键导出',
    version: '1.0.0',
    author: 'Zuoyetie Official (TypeScript SDK)',
    description: '在底栏注册一键复制按钮，将当日全部作业格式化为适合微信/QQ 家长群的纯文本清单。',
    icon: 'copy',
    isBuiltin: true,
    defaultEnabled: false,
    permissions: <String>[
      'homework:read',
      'dock:button',
      'ui:notify',
      'clipboard:write',
      'settings:register',
    ],
    dockButtons: <PluginDockButtonSpec>[
      PluginDockButtonSpec(
        id: 'copy-text',
        label: '复制清单',
        icon: 'copy',
        tooltip: '将当日作业一键复制为纯文本清单',
        actionId: 'copySummary',
      ),
    ],
    settings: <PluginSettingSpec>[
      PluginSettingSpec(
        key: 'headerPrefix',
        type: PluginSettingType.text,
        label: '导出标题前缀',
        subtitle: '复制文本的第一行抬头',
        defaultValue: '今日班级作业清单',
      ),
    ],
  ),
];
