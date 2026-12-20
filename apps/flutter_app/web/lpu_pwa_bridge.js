// Early PWA install & platform detection bridge for Flutter Web.
// Loaded in <head> before Flutter boots so the one-shot `beforeinstallprompt`
// event is never missed.
(function (global) {
  function detectPlatform(nav) {
    const ua = String((nav && nav.userAgent) || '').toLowerCase();
    const platform = String((nav && nav.platform) || '').toLowerCase();
    const maxTouchPoints = Number((nav && nav.maxTouchPoints) || 0);

    if (ua.includes('android')) return 'android';
    if (
      /iphone|ipad|ipod/.test(ua) ||
      (platform === 'macintel' && maxTouchPoints > 1)
    ) {
      return 'ios';
    }
    return 'desktop';
  }

  function detectStandalone(win, nav) {
    try {
      if (win && typeof win.matchMedia === 'function') {
        const modes = [
          'standalone',
          'minimal-ui',
          'fullscreen',
          'window-controls-overlay',
        ];
        for (let i = 0; i < modes.length; i++) {
          if (win.matchMedia('(display-mode: ' + modes[i] + ')').matches) {
            return true;
          }
        }
      }
    } catch (_) {
      // Fall through to iOS navigator.standalone check.
    }
    return Boolean(nav && nav.standalone === true);
  }

  function createLpuPwaBridge(win) {
    const nav = (win && win.navigator) || {};
    const listeners = new Set();
    let deferredPrompt = null;
    let installed = detectStandalone(win, nav);

    function emit() {
      listeners.forEach((cb) => {
        try {
          cb();
        } catch (_) {
          // Listener errors must not break bridge notifications.
        }
      });
    }

    if (win && typeof win.addEventListener === 'function') {
      win.addEventListener('beforeinstallprompt', (event) => {
        if (event && typeof event.preventDefault === 'function') {
          event.preventDefault();
        }
        deferredPrompt = event || null;
        emit();
      });

      win.addEventListener('appinstalled', () => {
        deferredPrompt = null;
        installed = true;
        emit();
      });
    }

    return {
      isStandalone() {
        return installed || detectStandalone(win, nav);
      },
      getPlatform() {
        return detectPlatform(nav);
      },
      canInstall() {
        return Boolean(deferredPrompt) && !this.isStandalone();
      },
      async promptInstall() {
        if (!deferredPrompt || this.isStandalone()) return false;
        const promptEvent = deferredPrompt;
        deferredPrompt = null;
        try {
          await promptEvent.prompt();
          const choice = await promptEvent.userChoice;
          const accepted = Boolean(choice && choice.outcome === 'accepted');
          if (accepted) {
            installed = true;
          }
          emit();
          return accepted;
        } catch (_) {
          emit();
          return false;
        }
      },
      openUrl(url) {
        if (!win || typeof win.open !== 'function') return false;
        if (typeof url !== 'string' || !/^https?:\/\//i.test(url)) return false;
        try {
          // With `noopener`, browsers return `null` even when the tab opens.
          win.open(url, '_blank', 'noopener,noreferrer');
          return true;
        } catch (_) {
          return false;
        }
      },
      subscribe(cb) {
        if (typeof cb !== 'function') return () => {};
        listeners.add(cb);
        return () => listeners.delete(cb);
      },
      unsubscribe(cb) {
        listeners.delete(cb);
      },
    };
  }

  if (typeof module !== 'undefined' && module.exports) {
    module.exports = { createLpuPwaBridge, detectPlatform, detectStandalone };
  }

  if (global && global.window) {
    global.window.lpuPwaBridge = createLpuPwaBridge(global.window);
  }
})(typeof globalThis !== 'undefined' ? globalThis : this);
