/* Aster 记忆库数据层：IndexedDB 持久化 + localStorage 旧记忆自动迁移 */
var AsterMemDB = (function () {
  var DB_NAME = "aster-db";
  var STORE = "memories";
  var MIGRATED_KEY = "aster.mem.migrated";
  var OLD_KEY = "aster.mem";
  var db = null;
  var cache = [];

  function open() {
    return new Promise(function (resolve, reject) {
      if (db) return resolve(db);
      if (!window.indexedDB) return reject(new Error("IndexedDB 不可用"));
      var req = window.indexedDB.open(DB_NAME, 1);
      req.onupgradeneeded = function (e) {
        var d = e.target.result;
        if (!d.objectStoreNames.contains(STORE)) {
          d.createObjectStore(STORE, { keyPath: "id" });
        }
      };
      req.onsuccess = function (e) { db = e.target.result; resolve(db); };
      req.onerror = function (e) { reject(e.target.error || new Error("打开数据库失败")); };
      req.onblocked = function () {};
    });
  }

  function getAll() {
    return new Promise(function (resolve, reject) {
      if (!db) return reject(new Error("数据库未打开"));
      var tx = db.transaction(STORE, "readonly");
      var req = tx.objectStore(STORE).getAll();
      req.onsuccess = function () { resolve(req.result || []); };
      req.onerror = function (e) { reject(e.target.error); };
    });
  }

  function put(mem) {
    return new Promise(function (resolve, reject) {
      if (!db) return reject(new Error("数据库未打开"));
      var tx = db.transaction(STORE, "readwrite");
      tx.objectStore(STORE).put(mem);
      tx.oncomplete = function () { resolve(mem); };
      tx.onerror = function (e) { reject(e.target.error); };
    });
  }

  function remove(id) {
    return new Promise(function (resolve, reject) {
      if (!db) return reject(new Error("数据库未打开"));
      var tx = db.transaction(STORE, "readwrite");
      tx.objectStore(STORE).delete(id);
      tx.oncomplete = function () { resolve(); };
      tx.onerror = function (e) { reject(e.target.error); };
    });
  }

  function bulkPut(list) {
    return new Promise(function (resolve, reject) {
      if (!db) return reject(new Error("数据库未打开"));
      if (!list || !list.length) return resolve();
      var tx = db.transaction(STORE, "readwrite");
      var store = tx.objectStore(STORE);
      for (var i = 0; i < list.length; i++) store.put(list[i]);
      tx.oncomplete = function () { resolve(); };
      tx.onerror = function (e) { reject(e.target.error); };
    });
  }

  function loadCache() {
    return getAll().then(function (list) {
      cache = list || [];
      return cache;
    });
  }

  function convertLegacy(o, now) {
    var text = String(o.text || "").trim();
    if (!text) return null;
    return {
      id: o.id || ("m" + now + Math.random().toString(36).slice(2, 6)),
      title: text.slice(0, 15) || "记忆",
      content: text,
      category: "其他",
      status: "confirmed",
      tags: [],
      source: "legacy",
      pinned: !!o.pinned,
      createdAt: o.ts || now,
      updatedAt: o.ts || now
    };
  }

  function migrate() {
    if (localStorage.getItem(MIGRATED_KEY) === "1") return Promise.resolve(0);
    var raw = localStorage.getItem(OLD_KEY);
    if (!raw) {
      localStorage.setItem(MIGRATED_KEY, "1");
      return Promise.resolve(0);
    }
    var old;
    try { old = JSON.parse(raw); } catch (e) { old = []; }
    if (!Array.isArray(old) || !old.length) {
      localStorage.removeItem(OLD_KEY);
      localStorage.setItem(MIGRATED_KEY, "1");
      return Promise.resolve(0);
    }
    var now = Date.now();
    var converted = [];
    for (var i = 0; i < old.length; i++) {
      var c = convertLegacy(old[i], now);
      if (c) converted.push(c);
    }
    if (!converted.length) {
      localStorage.removeItem(OLD_KEY);
      localStorage.setItem(MIGRATED_KEY, "1");
      return Promise.resolve(0);
    }
    return bulkPut(converted).then(function () {
      localStorage.removeItem(OLD_KEY);
      localStorage.setItem(MIGRATED_KEY, "1");
      return converted.length;
    }).catch(function () {
      // 失败不标记完成，下次重试；put 按 id 幂等，不会产生重复
      return 0;
    });
  }

  function boot() {
    return open().then(migrate).then(loadCache);
  }

  return {
    boot: boot,
    getAll: getAll,
    put: put,
    remove: remove,
    bulkPut: bulkPut,
    loadCache: loadCache,
    getCache: function () { return cache; }
  };
})();
