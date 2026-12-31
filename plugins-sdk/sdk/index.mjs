/**
 * @zuoyetie/plugin-sdk v3.0.0 — Zero-dependency ESM runtime, manifest validator & .ztp archive helpers.
 */
import zlib from 'node:zlib';
import { createHash } from 'node:crypto';

export const PERMISSIONS = Object.freeze([
  'homework:read',
  'homework:write',
  'subjects:read',
  'subjects:write',
  'checkin:read',
  'checkin:write',
  'dock:page',
  'dock:button',
  'dock:capsule',
  'banner:top',
  'board:widget',
  'settings:register',
  'settings:read',
  'settings:write',
  'ui:notify',
  'ui:modal',
  'ui:slots',
  'ui:override',
  'hooks:listen',
  'hooks:intercept',
  'sync:provider',
  'clipboard:write',
  'storage:kv',
  'network:fetch',
  'timer:schedule',
  'theme:read',
  'theme:write',
  'runtime:node',
]);

export const SENSITIVE_PERMISSIONS = Object.freeze([
  'homework:write',
  'subjects:write',
  'checkin:write',
  'settings:write',
  'theme:write',
  'hooks:intercept',
  'sync:provider',
  'ui:override',
]);

export const HOOK_EVENTS = Object.freeze([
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
]);

export const UI_SLOTS = Object.freeze([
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
]);

export const UI_OVERRIDE_TARGETS = Object.freeze([
  'titleBar',
  'boardEmpty',
  'boardView',
  'subjectCard',
  'aiOrderCard',
  'bottomDock',
  'checkinBoard',
  'miniWindow',
  'syncPanel',
  'homeworkEditorExtra',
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
  'table', 'timeline', 'countdown', 'carousel', 'rotatingText', 'barChart', 'ringProgress', 'tagGroup',
  'avatar', 'emptyState', 'badge', 'progress', 'divider', 'button',
  'textInput', 'switchInput', 'sliderInput', 'selectInput', 'checkboxList',
  'homeworkSummary', 'checkinSummary', 'text',
  'box', 'container', 'hstack', 'vstack', 'stack', 'art', 'canvas', 'icon', 'image',
]);

export function definePlugin(manifest) {
  return { schemaVersion: 3, ...manifest };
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
  carousel: (props) => ({ type: 'carousel', props }),
  rotatingText: (props) => ({ type: 'rotatingText', props }),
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
const HOOK_EVENT_SET = new Set(HOOK_EVENTS);
const UI_SLOT_SET = new Set(UI_SLOTS);
const UI_OVERRIDE_SET = new Set(UI_OVERRIDE_TARGETS);
const ICON_SET = new Set(ICONS);
const SETTING_SET = new Set(SETTING_TYPES);
const UI_SET = new Set(UI_NODE_TYPES);
const EMOJI_RE = /[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}]/u;

import { checkExtension } from './extension.mjs';

export function validateManifest(manifest) {
  const errors = [];
  const warnings = [];
  if (!manifest || typeof manifest !== 'object') {
    return { ok: false, errors: ['Manifest must be a JSON object'], warnings };
  }
  try { checkExtension(manifest); } catch (err) { errors.push(err.message); }
  if (![1, 2, 3].includes(Number(manifest.schemaVersion ?? 1))) {
    errors.push(`Unsupported schemaVersion: ${manifest.schemaVersion}`);
  }
  if (typeof manifest.id !== 'string' || !/^[a-z0-9][a-z0-9._-]{2,64}$/.test(manifest.id)) {
    errors.push('Invalid "id": must be 3-65 chars matching /^[a-z0-9][a-z0-9._-]{2,64}$/ (e.g. "community.my-plugin")');
  }
  if (typeof manifest.name !== 'string' || !manifest.name.trim()) {
    errors.push('Missing required "name"');
  }
  if (typeof manifest.version !== 'string' || !/^\d+\.\d+\.\d+(?:-[\w.-]+)?(?:\+[\w.-]+)?$/.test(manifest.version)) {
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
  checkEntries('hooks', 24, (hook) => {
    if (typeof hook.event !== 'string' || !HOOK_EVENT_SET.has(hook.event)) {
      errors.push(`hooks.${hook.id}: unknown event "${hook.event}"`);
    }
    const mode = String(hook.event || '').includes('.before') ? 'before' : 'after';
    if (hook.mode !== undefined && hook.mode !== mode) errors.push('Hook phase does not match its event');
    if (mode === 'before' && !permSet.has('hooks:intercept')) {
      errors.push(`hooks.${hook.id}: before hook requires "hooks:intercept" permission`);
    }
    if (mode === 'after' && !permSet.has('hooks:listen') && !permSet.has('hooks:intercept')) {
      errors.push(`hooks.${hook.id}: after hook requires "hooks:listen" or "hooks:intercept" permission`);
    }
  });
  checkEntries('uiSlots', 16, (slot) => {
    if (!permSet.has('ui:slots')) errors.push('uiSlots requires "ui:slots" permission');
    if (typeof slot.slot !== 'string' || !UI_SLOT_SET.has(slot.slot)) {
      errors.push(`uiSlots.${slot.id}: unknown slot "${slot.slot}"`);
    }
    checkUiNode(slot.body, `uiSlots.${slot.id}.body`);
  });
  const overrideTargets = new Set();
  checkEntries('uiOverrides', 10, (ov) => {
    if (!permSet.has('ui:override')) errors.push('uiOverrides requires "ui:override" permission');
    if (typeof ov.target !== 'string' || !UI_OVERRIDE_SET.has(ov.target)) {
      errors.push(`uiOverrides.${ov.id}: unknown target "${ov.target}"`);
    } else if (overrideTargets.has(ov.target)) {
      errors.push(`uiOverrides.${ov.id}: duplicate target "${ov.target}"`);
    } else {
      overrideTargets.add(ov.target);
    }
    checkUiNode(ov.body, `uiOverrides.${ov.id}.body`);
  });
  checkEntries('syncProviders', 4, (sp) => {
    if (!permSet.has('sync:provider')) errors.push('syncProviders requires "sync:provider" permission');
    if (sp.settingKeys !== undefined && (!Array.isArray(sp.settingKeys) ||
        sp.settingKeys.some(k => !Array.isArray(manifest.settings) || !manifest.settings.some(s => s.key === k)))) {
      errors.push('Unknown sync provider setting key');
    }
    if (typeof sp.name !== 'string' || !sp.name.trim()) errors.push(`syncProviders.${sp.id}: name is required`);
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

// --- Zero-dependency standard ZIP (.ztp) reader & writer ---

const CRC_TABLE = (() => {
  const t = new Uint32Array(256);
  for (let i = 0; i < 256; i++) {
    let c = i;
    for (let k = 0; k < 8; k++) c = (c & 1) ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1);
    t[i] = c >>> 0;
  }
  return t;
})();

function crc32(buf) {
  let c = 0xffffffff;
  for (let i = 0; i < buf.length; i++) c = CRC_TABLE[(c ^ buf[i]) & 0xff] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}

function zipBudget() {
  const names = new Set();
  let total = 0;
  return (name, size) => {
    const clean = name.replace(/\\/g, '/').replace(/^(\.\/)+/, '');
    const key = clean.toLowerCase();
    if (names.has(key) || Buffer.byteLength(clean) > 65535 ||
        clean.split('/').some(seg => !seg || seg.trim() !== seg || seg.endsWith('.') ||
          /[\x00-\x1f:<>"|?*]/.test(seg) || /^(con|prn|aux|nul|com[1-9]|lpt[1-9])(\.|$)/i.test(seg))) {
      throw new Error('Unsafe or duplicate archive path: ' + name);
    }
    names.add(key);
    total += size;
    if (names.size > 200 || size > 10 * 1024 * 1024 || total > 30 * 1024 * 1024) {
      throw new Error('Plugin archive exceeds size or entry limits');
    }
    return clean;
  };
}

export function writeZipBuffer(entriesMap, { portable = false } = {}) {
  const check = zipBudget();
  const keys = Object.keys(entriesMap).sort();
  const bodyChunks = [];
  const cdChunks = [];
  let offset = 0;
  let count = 0;
  for (const name of keys) {
    const raw = Buffer.isBuffer(entriesMap[name]) ? entriesMap[name] : Buffer.from(entriesMap[name]);
    const clean = check(name, raw.length);
    const nameBuf = Buffer.from(clean, 'utf8');
    const crc = crc32(raw);
    const deflated = zlib.deflateRawSync(raw);
    const useDeflate = !portable && deflated.length < raw.length;
    const method = useDeflate ? 8 : 0;
    const payload = useDeflate ? deflated : raw;

    const lh = Buffer.alloc(30);
    lh.writeUInt32LE(0x04034b50, 0);
    lh.writeUInt16LE(20, 4);
    lh.writeUInt16LE(0x0800, 6);
    lh.writeUInt16LE(method, 8);
    lh.writeUInt16LE(0, 10);
    lh.writeUInt16LE(0x5821, 12);
    lh.writeUInt32LE(crc, 14);
    lh.writeUInt32LE(payload.length, 18);
    lh.writeUInt32LE(raw.length, 22);
    lh.writeUInt16LE(nameBuf.length, 26);
    lh.writeUInt16LE(0, 28);
    bodyChunks.push(lh, nameBuf, payload);

    const ch = Buffer.alloc(46);
    ch.writeUInt32LE(0x02014b50, 0);
    ch.writeUInt16LE(20, 4);
    ch.writeUInt16LE(20, 6);
    ch.writeUInt16LE(0x0800, 8);
    ch.writeUInt16LE(method, 10);
    ch.writeUInt16LE(0, 12);
    ch.writeUInt16LE(0x5821, 14);
    ch.writeUInt32LE(crc, 16);
    ch.writeUInt32LE(payload.length, 20);
    ch.writeUInt32LE(raw.length, 24);
    ch.writeUInt16LE(nameBuf.length, 28);
    ch.writeUInt16LE(0, 30);
    ch.writeUInt16LE(0, 32);
    ch.writeUInt16LE(0, 34);
    ch.writeUInt16LE(0, 36);
    ch.writeUInt32LE(0, 38);
    ch.writeUInt32LE(offset, 42);
    cdChunks.push(ch, nameBuf);

    offset += lh.length + nameBuf.length + payload.length;
    count++;
  }
  const cdBuf = Buffer.concat(cdChunks);
  const eocd = Buffer.alloc(22);
  eocd.writeUInt32LE(0x06054b50, 0);
  eocd.writeUInt16LE(0, 4);
  eocd.writeUInt16LE(0, 6);
  eocd.writeUInt16LE(count, 8);
  eocd.writeUInt16LE(count, 10);
  eocd.writeUInt32LE(cdBuf.length, 12);
  eocd.writeUInt32LE(offset, 16);
  eocd.writeUInt16LE(0, 20);
  return Buffer.concat([...bodyChunks, cdBuf, eocd]);
}

export function readZipBuffer(buf) {
  let eocd = -1;
  const minOff = Math.max(0, buf.length - 65557);
  for (let off = buf.length - 22; off >= minOff; off--) {
    if (buf.readUInt32LE(off) === 0x06054b50 && off + 22 + buf.readUInt16LE(off + 20) === buf.length) {
      eocd = off;
      break;
    }
  }
  if (eocd < 0) throw new Error('Invalid .ztp ZIP archive (missing EOCD)');
  const count = buf.readUInt16LE(eocd + 10);
  const cdSize = buf.readUInt32LE(eocd + 12);
  const cdOffset = buf.readUInt32LE(eocd + 16);
  if (buf.length > 32 * 1024 * 1024 || count > 200 || cdOffset + cdSize !== eocd ||
      buf.readUInt32LE(eocd + 4) !== 0 || buf.readUInt16LE(eocd + 8) !== count) {
    throw new Error('Invalid archive size or directory');
  }
  const check = zipBudget();
  const out = Object.create(null);
  let cursor = cdOffset;
  for (let i = 0; i < count; i++) {
    if (buf.readUInt32LE(cursor) !== 0x02014b50) throw new Error('Invalid central directory header');
    const flags = buf.readUInt16LE(cursor + 8);
    if (flags & 1) throw new Error('Encrypted ZIP entries not supported');
    const size = buf.readUInt32LE(cursor + 24);
    const method = buf.readUInt16LE(cursor + 10);
    const expectedCrc = buf.readUInt32LE(cursor + 16);
    const compSize = buf.readUInt32LE(cursor + 20);
    const nameLen = buf.readUInt16LE(cursor + 28);
    const extraLen = buf.readUInt16LE(cursor + 30);
    const commentLen = buf.readUInt16LE(cursor + 32);
    const localOffset = buf.readUInt32LE(cursor + 42);
    const rawName = buf.subarray(cursor + 46, cursor + 46 + nameLen).toString('utf8');
    cursor += 46 + nameLen + extraLen + commentLen;
    if (rawName.endsWith('/')) continue;
    const clean = check(rawName, size);
    if (cursor > eocd || buf.readUInt32LE(localOffset) !== 0x04034b50 ||
        buf.readUInt16LE(localOffset + 6) !== flags || buf.readUInt16LE(localOffset + 8) !== method) {
      throw new Error('Invalid local ZIP header');
    }
    const lNameLen = buf.readUInt16LE(localOffset + 26);
    const lExtraLen = buf.readUInt16LE(localOffset + 28);
    const dataStart = localOffset + 30 + lNameLen + lExtraLen;
    if (dataStart + compSize > cdOffset ||
        buf.subarray(localOffset + 30, localOffset + 30 + lNameLen).toString('utf8') !== rawName) {
      throw new Error('Invalid local file range or name');
    }
    const comp = buf.subarray(dataStart, dataStart + compSize);
    const raw = method === 0 ? Buffer.from(comp) : method === 8 ? zlib.inflateRawSync(comp, { maxOutputLength: Math.max(1, size) }) : (() => { throw new Error(`Unsupported compression method ${method}`); })();
    if (raw.length !== size || crc32(raw) !== expectedCrc) throw new Error(`CRC32 mismatch for ${clean}`);
    out[clean] = raw;
  }
  const keys = Object.keys(out);
  const prefix = keys[0]?.split('/')[0] + '/';
  if (!out['manifest.json'] && out[prefix + 'manifest.json'] && keys.every(k => k.startsWith(prefix))) {
    return validateHashes(Object.fromEntries(keys.map(k => [k.slice(prefix.length), out[k]])));
  }
  return validateHashes(out);
}

function validateHashes(files) {
  if (!files['package-meta.json']) return files;
  const hashes = JSON.parse(files['package-meta.json'].toString('utf8')).filesSha256;
  const keys = Object.keys(files).filter(k => k !== 'package-meta.json');
  if (!hashes || Object.keys(hashes).length !== keys.length ||
      keys.some(k => hashes[k] !== createHash('sha256').update(files[k]).digest('hex'))) {
    throw new Error('Plugin package metadata mismatch');
  }
  return files;
}
