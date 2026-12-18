var AsterStore = (function () {
  var K_SET = "aster.set";
  var K_HIST = "aster.hist";
  var DEF = {
    me: "",
    he: "对方",
    avMe: "",
    avHe: "",
    showMeta: true,
    sys: "你说话温和、简洁，带一点旧书页般的安静气质。",
    key: "",
    model: "deepseek-v4-pro",
    base: "https://api.deepseek.com/v1"
  };

  function readSet() {
    try {
      var s = JSON.parse(localStorage.getItem(K_SET) || "{}");
      var o = Object.assign({}, DEF, s || {});
      o.key = String(o.key || "").replace(/[^\x21-\x7E]/g, "");
      o.base = String(o.base || "").trim() || DEF.base;
      return o;
    } catch (e) {
      return Object.assign({}, DEF);
    }
  }
  function readHist() {
    try {
      var h = JSON.parse(localStorage.getItem(K_HIST) || "[]");
      return Array.isArray(h) ? h : [];
    } catch (e) {
      return [];
    }
  }

  var SET = readSet();
  var HIST = readHist();

  function saveSet() {
    try { localStorage.setItem(K_SET, JSON.stringify(SET)); } catch (e) {}
  }
  function saveHist() {
    try { localStorage.setItem(K_HIST, JSON.stringify(HIST)); } catch (e) {}
  }
  function clearHist() {
    HIST.length = 0;
    saveHist();
  }

  return { SET: SET, HIST: HIST, saveSet: saveSet, saveHist: saveHist, clearHist: clearHist };
})();
