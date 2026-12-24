/**
 * @zuoyetie/plugin-sdk v2.0.0 — Zero-dependency ESM runtime & manifest helpers.
 */

export const PERMISSIONS = Object.freeze([
  'homework:read',
  'subjects:read',
  'checkin:read',
  'dock:page',
  'dock:button',
  'dock:capsule',
  'banner:top',
  'board:widget',
  'settings:register',
  'ui:notify',
  'ui:modal',
  'clipboard:write',
  'storage:kv',
  'network:fetch',
  'timer:schedule',
  'theme:read',
  'runtime:node',
]);

export const ICONS = Object.freeze([
  'extension', 'plugin', 'calendar', 'schedule', 'timer', 'countdown',
  'cleaning', 'duty', 'checklist', 'task', 'copy', 'export', 'share',
  'star', 'sparkle', 'notifications', 'bell', 'book', 'school', 'dashboard',
  'analytics', 'chart', 'barChart', 'pieChart', 'settings', 'tune', 'rocket',
  'flag', 'bolt', 'info', 'tree', 'park', 'gift', 'groups', 'team',
  'person', 'student', 'edit', 'check', 'done', 'refresh', 'sync',
  'sun', 'sunny', 'weather', 'moon', 'night', 'cloud', 'cloudy', 'rain',
  'snow', 'thermometer', 'temp', 'air', 'wind', 'clock', 'time', 'alarm',
  'pin', 'location', 'campaign', 'announce', 'warning', 'alert', 'error',
  'verified', 'shield', 'lock', 'key', 'add', 'plus', 'remove', 'delete',
  'search', 'filter', 'list', 'table', 'grid', 'timeline', 'trophy', 'award',
  'celebration', 'heart', 'favorite', 'thumbUp', 'music', 'audio', 'mic',
  'voice', 'volume', 'speaker', 'play', 'pause', 'stop', 'science', 'math',
  'calculate', 'language', 'translate', 'palette', 'art', 'sports', 'link',
  'open', 'download', 'upload', 'cloudSync', 'wifi', 'folder', 'file',
  'note', 'tag', 'bookmark', 'help',
]);

export const SETTING_TYPES = Object.freeze([
  'toggle', 'text', 'multiline', 'number', 'select',
  'slider', 'time', 'color', 'list', 'action',
]);

export const UI_NODE_TYPES = Object.freeze([
  'column', 'row', 'wrap', 'grid', 'statGrid', 'card', 'tabs', 'accordion',
  'scrollBox', 'spacer', 'statCard', 'section', 'notice', 'listTile', 'kvList',
  'table', 'timeline', 'countdown', 'barChart', 'ringProgress', 'tagGroup',
  'avatar', 'emptyState', 'badge', 'progress', 'divider', 'button',
  'textInput', 'switchInput', 'sliderInput', 'selectInput', 'checkboxList',
  'homeworkSummary', 'checkinSummary', 'text',
  'box', 'container', 'hstack', 'vstack', 'stack', 'art', 'canvas', 'icon', 'image',
]);

export function definePlugin(manifest) {
  return { schemaVersion: 2, ...manifest };
}

export const ui = {
  column: (children, gap = 14) => ({ type: 'column', props: { gap }, children }),
  row: (children, gap = 10) => ({ type: 'row', props: { gap }, children }),
  wrap: (children, gap = 10) => ({ type: 'wrap', props: { gap }, children }),
  grid: (children, columns = 3, gap = 14) => ({ type: 'grid', props: { columns, gap }, children }),
  statGrid: (children, columns = 4) => ({ type: 'statGrid', props: { columns }, children }),
  card: (children, variant = 'filled') => ({ type: 'card', props: { variant }, children }),
  tabs: (tabs) => ({
    type: 'tabs',
    children: tabs.map((t) => ({
      ...t.body,
      props: { ...(t.body.props || {}), label: t.label, icon: t.icon },
    })),
  }),
  accordion: (props, children) => ({ type: 'accordion', props, children }),
  scrollBox: (children, maxHeight = 260) => ({ type: 'scrollBox', props: { maxHeight }, children }),
  spacer: (height = 12) => ({ type: 'spacer', props: { height } }),
  statCard: (props) => ({ type: 'statCard', props }),
  section: (props, children) => ({ type: 'section', props, children }),
  notice: (props) => ({ type: 'notice', props }),
  listTile: (props) => ({ type: 'listTile', props }),
  kvList: (items) => ({ type: 'kvList', props: { items } }),
  table: (columns, rows) => ({ type: 'table', props: { columns, rows } }),
  timeline: (items) => ({ type: 'timeline', props: { items } }),
  countdown: (props) => ({ type: 'countdown', props }),
  barChart: (items) => ({ type: 'barChart', props: { items } }),
  ringProgress: (props) => ({ type: 'ringProgress', props }),
  tagGroup: (tags) => ({ type: 'tagGroup', props: { tags } }),
  avatar: (props) => ({ type: 'avatar', props }),
  emptyState: (props) => ({ type: 'emptyState', props }),
  badge: (text, tone) => ({ type: 'badge', props: { text, tone } }),
  progress: (value) => ({ type: 'progress', props: { value } }),
  divider: () => ({ type: 'divider' }),
  button: (props) => ({ type: 'button', props }),
  textInput: (props) => ({ type: 'textInput', props }),
  switchInput: (props) => ({ type: 'switchInput', props }),
  sliderInput: (props) => ({ type: 'sliderInput', props }),
  selectInput: (props) => ({ type: 'selectInput', props }),
  checkboxList: (props) => ({ type: 'checkboxList', props }),
  homeworkSummary: () => ({ type: 'homeworkSummary' }),
  checkinSummary: () => ({ type: 'checkinSummary' }),
  text: (text, opts = {}) => ({ type: 'text', props: { text, ...opts } }),
  box: (props, children = []) => ({ type: 'box', props, children }),
  hstack: (children, props = {}) => ({ type: 'hstack', props, children }),
  vstack: (children, props = {}) => ({ type: 'vstack', props, children }),
  stack: (children, props = {}) => ({ type: 'stack', props, children }),
  art: (layers, props = {}) => ({ type: 'art', props: { layers, ...props } }),
  icon: (icon, props = {}) => ({ type: 'icon', props: { icon, ...props } }),
  image: (src, props = {}) => ({ type: 'image', props: { src, ...props } }),
};

export async function readRuntimeRequest() {
  const chunks = [];
  for await (const chunk of process.stdin) {
    chunks.push(chunk);
  }
  const raw = Buffer.concat(chunks).toString('utf8').trim();
  return raw ? JSON.parse(raw) : { pluginId: '', actionId: '', payload: {} };
}

export function respond(result) {
  process.stdout.write(JSON.stringify(result || {}) + '\n');
}

export async function defineRuntime(handler) {
  try {
    const req = await readRuntimeRequest();
    const out = await handler(req);
    respond(out || {});
  } catch (err) {
    respond({
      notice: `插件执行失败：${err?.message || String(err)}`,
      isError: true,
    });
  }
}

const PERM_SET = new Set(PERMISSIONS);
const ICON_SET = new Set(ICONS);
const SETTING_SET = new Set(SETTING_TYPES);
const UI_SET = new Set(UI_NODE_TYPES);
const EMOJI_RE = /[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}]/u;

export function validateManifest(manifest) {
  const errors = [];
  const warnings = [];
  if (!manifest || typeof manifest !== 'object') {
    return { ok: false, errors: ['Manifest must be a JSON object'], warnings };
  }
  if (![1, 2].includes(Number(manifest.schemaVersion ?? 1))) {
    errors.push(`Unsupported schemaVersion: ${manifest.schemaVersion}`);
  }
  if (typeof manifest.id !== 'string' || !/^[a-z0-9][a-z0-9._-]{2,64}$/.test(manifest.id)) {
    errors.push('Invalid "id": must be 3-65 chars matching /^[a-z0-9][a-z0-9._-]{2,64}$/ (e.g. "community.my-plugin")');
  }
  if (typeof manifest.name !== 'string' || !manifest.name.trim()) {
    errors.push('Missing required "name"');
  }
  if (typeof manifest.version !== 'string' || !/^\d+\.\d+\.\d+/.test(manifest.version)) {
    errors.push('Invalid "version": expected semver like "1.0.0"');
  }
  if (manifest.icon && !ICON_SET.has(manifest.icon)) {
    warnings.push(`Unknown icon "${manifest.icon}" (will fall back to extension icon)`);
  }
  const perms = Array.isArray(manifest.permissions) ? manifest.permissions : [];
  for (const p of perms) {
    if (!PERM_SET.has(p)) errors.push(`Unknown permission "${p}"`);
  }
  const permSet = new Set(perms);

  const checkUiNode = (node, pathLabel) => {
    if (!node || typeof node !== 'object') {
      errors.push(`${pathLabel}: UI node must be an object`);
      return;
    }
    if (!UI_SET.has(node.type)) {
      errors.push(`${pathLabel}: unknown UI node type "${node.type}"`);
    }
    if (node.props?.icon && !ICON_SET.has(node.props.icon)) {
      warnings.push(`${pathLabel}: unknown icon "${node.props.icon}"`);
    }
    if (node.type === 'checkboxList' && !permSet.has('storage:kv')) {
      errors.push(`${pathLabel}: checkboxList requires explicit "storage:kv" permission (empty permissions deny access)`);
    }
    if (node.type === 'homeworkSummary' && !permSet.has('homework:read')) {
      errors.push(`${pathLabel}: homeworkSummary requires explicit "homework:read" permission`);
    }
    if (node.type === 'checkinSummary' && !permSet.has('checkin:read')) {
      errors.push(`${pathLabel}: checkinSummary requires explicit "checkin:read" permission`);
    }
    if (Array.isArray(node.children)) {
      node.children.forEach((child, idx) => checkUiNode(child, `${pathLabel}.children[${idx}]`));
    }
  };

  const checkEntries = (key, max, visit) => {
    if (manifest[key] === undefined) return;
    const entries = manifest[key];
    if (!Array.isArray(entries) || entries.length > max) {
      errors.push(key + ': expected at most ' + max + ' entries');
      return;
    }
    const ids = new Set();
    for (const entry of entries) {
      if (typeof entry?.id !== 'string' || !/^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$/.test(entry.id) || ids.has(entry.id)) {
        errors.push(key + ': missing, duplicate or invalid id');
        continue;
      }
      ids.add(entry.id);
      visit(entry);
    }
  };
  checkEntries('settingsPages', 12, (page) => {
    if (!permSet.has('settings:register')) errors.push('settingsPages requires settings:register');
    if (typeof page.label !== 'string' || !page.label.trim()) errors.push('settingsPages requires label');
    if (page.settingKeys !== undefined && (!Array.isArray(page.settingKeys) ||
        page.settingKeys.some(k => !Array.isArray(manifest.settings) || !manifest.settings.some(s => s.key === k)))) {
      errors.push('settingsPages.settingKeys must reference declared settings');
    }
    checkUiNode(page.body, 'settingsPages.' + page.id + '.body');
  });
  checkEntries('backgroundServices', 4, (service) => {
    for (const p of ['timer:schedule', 'runtime:node', 'network:fetch']) {
      if (!permSet.has(p)) errors.push('backgroundServices requires ' + p);
    }
    if (typeof manifest.runtimeScript !== 'string' || !manifest.runtimeScript.trim()) errors.push('backgroundServices requires runtimeScript');
    const sec = service.intervalSec ?? 0;
    if (sec !== 0 && (!Number.isInteger(sec) || sec < 5 || sec > 86400 || !permSet.has('timer:schedule'))) {
      errors.push('intervalSec requires timer:schedule and 5–86400 seconds');
    }
  });
  if (Array.isArray(manifest.dockPages) && manifest.dockPages.length > 0) {
    if (perms.length > 0 && !permSet.has('dock:page')) {
      warnings.push('dockPages declared without "dock:page" permission');
    }
    manifest.dockPages.forEach((page, i) => {
      if (!page.id || !page.label) errors.push(`dockPages[${i}]: id and label are required`);
      if (page.icon && !ICON_SET.has(page.icon)) warnings.push(`dockPages[${i}]: unknown icon "${page.icon}"`);
      checkUiNode(page.body, `dockPages[${i}].body`);
    });
  }
  if (Array.isArray(manifest.dockButtons) && manifest.dockButtons.length > 0) {
    if (perms.length > 0 && !permSet.has('dock:button')) {
      warnings.push('dockButtons declared without "dock:button" permission');
    }
    manifest.dockButtons.forEach((btn, i) => {
      if (!btn.id || !btn.label || !btn.actionId) errors.push(`dockButtons[${i}]: id, label, actionId are required`);
      if (btn.modalBody) checkUiNode(btn.modalBody, `dockButtons[${i}].modalBody`);
    });
  }
  if (Array.isArray(manifest.dockCapsules) && manifest.dockCapsules.length > 0) {
    if (perms.length > 0 && !permSet.has('dock:capsule')) {
      warnings.push('dockCapsules declared without "dock:capsule" permission');
    }
    manifest.dockCapsules.forEach((cap, i) => {
      if (!cap.id || !cap.title) errors.push(`dockCapsules[${i}]: id and title are required`);
      if (cap.modalBody) checkUiNode(cap.modalBody, `dockCapsules[${i}].modalBody`);
    });
  }
  checkEntries('boardCards', 8, (card) => {
    if (!permSet.has('board:widget')) {
      errors.push('boardCards requires "board:widget" permission');
    }
    if (card.icon && !ICON_SET.has(card.icon)) {
      warnings.push(`boardCards.${card.id}: unknown icon "${card.icon}"`);
    }
    if (card.placement && !['lightest', 'first', 'last'].includes(card.placement)) {
      errors.push(`boardCards.${card.id}: placement must be lightest | first | last`);
    }
    if (card.body) checkUiNode(card.body, `boardCards.${card.id}.body`);
    if (card.modalBody) checkUiNode(card.modalBody, `boardCards.${card.id}.modalBody`);
  });
  if (Array.isArray(manifest.settings)) {
    manifest.settings.forEach((s, i) => {
      if (!s.key || !s.label) errors.push(`settings[${i}]: key and label are required`);
      if (!SETTING_SET.has(s.type)) errors.push(`settings[${i}]: unknown setting type "${s.type}"`);
    });
  }
  if (manifest.runtimeScript && !permSet.has('runtime:node')) {
    errors.push('runtimeScript is declared without "runtime:node" permission');
  }
  const serialized = JSON.stringify(manifest);
  if (EMOJI_RE.test(serialized)) {
    warnings.push('Manifest contains Emoji glyphs; prefer Material Rounded icon tokens for crisp MD3 classroom display');
  }

  return { ok: errors.length === 0, errors, warnings };
}
