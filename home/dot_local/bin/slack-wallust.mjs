#!/usr/bin/env node
// Launch official Slack Desktop with a dedicated profile + loopback CDP port
// and live-sync ~/.cache/wallust/slack.css into every Slack window (including
// pop-out threads and huddles) without modifying Slack's binary or app.asar.
//
// Usage:
//   node slack-wallust.mjs [slack args...]  Launch Slack (or focus if running) & watch CSS
//   node slack-wallust.mjs --sync           Push current slack.css to running Slack & exit
//   node slack-wallust.mjs --attach         Attach watcher to an already-running CDP Slack

import { spawn } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

const PORT = Number(process.env.SLACK_WALLUST_PORT || 9229);
const CSS_PATH =
  process.env.SLACK_WALLUST_CSS ||
  path.join(os.homedir(), '.cache', 'wallust', 'slack.css');
const PROFILE_DIR =
  process.env.SLACK_WALLUST_PROFILE ||
  (process.platform === 'win32'
    ? path.join(process.env.APPDATA || path.join(os.homedir(), 'AppData', 'Roaming'), 'Slack-Wallust')
    : path.join(process.env.XDG_CONFIG_HOME || path.join(os.homedir(), '.config'), 'Slack-Wallust'));
const STYLE_ID = 'wallust-slack-theme';

const args = process.argv.slice(2);
const SYNC_ONLY = args.includes('--sync');
const ATTACH_ONLY = args.includes('--attach');
const SLACK_ARGS = args.filter((a) => a !== '--sync' && a !== '--attach');

function readCss() {
  try {
    return fs.readFileSync(CSS_PATH, 'utf8');
  } catch {
    return '';
  }
}

function findSlackExe() {
  if (process.env.SLACK_EXE && fs.existsSync(process.env.SLACK_EXE)) {
    return process.env.SLACK_EXE;
  }
  if (process.platform === 'win32') {
    const scoop = process.env.SCOOP || path.join(os.homedir(), 'scoop');
    const candidates = [
      path.join(scoop, 'apps', 'slack', 'current', 'slack.exe'),
      path.join(os.homedir(), 'scoop', 'apps', 'slack', 'current', 'slack.exe'),
    ];
    const localAppData = process.env.LOCALAPPDATA || path.join(os.homedir(), 'AppData', 'Local');
    const squirrelDir = path.join(localAppData, 'slack');
    try {
      const appDirs = fs
        .readdirSync(squirrelDir)
        .filter((d) => d.startsWith('app-'))
        .sort()
        .reverse();
      for (const dir of appDirs) {
        candidates.push(path.join(squirrelDir, dir, 'slack.exe'));
      }
    } catch {}
    for (const c of candidates) {
      if (fs.existsSync(c)) return c;
    }
    return '';
  }
  for (const c of ['/usr/bin/slack', '/usr/lib/slack/slack', '/opt/slack/slack']) {
    if (fs.existsSync(c)) return c;
  }
  return '';
}

async function fetchJson(endpoint, timeoutMs = 400) {
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), timeoutMs);
  try {
    const res = await fetch(`http://127.0.0.1:${PORT}${endpoint}`, { signal: ctrl.signal });
    if (!res.ok) return null;
    return await res.json();
  } catch {
    return null;
  } finally {
    clearTimeout(timer);
  }
}

function isThemeableTarget(info) {
  if (!info) return false;
  if (!['page', 'webview', 'other'].includes(info.type)) return false;
  const url = info.url || '';
  if (url.startsWith('devtools://') || url.startsWith('chrome-extension://')) return false;
  return (
    url === '' ||
    url === 'about:blank' ||
    /^https:\/\/(?:[^/]+\.)?slack\.com(?:\/|$)/i.test(url) ||
    url.startsWith('file://')
  );
}

function buildInjectSource(css) {
  const cssJson = JSON.stringify(css);
  const idJson = JSON.stringify(STYLE_ID);
  return `(() => {
    const ID = ${idJson};
    const CSS = ${cssJson};
    const apply = (doc) => {
      if (!doc) return;
      const root = doc.head || doc.documentElement;
      if (!root) return;
      let el = doc.getElementById(ID);
      if (!el) {
        el = doc.createElement('style');
        el.id = ID;
        root.appendChild(el);
      } else if (el.parentNode !== root || el.nextElementSibling) {
        root.appendChild(el);
      }
      if (el.textContent !== CSS) el.textContent = CSS;
    };
    window.__wallustSlackCss = CSS;
    apply(document);
    if (!window.__wallustSlackObserver) {
      const obs = new MutationObserver(() => {
        if (!document.getElementById(ID) && typeof window.__wallustSlackCss === 'string') {
          apply(document);
        }
      });
      obs.observe(document.documentElement, { childList: true, subtree: true });
      window.__wallustSlackObserver = obs;
    }
  })();`;
}

class CdpClient {
  constructor(wsUrl) {
    this.wsUrl = wsUrl;
    this.nextId = 1;
    this.pending = new Map();
    this.listeners = new Map();
  }

  connect() {
    return new Promise((resolve, reject) => {
      const ws = new WebSocket(this.wsUrl);
      this.ws = ws;
      ws.addEventListener('open', () => resolve(this));
      ws.addEventListener('error', (err) => reject(err));
      ws.addEventListener('message', (ev) => {
        let msg;
        try {
          msg = JSON.parse(String(ev.data));
        } catch {
          return;
        }
        if (msg.id) {
          const slot = this.pending.get(msg.id);
          if (slot) {
            this.pending.delete(msg.id);
            if (msg.error) slot.reject(new Error(msg.error.message || 'CDP error'));
            else slot.resolve(msg.result);
          }
          return;
        }
        if (msg.method) {
          const cbs = this.listeners.get(msg.method);
          if (cbs) {
            for (const cb of cbs) cb(msg.params, msg.sessionId);
          }
        }
      });
      ws.addEventListener('close', () => {
        for (const [, slot] of this.pending) slot.reject(new Error('CDP closed'));
        this.pending.clear();
        const cbs = this.listeners.get('__close');
        if (cbs) for (const cb of cbs) cb();
      });
    });
  }

  on(method, cb) {
    if (!this.listeners.has(method)) this.listeners.set(method, new Set());
    this.listeners.get(method).add(cb);
  }

  send(method, params = {}, sessionId = undefined) {
    return new Promise((resolve, reject) => {
      if (!this.ws || this.ws.readyState !== WebSocket.OPEN) {
        reject(new Error('CDP not connected'));
        return;
      }
      const id = this.nextId++;
      this.pending.set(id, { resolve, reject });
      const payload = sessionId ? { id, method, params, sessionId } : { id, method, params };
      this.ws.send(JSON.stringify(payload));
    });
  }

  close() {
    try {
      this.ws?.close();
    } catch {}
  }
}

async function syncOnce() {
  const css = readCss();
  if (!css) return;
  const targets = await fetchJson('/json/list', 400);
  if (!Array.isArray(targets)) return;
  const source = buildInjectSource(css);
  await Promise.all(
    targets
      .filter((t) => t.webSocketDebuggerUrl && isThemeableTarget(t))
      .map(async (t) => {
        const client = new CdpClient(t.webSocketDebuggerUrl);
        try {
          await client.connect();
          await client.send('Runtime.evaluate', { expression: source, silent: true });
        } catch {
        } finally {
          client.close();
        }
      }),
  );
}

async function watchSession(browserWsUrl) {
  const cdp = await new CdpClient(browserWsUrl).connect();
  const sessions = new Map(); // sessionId -> { targetId, url, scriptId }

  const applyToSession = async (sessionId, css) => {
    const entry = sessions.get(sessionId);
    if (!entry || !css) return;
    const source = buildInjectSource(css);
    try {
      if (entry.scriptId) {
        await cdp.send('Page.removeScriptToEvaluateOnNewDocument', { identifier: entry.scriptId }, sessionId).catch(() => {});
        entry.scriptId = null;
      }
      const added = await cdp
        .send('Page.addScriptToEvaluateOnNewDocument', { source }, sessionId)
        .catch(() => null);
      if (added?.identifier) entry.scriptId = added.identifier;
      await cdp.send('Runtime.evaluate', { expression: source, silent: true }, sessionId);
    } catch {}
  };

  const attachTarget = async (info) => {
    if (!isThemeableTarget(info)) return;
    for (const s of sessions.values()) {
      if (s.targetId === info.targetId) return;
    }
    try {
      const res = await cdp.send('Target.attachToTarget', {
        targetId: info.targetId,
        flatten: true,
      });
      if (!res?.sessionId) return;
      sessions.set(res.sessionId, { targetId: info.targetId, url: info.url || '', scriptId: null });
      await cdp.send('Page.enable', {}, res.sessionId).catch(() => {});
      await applyToSession(res.sessionId, readCss());
    } catch {}
  };

  cdp.on('Target.attachedToTarget', async (params) => {
    const info = params?.targetInfo;
    const sid = params?.sessionId;
    if (!sid || !isThemeableTarget(info)) return;
    if (!sessions.has(sid)) {
      sessions.set(sid, { targetId: info.targetId, url: info.url || '', scriptId: null });
      await cdp.send('Page.enable', {}, sid).catch(() => {});
      await applyToSession(sid, readCss());
    }
  });

  cdp.on('Target.detachedFromTarget', (params) => {
    if (params?.sessionId) sessions.delete(params.sessionId);
  });

  cdp.on('Target.targetCreated', (params) => {
    if (params?.targetInfo) void attachTarget(params.targetInfo);
  });

  cdp.on('Target.targetInfoChanged', (params) => {
    const info = params?.targetInfo;
    if (!info) return;
    let known = false;
    for (const [sid, entry] of sessions) {
      if (entry.targetId === info.targetId) {
        known = true;
        if (entry.url !== info.url) {
          entry.url = info.url || '';
          if (isThemeableTarget(info)) void applyToSession(sid, readCss());
        }
      }
    }
    if (!known && isThemeableTarget(info)) void attachTarget(info);
  });

  await cdp.send('Target.setDiscoverTargets', { discover: true });
  await cdp
    .send('Target.setAutoAttach', {
      autoAttach: true,
      waitForDebuggerOnStart: false,
      flatten: true,
    })
    .catch(() => {});

  const { targetInfos } = (await cdp.send('Target.getTargets')) || { targetInfos: [] };
  for (const info of targetInfos || []) {
    await attachTarget(info);
  }

  // Watch the directory containing slack.css so atomic renames by wallust fire reliably.
  const cssDir = path.dirname(CSS_PATH);
  const cssFile = path.basename(CSS_PATH);
  fs.mkdirSync(cssDir, { recursive: true });
  let debounce = null;
  const watcher = fs.watch(cssDir, (_ev, filename) => {
    if (filename && filename !== cssFile) return;
    clearTimeout(debounce);
    debounce = setTimeout(() => {
      const css = readCss();
      if (!css) return;
      for (const sid of sessions.keys()) void applyToSession(sid, css);
    }, 80);
  });

  // Periodic lightweight rescan catches webviews/popouts created across Electron boundaries.
  const rescan = setInterval(async () => {
    try {
      const res = await cdp.send('Target.getTargets');
      for (const info of res?.targetInfos || []) {
        if (isThemeableTarget(info)) await attachTarget(info);
      }
    } catch {}
  }, 5000);

  await new Promise((resolve) => {
    cdp.on('__close', resolve);
  });
  clearInterval(rescan);
  clearTimeout(debounce);
  watcher.close();
}

async function main() {
  if (SYNC_ONLY) {
    await syncOnce();
    return;
  }

  let version = await fetchJson('/json/version', 400);
  if (version?.webSocketDebuggerUrl) {
    if (ATTACH_ONLY) {
      await watchSession(version.webSocketDebuggerUrl);
      return;
    }
    // Slack is already running with CDP; forward args to focus the existing window and push fresh CSS.
    const exe = findSlackExe();
    if (exe) {
      spawn(exe, [`--user-data-dir=${PROFILE_DIR}`, ...SLACK_ARGS], {
        detached: true,
        stdio: 'ignore',
      }).unref();
    }
    await syncOnce();
    return;
  }

  if (ATTACH_ONLY) {
    process.stderr.write(`No Slack CDP instance listening on 127.0.0.1:${PORT}\n`);
    process.exit(1);
  }

  const exe = findSlackExe();
  if (!exe) {
    process.stderr.write('Could not locate Slack executable (set SLACK_EXE or install scoop extras/slack).\n');
    process.exit(1);
  }

  fs.mkdirSync(PROFILE_DIR, { recursive: true });
  const child = spawn(
    exe,
    [`--user-data-dir=${PROFILE_DIR}`, `--remote-debugging-port=${PORT}`, ...SLACK_ARGS],
    { detached: false, stdio: 'ignore' },
  );

  let exited = false;
  child.once('exit', () => {
    exited = true;
  });

  const deadline = Date.now() + 30000;
  while (Date.now() < deadline && !exited) {
    version = await fetchJson('/json/version', 300);
    if (version?.webSocketDebuggerUrl) break;
    await new Promise((r) => setTimeout(r, 200));
  }

  if (!version?.webSocketDebuggerUrl) {
    process.stderr.write(`Timed out waiting for Slack CDP on 127.0.0.1:${PORT}\n`);
    process.exit(1);
  }

  await watchSession(version.webSocketDebuggerUrl);
}

main().catch((err) => {
  process.stderr.write(`${err?.message || err}\n`);
  process.exit(1);
});
