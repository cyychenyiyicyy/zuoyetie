export type PluginIconName =
  | 'extension'
  | 'calendar'
  | 'timer'
  | 'duty'
  | 'checklist'
  | 'copy'
  | 'share'
  | 'sparkle'
  | 'bell'
  | 'book'
  | 'school'
  | 'dashboard'
  | 'analytics'
  | 'tune'
  | 'rocket'
  | 'flag'
  | 'bolt'
  | 'info'
  | 'tree'
  | 'gift'
  | 'groups'
  | 'edit'
  | 'check'
  | 'refresh'
  | 'sun'
  | 'weather'
  | 'cloud'
  | 'rain'
  | 'snow'
  | 'thermometer'
  | 'air'
  | 'clock'
  | 'pin';

export type PluginPermission =
  | 'homework:read'
  | 'dock:page'
  | 'dock:button'
  | 'dock:capsule'
  | 'settings:register'
  | 'ui:notify'
  | 'runtime:node';

export interface PluginSettingOption {
  value: string;
  label: string;
}

export interface PluginSettingSpec {
  key: string;
  type: 'toggle' | 'text' | 'number' | 'select' | 'slider' | 'action';
  label: string;
  subtitle?: string;
  defaultValue?: string | number | boolean;
  options?: PluginSettingOption[];
  min?: number;
  max?: number;
  step?: number;
  actionId?: string;
  actionLabel?: string;
}

export interface PluginUiNode {
  type:
    | 'column'
    | 'row'
    | 'wrap'
    | 'statGrid'
    | 'statCard'
    | 'section'
    | 'notice'
    | 'listTile'
    | 'text'
    | 'badge'
    | 'progress'
    | 'divider'
    | 'button'
    | 'homeworkSummary';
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

export interface ZuoyetiePluginManifest {
  schemaVersion: 1;
  id: string;
  name: string;
  version: string;
  author: string;
  description?: string;
  icon?: PluginIconName;
  permissions: PluginPermission[];
  dockPages?: PluginDockPageSpec[];
  dockButtons?: PluginDockButtonSpec[];
  dockCapsules?: PluginDockCapsuleSpec[];
  settings?: PluginSettingSpec[];
  runtimeScript?: string;
  defaultEnabled?: boolean;
}

export interface PluginRuntimeRequest {
  pluginId: string;
  actionId: string;
  payload: {
    params: Record<string, unknown>;
    activeDate: string;
    settings: Record<string, unknown>;
    homeworkCount: number;
    subjectCount: number;
  };
}

export interface PluginActionResult {
  notice?: string;
  isError?: boolean;
  copyText?: string;
  openPageKey?: string;
  modalTitle?: string;
  modalBody?: PluginUiNode;
  settingPatches?: Record<string, unknown>;
}

export function definePlugin(
  manifest: Omit<ZuoyetiePluginManifest, 'schemaVersion'>,
): ZuoyetiePluginManifest {
  return { schemaVersion: 1, ...manifest };
}

/** Ergonomic unified-style UI builders matching Zuoyetie MD3 tokens. */
export const ui = {
  column(children: PluginUiNode[], gap = 14): PluginUiNode {
    return { type: 'column', props: { gap }, children };
  },
  row(children: PluginUiNode[], gap = 10): PluginUiNode {
    return { type: 'row', props: { gap }, children };
  },
  statGrid(children: PluginUiNode[]): PluginUiNode {
    return { type: 'statGrid', children };
  },
  statCard(props: {
    icon: PluginIconName;
    label: string;
    value: string;
    hint?: string;
    tone?: 'primary' | 'secondary' | 'tertiary';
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
  }): PluginUiNode {
    return { type: 'notice', props };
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
  homeworkSummary(): PluginUiNode {
    return { type: 'homeworkSummary' };
  },
  text(text: string, opts?: { size?: number; bold?: boolean; muted?: boolean }): PluginUiNode {
    return { type: 'text', props: { text, ...opts } };
  },
};
