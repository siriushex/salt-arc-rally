const scene = document.querySelector('.scene');
const panel = document.querySelector('.panel');
const search = document.querySelector('.search input');
const nav = document.querySelector('.tabs');
const settings = document.querySelector('.settings');
const profile = document.querySelector('#profile');
const compare = document.querySelector('#compare');
const status = document.querySelector('.status');
const output = document.querySelector('.json-output');
const launcher = document.querySelector('.open');
const storageKey = 'salt-arc-dev-profiles-v1';

const fields = tabs.flatMap(tab => tab.groups.flatMap(([, rows]) => rows));
const defaults = Object.fromEntries(fields.filter(field => field.type !== 'action')
  .map(field => [field.id, field.value]));
let activeTab = document.body.dataset.tab;
let values = { ...defaults, ...(activeTab === 'color' ? colorPreset : {}) };
let comparing = false;
let profiles = {};

function normalize(field, value) {
  if (field.type === 'boolean') return typeof value === 'boolean' ? value : field.value;
  if (field.type === 'enum') return field.options.includes(value) ? value : field.value;
  if (!Number.isFinite(value)) return field.value;
  const clamped = Math.max(field.min, Math.min(field.max, value));
  const snapped = field.min + Math.round((clamped - field.min) / field.step) * field.step;
  return Number(snapped.toFixed(5));
}

try {
  const saved = JSON.parse(localStorage.getItem(storageKey) || '{}');
  for (const slot of ['A', 'B', 'C']) {
    if (!saved?.[slot] || typeof saved[slot] !== 'object') continue;
    profiles[slot] = Object.fromEntries(fields.filter(field => field.type !== 'action')
      .map(field => [field.id, normalize(field, saved[slot][field.id])]));
  }
} catch {
  // File URLs and private browsing may restrict access to storage.
}

function add(tag, parent, props = {}) {
  const node = Object.assign(document.createElement(tag), props);
  parent.append(node);
  return node;
}

function applyColor() {
  const warmth = values.temperature / 100;
  const warmLut = values.lut === 'Тёплый закат';
  const coolLut = values.lut === 'Холодные тени';
  const chroma = values.lut === 'Монохром' ? 0 : values.saturation / 100;
  const filters = {
    luma: 2 ** (values.exposure / 2) * (1 + values.highlights / 390 + values.shadows / 410),
    contrast: values.contrast / 100 + (values.highlights - values.shadows) / 420,
    sat: chroma,
    sepia: Math.abs(warmth) * .55 + (warmLut || coolLut ? .25 : 0),
    hue: warmth < 0 || coolLut ? '166deg' : warmLut ? '-16deg' : '0deg',
    vignette: values.vignette / 125,
    grain: values.grain / 275,
  };
  Object.entries(filters).forEach(([name, value]) => scene.style.setProperty('--' + name, value));
}

function exportJSON() {
  return JSON.stringify({ version: 1, settings: values }, null, 2);
}

function setStatus(message) {
  status.textContent = message;
  output.hidden = true;
}

function updateColorAndExport() {
  applyColor();
  if (!output.hidden) output.value = exportJSON();
}

function act(id) {
  if (id === 'resetAll') {
    values = { ...defaults };
    updateColorAndExport();
    render();
    setStatus('Параметры сброшены');
    return;
  }
  setStatus(id === 'teleport'
    ? 'Команда в превью: ' + values.level + ' → ' + values.waypoint
    : 'Команда в превью: перезапуск уровня');
}

function display(value, field) {
  if (field.type === 'boolean') return value ? 'Вкл.' : 'Выкл.';
  return String(value) + (field.unit ? ' ' + field.unit : '');
}

function addRow(field, group) {
  const row = add('div', group, { className: 'row' });
  if (field.type === 'action') {
    row.classList.add('action');
    add('span', row, { textContent: field.label });
    add('button', row, { type: 'button', textContent: 'Выполнить' })
      .addEventListener('click', () => act(field.id));
    return;
  }

  const id = 'field-' + field.id;
  add('label', row, { htmlFor: id, textContent: field.label });
  let input;
  let numeric;
  let readout;
  if (field.type === 'enum') {
    input = add('select', row, { id });
    field.options.forEach(option => add('option', input, { value: option, textContent: option }));
  } else if (field.type === 'boolean') {
    input = add('input', row, { type: 'checkbox', id });
    readout = add('span', row, { className: 'value' });
  } else {
    const limits = { min: field.min, max: field.max, step: field.step };
    input = add('input', row, { type: 'range', id, ...limits });
    const holder = add('span', row, { className: 'value' });
    numeric = add('input', holder, { type: 'number', ...limits });
    numeric.setAttribute('aria-label', field.label + ', точное значение');
    if (field.unit) add('span', holder, { textContent: field.unit });
  }

  const reset = add('button', row, { className: 'reset', type: 'button', textContent: '↶' });
  reset.setAttribute('aria-label', 'Сбросить: ' + field.label);
  reset.title = 'По умолчанию: ' + display(field.value, field);
  const delta = add('div', row, { className: 'compare-value', hidden: true });

  function refresh() {
    const value = values[field.id];
    const changed = value !== field.value;
    row.classList.toggle('changed', changed);
    reset.disabled = !changed;
    if (field.type === 'boolean') {
      input.checked = value;
      readout.textContent = display(value, field);
    } else {
      input.value = value;
    }
    if (numeric) numeric.value = value;

    const baseline = profiles[profile.value]?.[field.id];
    delta.hidden = !comparing || baseline === undefined || value === baseline;
    delta.textContent = delta.hidden ? '' : profile.value + ': ' + display(baseline, field)
      + ' → ' + display(value, field);
  }

  function change(value) {
    values[field.id] = normalize(field, value);
    refresh();
    updateColorAndExport();
  }

  input.addEventListener('input', () => change(field.type === 'boolean' ? input.checked :
    field.type === 'number' ? input.valueAsNumber : input.value));
  numeric?.addEventListener('change', () => {
    if (numeric.value === '') refresh();
    else change(numeric.valueAsNumber);
  });
  reset.addEventListener('click', () => change(field.value));
  refresh();
}

function render() {
  const query = search.value.toLocaleLowerCase('ru').trim();
  const matches = text => text.toLocaleLowerCase('ru').includes(query);
  settings.replaceChildren();
  settings.scrollTop = 0;
  nav.querySelectorAll('button').forEach(button => {
    button.setAttribute('aria-current', String(!query && button.dataset.tab === activeTab));
  });
  for (const tab of tabs) {
    if (!query && tab.id !== activeTab) continue;
    for (const [heading, rows] of tab.groups) {
      const shown = rows.filter(field =>
        matches(tab.title + ' ' + heading + ' ' + field.label + ' ' + (field.options || []).join(' ')));
      if (!shown.length) continue;
      const group = add('section', settings);
      add('h2', group, { className: 'group-title', textContent: query ? tab.title + ' / ' + heading : heading });
      shown.forEach(field => addRow(field, group));
    }
  }
  if (!settings.childElementCount) add('p', settings, { textContent: 'Параметры не найдены' });
}

for (const tab of tabs) {
  const button = add('button', nav, { type: 'button', textContent: tab.title });
  button.dataset.tab = tab.id;
  button.addEventListener('click', () => {
    activeTab = tab.id;
    search.value = '';
    render();
  });
}

search.addEventListener('input', render);
profile.addEventListener('change', () => {
  setStatus(profiles[profile.value] ? 'Выбран профиль ' + profile.value : 'Профиль ' + profile.value + ' пуст');
  if (comparing && !profiles[profile.value]) {
    comparing = false;
    compare.setAttribute('aria-pressed', 'false');
  }
  render();
});
document.querySelector('#save').addEventListener('click', () => {
  profiles[profile.value] = { ...values };
  try {
    localStorage.setItem(storageKey, JSON.stringify(profiles));
    setStatus('Профиль ' + profile.value + ' сохранён');
  } catch {
    setStatus('Профиль ' + profile.value + ' сохранён до закрытия страницы');
  }
  if (comparing) render();
});
document.querySelector('#load').addEventListener('click', () => {
  if (!profiles[profile.value]) {
    setStatus('Профиль ' + profile.value + ' пуст');
    return;
  }
  values = { ...profiles[profile.value] };
  setStatus('Профиль ' + profile.value + ' загружен');
  updateColorAndExport();
  render();
});
compare.addEventListener('click', () => {
  if (!profiles[profile.value]) {
    setStatus('Сначала сохраните профиль ' + profile.value);
    return;
  }
  comparing = !comparing;
  compare.setAttribute('aria-pressed', String(comparing));
  const count = Object.keys(defaults).filter(key => values[key] !== profiles[profile.value][key]).length;
  setStatus(comparing ? profile.value + ' · различий: ' + count : 'Сравнение закрыто');
  render();
});

document.querySelector('#copy').addEventListener('click', async () => {
  const json = exportJSON();
  try {
    await navigator.clipboard.writeText(json);
    setStatus('JSON скопирован');
  } catch {
    output.value = json;
    output.hidden = false;
    output.focus();
    output.select();
    status.textContent = 'JSON выделен для ручного копирования';
  }
});

function togglePanel() {
  panel.hidden = !panel.hidden;
  launcher.hidden = !panel.hidden;
  launcher.setAttribute('aria-expanded', String(!panel.hidden));
  if (panel.hidden) launcher.focus();
  else search.focus({ preventScroll: true });
}

launcher.addEventListener('click', togglePanel);
document.querySelector('.close').addEventListener('click', togglePanel);
document.addEventListener('keydown', event => {
  if (event.repeat || event.ctrlKey || event.metaKey || event.altKey) return;
  if (event.code === 'F1' || event.code === 'Backquote' ||
      (event.code === 'Escape' && !panel.hidden && !search.value && output.hidden)) {
    event.preventDefault();
    togglePanel();
  }
});
let gestureUsed = false;
document.addEventListener('touchstart', event => {
  if (event.touches.length !== 3 || gestureUsed) return;
  gestureUsed = true;
  event.preventDefault();
  togglePanel();
}, { passive: false });
for (const eventName of ['touchend', 'touchcancel']) {
  document.addEventListener(eventName, event => {
    if (event.touches.length === 0) gestureUsed = false;
  });
}

applyColor();
render();
