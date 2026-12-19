// OPFS (Origin Private File System) + IndexedDB encrypted payload bridge
(function () {
  const DB_NAME = 'lpu_notes_encrypted_cache';
  const STORE_NAME = 'blobs';
  const OPFS_DIR = 'lpu_notes_cache';

  function sanitizeKey(key) {
    return String(key).replace(/[^a-zA-Z0-9._-]/g, '_');
  }

  async function getOpfsDir() {
    if (!navigator.storage || typeof navigator.storage.getDirectory !== 'function') {
      return null;
    }
    try {
      const root = await navigator.storage.getDirectory();
      return await root.getDirectoryHandle(OPFS_DIR, { create: true });
    } catch (_) {
      return null;
    }
  }

  function openIdb() {
    return new Promise((resolve, reject) => {
      const req = indexedDB.open(DB_NAME, 1);
      req.onupgradeneeded = () => {
        if (!req.result.objectStoreNames.contains(STORE_NAME)) {
          req.result.createObjectStore(STORE_NAME);
        }
      };
      req.onsuccess = () => resolve(req.result);
      req.onerror = () => reject(req.error);
    });
  }

  async function idbRead(key) {
    const db = await openIdb();
    return new Promise((resolve, reject) => {
      const tx = db.transaction(STORE_NAME, 'readonly');
      const req = tx.objectStore(STORE_NAME).get(key);
      req.onsuccess = () => resolve(req.result ? new Uint8Array(req.result) : null);
      req.onerror = () => reject(req.error);
    });
  }

  async function idbWrite(key, bytes) {
    const db = await openIdb();
    return new Promise((resolve, reject) => {
      const tx = db.transaction(STORE_NAME, 'readwrite');
      const req = tx.objectStore(STORE_NAME).put(bytes, key);
      req.onsuccess = () => resolve(true);
      req.onerror = () => reject(req.error);
    });
  }

  async function idbDelete(key) {
    const db = await openIdb();
    return new Promise((resolve, reject) => {
      const tx = db.transaction(STORE_NAME, 'readwrite');
      const req = tx.objectStore(STORE_NAME).delete(key);
      req.onsuccess = () => resolve(true);
      req.onerror = () => reject(req.error);
    });
  }

  async function idbClear() {
    const db = await openIdb();
    return new Promise((resolve, reject) => {
      const tx = db.transaction(STORE_NAME, 'readwrite');
      const req = tx.objectStore(STORE_NAME).clear();
      req.onsuccess = () => resolve(true);
      req.onerror = () => reject(req.error);
    });
  }

  window.lpuCacheBridge = {
    async writeBytes(key, uint8Bytes) {
      const safeKey = sanitizeKey(key);
      const copy = new Uint8Array(uint8Bytes);
      const dir = await getOpfsDir();
      if (dir) {
        try {
          const handle = await dir.getFileHandle(safeKey, { create: true });
          const writable = await handle.createWritable();
          await writable.write(copy);
          await writable.close();
          return true;
        } catch (_) {
          // Fallback to IndexedDB when OPFS writable fails (e.g. Safari private mode)
        }
      }
      return idbWrite(safeKey, copy);
    },

    async readBytes(key) {
      const safeKey = sanitizeKey(key);
      const dir = await getOpfsDir();
      if (dir) {
        try {
          const handle = await dir.getFileHandle(safeKey);
          const file = await handle.getFile();
          return new Uint8Array(await file.arrayBuffer());
        } catch (_) {
          // Fall through to IndexedDB check
        }
      }
      return idbRead(safeKey);
    },

    async deleteBytes(key) {
      const safeKey = sanitizeKey(key);
      const dir = await getOpfsDir();
      if (dir) {
        try {
          await dir.removeEntry(safeKey);
        } catch (_) {}
      }
      try {
        await idbDelete(safeKey);
      } catch (_) {}
      return true;
    },

    async clearAll() {
      const dir = await getOpfsDir();
      if (dir) {
        try {
          const root = await navigator.storage.getDirectory();
          await root.removeEntry(OPFS_DIR, { recursive: true });
        } catch (_) {}
      }
      try {
        await idbClear();
      } catch (_) {}
      return true;
    },

    downloadBytes(filename, mimeType, uint8Bytes) {
      try {
        const blob = new Blob([new Uint8Array(uint8Bytes)], {
          type: mimeType || 'application/octet-stream',
        });
        const url = URL.createObjectURL(blob);
        const a = document.createElement('a');
        a.href = url;
        a.download = sanitizeKey(filename || 'lpu-notes-file');
        a.rel = 'noopener';
        document.body.appendChild(a);
        a.click();
        a.remove();
        setTimeout(() => URL.revokeObjectURL(url), 5000);
        return true;
      } catch (_) {
        return false;
      }
    },

    openBytesInNewTab(mimeType, uint8Bytes) {
      try {
        const blob = new Blob([new Uint8Array(uint8Bytes)], {
          type: mimeType || 'application/pdf',
        });
        const url = URL.createObjectURL(blob);
        const win = window.open(url, '_blank', 'noopener');
        setTimeout(() => URL.revokeObjectURL(url), 60000);
        return Boolean(win);
      } catch (_) {
        return false;
      }
    }
  };
})();
