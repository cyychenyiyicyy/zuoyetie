/// Core application constants, API endpoints, and cryptographic trust roots.
library;

class AppConstants {
  const AppConstants._();

  static const String appName = '作业帖';
  static const String appEnName = 'Zuoyetie';
  static const String appVersion = '1.6.0';
  static const int dbVersion = 1;

  // User data directory names (new independent app + legacy ClassTool/作业贴 paths for migration)
  static const String dataDirName = 'zuoyetie';
  static const List<String> legacyDataDirNames = <String>['Class Tool', '作业贴'];

  // Zoom & auto-fit scale bounds (verbatim from projects/yitie)
  static const double minScale = 0.80;
  static const double maxScale = 1.80;
  static const double scaleStep = 0.02;
  static const double defaultScale = 1.0;
  static const double minAutoFit = 0.75;
  static const double fitSafetyMargin = 0.985;

  // Desktop window geometry
  static const double defaultWindowWidth = 1440;
  static const double defaultWindowHeight = 900;
  static const double minWindowWidth = 900;
  static const double minWindowHeight = 600;

  // Compact mini-window geometry (single-window morphing mode)
  static const double miniDefaultWidth = 360;
  static const double miniDefaultHeight = 620;
  static const double miniMinWidth = 260;
  static const double miniMinHeight = 380;
  static const double miniFontMin = 9.0;
  static const double miniFontMax = 18.0;

  // Fixed-px custom titlebar & dock metrics (never rem-scaled)
  static const double titleBarHeight = 38.0;
  static const double dockHeight = 68.0;
  static const double dockToolHeight = 58.0;
  static const double dockIconSize = 24.0;
  static const double dockLabelSize = 14.0;

  // Undo snackbar duration
  static const Duration undoDuration = Duration(seconds: 7);

  // Auto-sync & AI debounce timers
  static const Duration autoSyncDelay = Duration(minutes: 5);
  static const Duration aiOrderDebounce = Duration(minutes: 5);
  static const Duration midnightPollInterval = Duration(seconds: 20);

  // Self-hosted Cloud & OpenAI-compatible AI defaults
  static const String aiDefaultBase = '';
  static const String aiDefaultModel = 'deepseek-chat';
  static const String aiDefaultAsrModel = 'whisper-1';
  static const String aiDefaultAsrPath = '/v1/audio/transcriptions';
  static const String aiMiniMaxBase = 'https://api.minimaxi.com';
  static const String aiMiniMaxBaseBj = 'https://api-bj.minimaxi.com';
  static const String aiMiniMaxModel = 'MiniMax-M3.1-Flash';
  static const String aiMiniMaxAsrModel = 'asr-1.0';
  static const int tieCloudMaxAudioBytes = 8 * 1024 * 1024;
  static const int tieCloudMaxAudioSeconds = 120;

  // Gitee Cloud Sync defaults
  static const String defaultSyncBranch = 'master';
  static const String defaultSyncPath = 'sync/data.b64';

  // GitHub Releases & built-in acceleration mirrors for in-app updates
  static const String githubOwner = 'cyychenyiyicyy';
  static const String githubRepo = 'zuoyetie';
  static const List<String> updateAccelerationMirrors = <String>[
    'https://gh-proxy.com/',
    'https://ghfast.top/',
    'https://ghproxy.net/',
  ];

  // Signed update channel (Ed25519 trust root preserved from yitie)
  static const String updateGiteeOwner = 'x3678';
  static const String updateGiteeRepo = 'zuoyetie';
  static const String updateGiteeBranch = 'master';
  static const String updateKeyId = 'k1';
  static const String updateEd25519PubKeyBase64 =
      'PWIg3RWWBW3g61fKaGlOhRYf9BVaUQlz8GtwqQWJmdw=';

  // Wizard constants
  static const int maxDetailLength = 36;
  static const int maxRecentPages = 8;
  static const int questionNumberMax = 120;
  static const int questionNumbersPerPage = 40;
  static const List<int> quickQuestionNumbers = <int>[
    1,
    2,
    3,
    4,
    5,
    6,
    7,
    8,
    9,
    10,
    12,
    15,
    20,
    25,
    30,
    40,
    50,
    60,
    80,
    100,
  ];

  static const List<String> pageModifiers = <String>['全写', '第一面', '选择题', '订正'];

  static const List<String> dueQuickPresets = <String>[
    '明天交',
    '明天不交',
    '晚自习下课交',
    '明天默写',
    '老师要检查',
    '下周一交',
  ];

  static const List<String> dueDays = <String>['不设', '今天', '明天', '后天', '大后天'];

  static const List<String> duePeriods = <String>[
    '不限',
    '早读',
    '午休',
    '第1节',
    '第2节',
    '第3节',
    '第4节',
    '第5节',
    '第6节',
    '第7节',
    '第8节',
    '晚自习第1节',
    '晚自习第2节',
    '晚自习第3节',
  ];

  static const List<String> notePresets = <String>[
    '前面没写的补上',
    '写在作业纸上',
    '不用写',
    '只要写',
    '选做',
    '自主预习',
    '写书上',
    '课上提问',
  ];

  static const List<String> customTitlePresets = <String>[
    '校本作业',
    '试卷',
    '作文',
    '背诵',
    '默写',
    '预习',
    '周记',
    '摘抄',
    '实验报告',
    '错题整理',
    '阅读',
    '口语练习',
  ];

  static const List<String> customBodyPresets = <String>[
    '全册复习',
    '错题订正',
    '思维导图',
    '课后练习',
    '课文朗读',
    '单词听写',
    '预习新课',
    '整理笔记',
    '背单词',
    '读课文',
  ];

  static const List<String> customNotePresets = <String>[
    '不用写',
    '只要写',
    '全写',
    '选做',
    '必做',
    '订正',
    '背诵',
    '默写',
    '预习',
    '复习',
    '明天交',
    '家长签字',
    '已讲评',
  ];

  // Note clause builder types (supportsNumber indicates whether question numbers attach)
  static const List<NoteClauseType> noteClauseTypes = <NoteClauseType>[
    NoteClauseType(label: '不用写', supportsNumber: true),
    NoteClauseType(label: '只要写', supportsNumber: true),
    NoteClauseType(label: '全写', supportsNumber: false),
    NoteClauseType(label: '选做', supportsNumber: false),
    NoteClauseType(label: '必做', supportsNumber: false),
    NoteClauseType(label: '背诵', supportsNumber: false),
    NoteClauseType(label: '默写', supportsNumber: false),
    NoteClauseType(label: '订正', supportsNumber: false),
    NoteClauseType(label: '预习', supportsNumber: false),
    NoteClauseType(label: '家长签字', supportsNumber: false),
    NoteClauseType(label: '课代表收', supportsNumber: false),
  ];

  // Mode C presets
  static const List<String> chineseReciteScopes = <String>[
    '全篇',
    '第一段',
    '第二段',
    '第三段',
    '前三段',
    '4-5段',
    '理解性默写',
    '全文翻译',
  ];

  static const List<String> englishUnits = <String>[
    'Welcome Unit',
    'Unit 1',
    'Unit 2',
    'Unit 3',
    'Unit 4',
    'Unit 5',
  ];

  static const List<String> englishReciteScopes = <String>[
    '单词前半',
    '单词后半',
    '全部单词',
    '划的句子',
    '课文',
    '明天小测',
  ];

  static const List<String> correctTargets = <String>[
    '昨天作业',
    '周末作业',
    '试卷',
    '周练',
  ];

  static const List<String> correctMethods = <String>['红笔订正', '写在本子上', '全部订正'];
}

class NoteClauseType {
  const NoteClauseType({required this.label, required this.supportsNumber});

  final String label;
  final bool supportsNumber;
}
