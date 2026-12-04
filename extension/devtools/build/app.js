'use strict';

const byId = (id) => document.getElementById(id);
const statusLine = byId('status');
const stores = byId('store');
const keys = byId('keys');
const key = byId('key');
const type = byId('type');
const value = byId('value');
const service = 'ext.base_kit.preferences';
let connection;
let values = {};
let revision = 0;

class VmConnection {
  constructor(url) {
    this.pending = new Map();
    this.nextId = 0;
    this.socket = new WebSocket(url);
    this.socket.onmessage = (event) => {
      const message = JSON.parse(event.data);
      const request = this.pending.get(message.id);
      if (!request) return;
      this.pending.delete(message.id);
      if (message.error) request.reject(new Error(message.error.data?.details ?? message.error.message));
      else request.resolve(message.result);
    };
    this.socket.onopen = () => run(refresh);
    this.socket.onclose = () => {
      for (const request of this.pending.values()) request.reject(new Error('VM service disconnected'));
      this.pending.clear();
      if (connection === this) disconnect();
    };
  }

  call(method, params = {}) {
    if (this.socket.readyState !== WebSocket.OPEN) return Promise.reject(new Error('VM service is disconnected'));
    const id = ++this.nextId;
    return new Promise((resolve, reject) => {
      this.pending.set(id, {resolve, reject});
      this.socket.send(JSON.stringify({jsonrpc: '2.0', id, method, params}));
    });
  }
}

function resetEditor() {
  keys.replaceChildren();
  key.value = value.value = '';
  type.value = 's';
  values = {};
  byId('save').disabled = byId('remove').disabled = true;
}

function disconnect() {
  ++revision;
  connection?.socket.close();
  connection = undefined;
  stores.replaceChildren();
  resetEditor();
  statusLine.textContent = 'Waiting for the running app…';
}

function connect(uri) {
  if (!uri || uri === 'null') { disconnect(); return; }
  const url = new URL(uri);
  if (url.protocol === 'http:') url.protocol = 'ws:';
  if (url.protocol === 'https:') url.protocol = 'wss:';
  if (!url.pathname.endsWith('/ws')) url.pathname = url.pathname.replace(/\/?$/, '/ws');
  if (connection?.socket.url === url.href) return;
  disconnect();
  connection = new VmConnection(url.href);
}

function run(action) {
  const current = connection;
  action().catch((error) => { if (connection === current) statusLine.textContent = error.message; });
}

async function refresh() {
  if (!connection) return;
  const current = connection;
  const request = ++revision;
  const previous = stores.value;
  const vm = await current.call('getVM');
  const options = [];
  for (const isolate of vm.isolates) {
    const details = await current.call('getIsolate', {isolateId: isolate.id});
    if (!details.extensionRPCs?.includes(service)) continue;
    const result = await current.call(service, {isolateId: isolate.id, action: 'stores'});
    for (const store of result.stores) {
      const config = store.options;
      const names = [...new Set([config.storeName, config.fileName, config.suite, config.desktopFileName].filter(Boolean))];
      const label = [isolate.name, ...names, config.backend === 'sharedPreferences' ? 'SharedPreferences' : '',
        config.keyPrefix != null ? 'prefix ' + JSON.stringify(config.keyPrefix) : ''].filter(Boolean);
      if (!names.length) label.splice(1, 0, 'default');
      options.push(new Option(label.join(' / '), JSON.stringify([isolate.id, store.id])));
    }
  }
  if (request !== revision) return;
  stores.replaceChildren(...options);
  if (options.some((option) => option.value === previous)) stores.value = previous;
  await read();
}

function inspect(selection, action, params = {}) {
  const [isolateId, store] = JSON.parse(selection);
  return connection.call(service, {isolateId, store, action, ...params});
}

async function read(selectedKey) {
  const request = ++revision;
  const selection = stores.value;
  resetEditor();
  if (!selection) {
    statusLine.textContent = 'Open a settings store in the debug app, then refresh.';
    return;
  }
  const result = await inspect(selection, 'read');
  if (request !== revision) return;
  values = result.values;
  const names = Object.keys(values).sort();
  keys.replaceChildren(...names.map((name) => new Option(name || '(empty key)', name)));
  keys.selectedIndex = selectedKey === undefined ? -1 : names.indexOf(selectedKey);
  selectKey();
  byId('save').disabled = false;
  statusLine.textContent = names.length + (names.length === 1 ? ' key' : ' keys');
}

function selectKey() {
  if (keys.selectedIndex < 0) return;
  key.value = keys.value;
  const wire = values[key.value];
  type.value = wire[0];
  value.value = type.value === 'b' ? String(wire === 'b1') : wire.slice(1);
  byId('remove').disabled = false;
}

function encoded() {
  const body = value.value;
  if (type.value === 'b') {
    if (body !== 'true' && body !== 'false') throw new Error('Enter true or false.');
    return body === 'true' ? 'b1' : 'b0';
  }
  if (type.value === 'l') {
    const list = JSON.parse(body);
    if (!Array.isArray(list) || !list.every((entry) => typeof entry === 'string')) {
      throw new Error('Enter a JSON array of strings.');
    }
  }
  return type.value + body;
}

byId('refresh').onclick = () => run(refresh);
stores.onchange = () => run(() => read());
keys.onchange = selectKey;
key.oninput = () => { byId('remove').disabled = !Object.hasOwn(values, key.value); };
document.querySelector('form').onsubmit = (event) => {
  event.preventDefault();
  run(async () => {
    const selection = stores.value;
    const name = key.value;
    await inspect(selection, 'write', {key: name, value: encoded()});
    if (stores.value === selection) await read(name);
  });
};
byId('remove').onclick = () => run(async () => {
  const selection = stores.value;
  await inspect(selection, 'remove', {key: key.value});
  if (stores.value === selection) await read();
});

const host = window.parent;
const post = (type) => host.postMessage({type, source: 'ExtensionManager'}, location.origin);
window.addEventListener('message', (event) => {
  if (event.source !== host || event.origin !== location.origin || event.data?.source === 'ExtensionManager') return;
  switch (event.data?.type) {
    case 'ping': post('pong'); break;
    case 'vmServiceConnection': connect(event.data.data?.uri); break;
    case 'themeUpdate': document.documentElement.style.colorScheme = event.data.data?.theme; break;
    case 'forceReload': location.reload(); break;
  }
});
post('vmServiceConnection');
