import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import test from 'node:test';

const require = createRequire(import.meta.url);
const {
  createLpuPwaBridge,
  detectPlatform,
  detectStandalone,
} = require('../../apps/flutter_app/web/lpu_pwa_bridge.js');

function createMockWindow({
  userAgent = 'Mozilla/5.0 (X11; Linux x86_64) Chrome/130.0',
  platform = 'Linux x86_64',
  maxTouchPoints = 0,
  standaloneMedia = false,
  iosStandalone = false,
  openImpl = () => null,
} = {}) {
  const listeners = new Map();
  return {
    navigator: {
      userAgent,
      platform,
      maxTouchPoints,
      standalone: iosStandalone,
    },
    matchMedia(query) {
      return {
        matches: standaloneMedia && query.includes('standalone'),
      };
    },
    addEventListener(type, handler) {
      const list = listeners.get(type) ?? [];
      list.push(handler);
      listeners.set(type, list);
    },
    dispatch(type, event = {}) {
      for (const handler of listeners.get(type) ?? []) {
        handler(event);
      }
    },
    open: openImpl,
  };
}

test('detectPlatform identifies Android, iOS, iPadOS, and desktop', () => {
  assert.equal(
    detectPlatform({ userAgent: 'Mozilla/5.0 (Linux; Android 14; Pixel 8)' }),
    'android',
  );
  assert.equal(
    detectPlatform({ userAgent: 'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0)' }),
    'ios',
  );
  assert.equal(
    detectPlatform({
      userAgent: 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)',
      platform: 'MacIntel',
      maxTouchPoints: 5,
    }),
    'ios',
  );
  assert.equal(
    detectPlatform({
      userAgent: 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)',
      platform: 'Win32',
      maxTouchPoints: 0,
    }),
    'desktop',
  );
});

test('detectStandalone detects display-mode and iOS standalone', () => {
  assert.equal(
    detectStandalone(
      createMockWindow({ standaloneMedia: true }),
      { standalone: false },
    ),
    true,
  );
  assert.equal(
    detectStandalone(
      createMockWindow({ standaloneMedia: false }),
      { standalone: true },
    ),
    true,
  );
  assert.equal(
    detectStandalone(
      createMockWindow({ standaloneMedia: false }),
      { standalone: false },
    ),
    false,
  );
});

test('captures beforeinstallprompt, prompts once, and marks accepted install', async () => {
  const win = createMockWindow();
  const bridge = createLpuPwaBridge(win);
  let notifications = 0;
  const cb = () => {
    notifications += 1;
  };
  bridge.subscribe(cb);

  assert.equal(bridge.canInstall(), false);
  assert.equal(bridge.isStandalone(), false);

  let prevented = false;
  let prompted = false;
  win.dispatch('beforeinstallprompt', {
    preventDefault() {
      prevented = true;
    },
    async prompt() {
      prompted = true;
    },
    userChoice: Promise.resolve({ outcome: 'accepted' }),
  });

  assert.equal(prevented, true);
  assert.equal(bridge.canInstall(), true);
  assert.equal(notifications, 1);

  const accepted = await bridge.promptInstall();
  assert.equal(prompted, true);
  assert.equal(accepted, true);
  assert.equal(bridge.canInstall(), false);
  assert.equal(bridge.isStandalone(), true);
  assert.equal(notifications, 2);

  // Second call is a no-op once prompt is consumed.
  assert.equal(await bridge.promptInstall(), false);

  bridge.unsubscribe(cb);
  win.dispatch('appinstalled');
  assert.equal(notifications, 2);
});

test('dismissed install keeps standalone false and clears consumed prompt', async () => {
  const win = createMockWindow();
  const bridge = createLpuPwaBridge(win);

  win.dispatch('beforeinstallprompt', {
    preventDefault() {},
    async prompt() {},
    userChoice: Promise.resolve({ outcome: 'dismissed' }),
  });

  assert.equal(await bridge.promptInstall(), false);
  assert.equal(bridge.isStandalone(), false);
  assert.equal(bridge.canInstall(), false);
});

test('canInstall stays false when already running standalone', () => {
  const win = createMockWindow({ standaloneMedia: true });
  const bridge = createLpuPwaBridge(win);

  win.dispatch('beforeinstallprompt', {
    preventDefault() {},
    async prompt() {},
    userChoice: Promise.resolve({ outcome: 'accepted' }),
  });

  assert.equal(bridge.isStandalone(), true);
  assert.equal(bridge.canInstall(), false);
});

test('openUrl uses noopener,noreferrer and validates scheme', () => {
  const calls = [];
  const win = createMockWindow({
    openImpl: (...args) => {
      calls.push(args);
      return null; // browsers return null with noopener even on success
    },
  });
  const bridge = createLpuPwaBridge(win);

  assert.equal(
    bridge.openUrl('https://play.google.com/store/apps/details?id=com.lpunotes.lpu_notes'),
    true,
  );
  assert.deepEqual(calls, [
    [
      'https://play.google.com/store/apps/details?id=com.lpunotes.lpu_notes',
      '_blank',
      'noopener,noreferrer',
    ],
  ]);

  assert.equal(bridge.openUrl('javascript:alert(1)'), false);
  assert.equal(calls.length, 1);

  const throwingBridge = createLpuPwaBridge(
    createMockWindow({
      openImpl: () => {
        throw new Error('blocked');
      },
    }),
  );
  assert.equal(
    throwingBridge.openUrl('https://play.google.com/store/apps/details?id=com.lpunotes.lpu_notes'),
    false,
  );
});
