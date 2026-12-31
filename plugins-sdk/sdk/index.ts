/**
 * @zuoyetie/plugin-sdk v3.0.0
 * Full TypeScript types and MD3 declarative UI builders for Zuoyetie (作业帖) plugins.
 * Zero runtime dependencies. Compatible with local import & Central Control remote push.
 */

export type PluginIconName =
  | 'extension'
  | 'plugin'
  | 'calendar'
  | 'schedule'
  | 'timer'
  | 'countdown'
  | 'cleaning'
  | 'duty'
  | 'checklist'
  | 'task'
  | 'copy'
  | 'export'
  | 'share'
  | 'star'
  | 'sparkle'
  | 'notifications'
  | 'bell'
  | 'book'
  | 'school'
  | 'dashboard'
  | 'analytics'
  | 'chart'
  | 'barChart'
  | 'pieChart'
  | 'settings'
  | 'tune'
  | 'rocket'
  | 'flag'
  | 'bolt'
  | 'info'
  | 'tree'
  | 'park'
  | 'gift'
  | 'groups'
  | 'team'
  | 'person'
  | 'student'
  | 'edit'
  | 'check'
  | 'done'
  | 'refresh'
  | 'sync'
  | 'sun'
  | 'sunny'
  | 'weather'
  | 'moon'
  | 'night'
  | 'cloud'
  | 'cloudy'
  | 'rain'
  | 'snow'
  | 'thermometer'
  | 'temp'
  | 'air'
  | 'wind'
  | 'clock'
  | 'time'
  | 'alarm'
  | 'pin'
  | 'location'
  | 'campaign'
  | 'announce'
  | 'warning'
  | 'alert'
  | 'error'
  | 'verified'
  | 'shield'
  | 'lock'
  | 'key'
  | 'add'
  | 'plus'
  | 'remove'
  | 'delete'
  | 'search'
  | 'filter'
  | 'list'
  | 'table'
  | 'grid'
  | 'timeline'
  | 'trophy'
  | 'award'
  | 'celebration'
  | 'heart'
  | 'favorite'
  | 'thumbUp'
  | 'music'
  | 'audio'
  | 'mic'
  | 'voice'
  | 'volume'
  | 'speaker'
  | 'play'
  | 'pause'
  | 'stop'
  | 'science'
  | 'math'
  | 'calculate'
  | 'language'
  | 'translate'
  | 'palette'
  | 'art'
  | 'sports'
  | 'link'
  | 'open'
  | 'download'
  | 'upload'
  | 'cloudSync'
  | 'wifi'
  | 'folder'
  | 'file'
  | 'note'
  | 'tag'
  | 'bookmark'
  | 'help';

export type PluginPermission =
  | 'homework:read'
  | 'homework:write'
  | 'subjects:read'
  | 'subjects:write'
  | 'checkin:read'
  | 'checkin:write'
  | 'dock:page'
  | 'dock:button'
  | 'dock:capsule'
  | 'banner:top'
  | 'board:widget'
  | 'settings:register'
  | 'settings:read'
  | 'settings:write'
  | 'ui:notify'
  | 'ui:modal'
  | 'ui:slots'
  | 'ui:override'
  | 'hooks:listen'
  | 'hooks:intercept'
  | 'sync:provider'
  | 'clipboard:write'
  | 'storage:kv'
  | 'network:fetch'
  | 'timer:schedule'
  | 'theme:read'
  | 'theme:write'
  | 'runtime:node';

export type PluginHookEvent =
  | 'cardStyle.beforeSetBackground'
  | 'cardStyle.beforeAddSticker'
  | 'cardStyle.beforeSave'
  | 'homework.beforeAdd'
  | 'homework.afterAdd'
  | 'homework.beforeUpdate'
  | 'homework.afterUpdate'
  | 'homework.beforeDelete'
  | 'homework.afterDelete'
  | 'theme.beforeChange'
  | 'theme.afterChange'
  | 'sync.beforePush'
  | 'sync.afterPush'
  | 'sync.onPull'
  | 'app.onStartup';

export type PluginUiSlotName =
  | 'titleBar.trailing'
  | 'board.top'
  | 'board.bottom'
  | 'subjectCard.header'
  | 'subjectCard.footer'
  | 'dock.leading'
  | 'dock.trailing'
  | 'editor.top'
  | 'editor.footer'
  | 'miniWindow.top';

export type PluginUiOverrideTarget =
  | 'titleBar'
  | 'boardEmpty'
  | 'boardView'
  | 'subjectCard'
  | 'aiOrderCard'
  | 'bottomDock'
  | 'checkinBoard'
  | 'miniWindow'
  | 'syncPanel'
  | 'homeworkEditorExtra';

export interface PluginHookSpec {
  id: string;
  event: PluginHookEvent;
  mode?: 'before' | 'after';
  priority?: number;
  timeoutMs?: number;
  label?: string;
}

export interface PluginUiSlotSpec {
  id: string;
  slot: PluginUiSlotName;
  order?: number;
  visible?: boolean;
  body: PluginUiNode;
}

export interface PluginUiOverrideSpec {
  id: string;
  target: PluginUiOverrideTarget;
  label?: string;
  visible?: boolean;
  body: PluginUiNode;
}

export interface PluginSyncProviderSpec {
  id: string;
  name: string;
  description?: string;
  icon?: PluginIconName;
  pushAction?: string;
  pullAction?: string;
  testAction?: string;
  settingKeys?: string[];
}

export type PluginTone = 'neutral' | 'primary' | 'secondary' | 'tertiary' | 'error';

export type PluginSettingType =
  | 'toggle'
  | 'text'
  | 'multiline'
  | 'number'
  | 'select'
  | 'slider'
  | 'time'
  | 'color'
  | 'list'
  | 'action';

export interface PluginSettingOption {
  value: string;
  label: string;
}

export interface PluginSettingSpec {
  key: string;
  type: PluginSettingType;
  label: string;
  subtitle?: string;
  defaultValue?: string | number | boolean | string[];
  options?: PluginSettingOption[];
  min?: number;
  max?: number;
  step?: number;
  actionId?: string;
  actionLabel?: string;
}

export type PluginUiNodeType =
  | 'column'
  | 'row'
  | 'wrap'
  | 'grid'
  | 'statGrid'
  | 'card'
  | 'tabs'
  | 'accordion'
  | 'scrollBox'
  | 'spacer'
  | 'statCard'
  | 'section'
  | 'notice'
  | 'listTile'
  | 'kvList'
  | 'table'
  | 'timeline'
  | 'countdown'
  | 'barChart'
  | 'ringProgress'
  | 'tagGroup'
  | 'avatar'
  | 'emptyState'
  | 'badge'
  | 'progress'
  | 'divider'
  | 'button'
  | 'textInput'
  | 'switchInput'
  | 'sliderInput'
  | 'selectInput'
  | 'checkboxList'
  | 'homeworkSummary'
  | 'checkinSummary'
  | 'text'
  | 'box'
  | 'container'
  | 'hstack'
  | 'vstack'
  | 'stack'
  | 'art'
  | 'canvas'
  | 'icon'
  | 'image';

export interface PluginUiNode {
  type: PluginUiNodeType;
  props?: Record<string, unknown>;
  children?: PluginUiNode[];
}

export interface PluginDockPageSpec {
  id: string;
  label: string;
  icon: PluginIconName;
  title: string;
  subtitle?: string;
  body: PluginUiNode;
}

export interface PluginDockButtonSpec {
  id: string;
  label: string;
  icon: PluginIconName;
  tooltip?: string;
  actionId: string;
  actionParams?: Record<string, unknown>;
  modalTitle?: string;
  modalBody?: PluginUiNode;
}

export interface PluginDockCapsuleSpec {
  id: string;
  icon: PluginIconName;
  title: string;
  subtitle?: string;
  tooltip?: string;
  tone?: 'neutral' | 'primary' | 'secondary' | 'tertiary';
  actionId?: string;
  actionParams?: Record<string, unknown>;
  modalTitle?: string;
  modalBody?: PluginUiNode;
}

export interface PluginBoardCardStyle {
  background?: string;
  gradient?: {
    type?: 'linear' | 'radial';
    colors: string[];
    stops?: number[];
    begin?: string;
    end?: string;
    angle?: number;
    center?: string;
    radius?: number;
  };
  backgroundImage?: string;
  backgroundFit?: 'cover' | 'contain' | 'fill' | 'fitWidth' | 'fitHeight' | 'none';
  backgroundOpacity?: number;
  borderColor?: string;
  borderWidth?: number;
  radius?: number | [number, number, number, number];
  padding?: number | [number, number] | [number, number, number, number];
  shadow?: {
    color?: string;
    blur?: number;
    spread?: number;
    dx?: number;
    dy?: number;
  };
  textColor?: string;
  accentColor?: string;
  clip?: boolean;
  [key: string]: unknown;
}

export interface PluginBoardCardSpec {
  id: string;
  title?: string;
  icon?: PluginIconName;
  placement?: 'lightest' | 'first' | 'last';
  weight?: number;
  maxSubjects?: number;
  showWhenEmpty?: boolean;
  scrollable?: boolean;
  visible?: boolean;
  style?: PluginBoardCardStyle;
  artViewBox?: [number, number];
  artBack?: Record<string, unknown>[];
  artFront?: Record<string, unknown>[];
  body?: PluginUiNode;
  actionId?: string;
  actionParams?: Record<string, unknown>;
  modalTitle?: string;
  modalBody?: PluginUiNode;
}

export interface ExtensionScene {
  api: 1;
  priority?: number;
  theme?: Record<string, unknown>;
  assets?: Record<string, string>;
  resources?: Record<string,string>;
  commands?: Record<string,{action:string;key?:string;value:unknown}>;
  vars?: Record<string, unknown>;
  data?: Record<string, Array<string | number>>;
  layout?: Array<{min:number;max:number;card:unknown[];stage?:unknown[]}>;
  views?: Array<{slot:string;size:[number,number];draw:Record<string,unknown>[];[key:string]:unknown}>;
}
export interface ZuoyetiePluginManifest {
  extension?: ExtensionScene;
  schemaVersion: 1 | 2 | 3;
  id: string;
  name: string;
  version: string;
  author: string;
  description?: string;
  icon?: PluginIconName;
  homepage?: string;
  minAppVersion?: string;
  tags?: string[];
  permissions: PluginPermission[];
  settingsPages?: (PluginDockPageSpec & { settingKeys?: string[] })[];
  hooks?: PluginHookSpec[];
  uiSlots?: PluginUiSlotSpec[];
  uiOverrides?: PluginUiOverrideSpec[];
  syncProviders?: PluginSyncProviderSpec[];
  backgroundServices?: { id: string; label?: string; intervalSec?: number }[];
  dockPages?: PluginDockPageSpec[];
  dockButtons?: PluginDockButtonSpec[];
  dockCapsules?: PluginDockCapsuleSpec[];
  boardCards?: PluginBoardCardSpec[];
  settings?: PluginSettingSpec[];
  runtimeScript?: string;
  defaultEnabled?: boolean;
}

export interface HomeworkItemPayload {
  id: string;
  book: string;
  detail: string;
  due: string;
  note: string;
  ts: number;
  subjectName?: string;
}

export interface RecentDaySubjectPayload {
  subjectName: string;
  items: HomeworkItemPayload[];
}

export interface PluginRuntimeRequest {
  pluginId: string;
  hookEvent?: PluginHookEvent;
  actionId: string;
  payload: {
    params: Record<string, unknown> & { form?: Record<string, unknown> };
    activeDate: string;
    settings?: Record<string, unknown>;
    hostPrefs?: Record<string, unknown>;
    subjects?: Record<string, string>;
    storage?: Record<string, unknown>;
    homeworkCount: number;
    subjectCount: number;
    subjectNames?: Record<string, string>;
    homework?: Record<string, HomeworkItemPayload[]>;
    recentDays?: Record<string, Record<string, RecentDaySubjectPayload>>;
    checkin?: {
      leaveSeats: number[];
      registered: string[];
      missing: Record<string, number[]>;
      seatCount: number;
      activeSeatCount: number;
    };
    context?: {
      theme: string;
      scale: number;
      orgName: string;
      className: string;
      enrolled: boolean;
    };
  };
}

export type PluginServiceEvent =
  | { event: 'stop' }
  | { event: 'start' | 'tick' | 'context' | 'settings' | 'command'; seq: number;
      payload: Partial<PluginRuntimeRequest['payload']> & { activeDate: string } };

export interface PluginServiceReply {
  ack?: number;
  storagePatches?: Record<string, unknown>;
  uiSlotUpdates?: Record<string, PluginUiSlotSpec | null>;
  uiOverrideUpdates?: Record<string, PluginUiOverrideSpec | null>;
  boardCardUpdates?: Record<string, PluginBoardCardSpec | null>;
  notice?: string;
}

export interface PluginActionResult {
  allow?: boolean;
  rejectTitle?: string;
  rejectMessage?: string;
  modified?: Record<string, unknown>;
  addHomework?: Record<string, unknown>;
  homeworkMutations?: Record<string, unknown>[];
  checkinMutations?: Record<string, unknown>[];
  prefsPatches?: Record<string, unknown>;
  syncResult?: { ok?: boolean; days?: Record<string, Record<string, HomeworkItemPayload[]>>; replaceDates?: boolean };
  notice?: string;
  isError?: boolean;
  copyText?: string;
  openPageKey?: string;
  modalTitle?: string;
  modalBody?: PluginUiNode;
  settingPatches?: Record<string, unknown>;
  storagePatches?: Record<string, unknown>;
  navigateDate?: string;
  pageBodyOverride?: PluginUiNode;
  overridePageKey?: string;
  uiSlotUpdates?: Record<string, PluginUiSlotSpec | null>;
  uiOverrideUpdates?: Record<string, PluginUiOverrideSpec | null>;
  boardCardUpdates?: Record<string, PluginBoardCardSpec | null>;
}

export function definePlugin(
  manifest: Omit<ZuoyetiePluginManifest, 'schemaVersion'> & { schemaVersion?: 1 | 2 | 3 },
): ZuoyetiePluginManifest {
  return { schemaVersion: 3, ...manifest };
}

/** Ergonomic unified Material Design 3 declarative UI builders matching Zuoyetie tokens. */
export const ui = {
  column(children: PluginUiNode[], gap = 14): PluginUiNode {
    return { type: 'column', props: { gap }, children };
  },
  row(children: PluginUiNode[], gap = 10): PluginUiNode {
    return { type: 'row', props: { gap }, children };
  },
  wrap(children: PluginUiNode[], gap = 10): PluginUiNode {
    return { type: 'wrap', props: { gap }, children };
  },
  grid(children: PluginUiNode[], columns = 3, gap = 14): PluginUiNode {
    return { type: 'grid', props: { columns, gap }, children };
  },
  statGrid(children: PluginUiNode[], columns = 4): PluginUiNode {
    return { type: 'statGrid', props: { columns }, children };
  },
  card(
    children: PluginUiNode[],
    variant: 'filled' | 'outlined' | 'primary' = 'filled',
  ): PluginUiNode {
    return { type: 'card', props: { variant }, children };
  },
  tabs(
    tabs: Array<{ label: string; icon?: PluginIconName; body: PluginUiNode }>,
  ): PluginUiNode {
    return {
      type: 'tabs',
      children: tabs.map((t) => ({
        ...t.body,
        props: { ...(t.body.props || {}), label: t.label, icon: t.icon },
      })),
    };
  },
  accordion(
    props: { title: string; subtitle?: string; icon?: PluginIconName; expanded?: boolean },
    children: PluginUiNode[],
  ): PluginUiNode {
    return { type: 'accordion', props, children };
  },
  scrollBox(children: PluginUiNode[], maxHeight = 260): PluginUiNode {
    return { type: 'scrollBox', props: { maxHeight }, children };
  },
  spacer(height = 12): PluginUiNode {
    return { type: 'spacer', props: { height } };
  },
  statCard(props: {
    icon: PluginIconName;
    label: string;
    value: string;
    hint?: string;
    tone?: 'primary' | 'secondary' | 'tertiary' | 'error';
  }): PluginUiNode {
    return { type: 'statCard', props };
  },
  section(
    props: { title: string; icon?: PluginIconName; badge?: string },
    children: PluginUiNode[],
  ): PluginUiNode {
    return { type: 'section', props, children };
  },
  notice(props: {
    title: string;
    body?: string;
    icon?: PluginIconName;
    tone?: 'primary' | 'tertiary' | 'error';
  }): PluginUiNode {
    return { type: 'notice', props };
  },
  listTile(props: {
    title: string;
    subtitle?: string;
    icon?: PluginIconName;
    badge?: string;
    tone?: PluginTone;
    actionId?: string;
    actionParams?: Record<string, unknown>;
  }): PluginUiNode {
    return { type: 'listTile', props };
  },
  kvList(items: Array<{ key: string; value: string }>): PluginUiNode {
    return { type: 'kvList', props: { items } };
  },
  table(columns: string[], rows: string[][]): PluginUiNode {
    return { type: 'table', props: { columns, rows } };
  },
  timeline(
    items: Array<{
      time: string;
      title: string;
      subtitle?: string;
      status?: 'done' | 'active' | 'upcoming';
    }>,
  ): PluginUiNode {
    return { type: 'timeline', props: { items } };
  },
  countdown(props: {
    title: string;
    subtitle?: string;
    targetDate?: string;
    fallbackDays?: number | string;
  }): PluginUiNode {
    return { type: 'countdown', props };
  },
  barChart(
    items: Array<{ label: string; value: number | string; display?: string }>,
  ): PluginUiNode {
    return { type: 'barChart', props: { items } };
  },
  ringProgress(props: {
    value: number | string;
    label: string;
    hint?: string;
  }): PluginUiNode {
    return { type: 'ringProgress', props };
  },
  tagGroup(
    tags: Array<string | { label: string; tone?: PluginTone }>,
  ): PluginUiNode {
    return { type: 'tagGroup', props: { tags } };
  },
  avatar(props: { label: string; icon?: PluginIconName }): PluginUiNode {
    return { type: 'avatar', props };
  },
  emptyState(props: {
    title: string;
    subtitle?: string;
    icon?: PluginIconName;
  }): PluginUiNode {
    return { type: 'emptyState', props };
  },
  badge(text: string, tone?: PluginTone): PluginUiNode {
    return { type: 'badge', props: { text, tone } };
  },
  progress(value: number | string): PluginUiNode {
    return { type: 'progress', props: { value } };
  },
  divider(): PluginUiNode {
    return { type: 'divider' };
  },
  button(props: {
    label: string;
    actionId: string;
    icon?: PluginIconName;
    variant?: 'filled' | 'tonal' | 'outlined';
    actionParams?: Record<string, unknown>;
  }): PluginUiNode {
    return { type: 'button', props };
  },
  textInput(props: {
    name: string;
    label: string;
    placeholder?: string;
    defaultValue?: string;
    multiline?: boolean;
  }): PluginUiNode {
    return { type: 'textInput', props };
  },
  switchInput(props: {
    name: string;
    label: string;
    subtitle?: string;
    storageKey?: string;
    defaultValue?: boolean;
  }): PluginUiNode {
    return { type: 'switchInput', props };
  },
  sliderInput(props: {
    name: string;
    label: string;
    min?: number;
    max?: number;
    defaultValue?: number;
  }): PluginUiNode {
    return { type: 'sliderInput', props };
  },
  selectInput(props: {
    name: string;
    label: string;
    options: PluginSettingOption[];
    defaultValue?: string;
  }): PluginUiNode {
    return { type: 'selectInput', props };
  },
  checkboxList(props: {
    storageKey?: string;
    items: Array<{ id: string; label: string; subtitle?: string }>;
  }): PluginUiNode {
    return { type: 'checkboxList', props };
  },
  homeworkSummary(): PluginUiNode {
    return { type: 'homeworkSummary' };
  },
  checkinSummary(): PluginUiNode {
    return { type: 'checkinSummary' };
  },
  text(
    text: string,
    opts?: {
      size?: number;
      bold?: boolean;
      weight?: number | string;
      muted?: boolean;
      color?: string;
      align?: 'left' | 'center' | 'right' | 'justify';
      letterSpacing?: number;
      height?: number;
      italic?: boolean;
      maxLines?: number;
    },
  ): PluginUiNode {
    return { type: 'text', props: { text, ...opts } };
  },
  box(
    props: Record<string, unknown>,
    children: PluginUiNode[] = [],
  ): PluginUiNode {
    return { type: 'box', props, children };
  },
  hstack(
    children: PluginUiNode[],
    props: Record<string, unknown> = {},
  ): PluginUiNode {
    return { type: 'hstack', props, children };
  },
  vstack(
    children: PluginUiNode[],
    props: Record<string, unknown> = {},
  ): PluginUiNode {
    return { type: 'vstack', props, children };
  },
  stack(
    children: PluginUiNode[],
    props: Record<string, unknown> = {},
  ): PluginUiNode {
    return { type: 'stack', props, children };
  },
  art(
    layers: Record<string, unknown>[],
    props: { width?: number; height?: number; viewBox?: [number, number] } = {},
  ): PluginUiNode {
    return { type: 'art', props: { layers, ...props } };
  },
  icon(
    icon: PluginIconName,
    props: { size?: number; color?: string } = {},
  ): PluginUiNode {
    return { type: 'icon', props: { icon, ...props } };
  },
  image(
    src: string,
    props: {
      width?: number;
      height?: number;
      radius?: number;
      fit?: 'cover' | 'contain' | 'fill' | 'fitWidth' | 'fitHeight' | 'none';
      opacity?: number;
    } = {},
  ): PluginUiNode {
    return { type: 'image', props: { src, ...props } };
  },
};

export declare function readRuntimeRequest(): Promise<PluginRuntimeRequest>;
export declare function respond(result: PluginActionResult): void;
export declare function defineRuntime(
  handler: (req: PluginRuntimeRequest) => PluginActionResult | Promise<PluginActionResult>,
): Promise<void>;
