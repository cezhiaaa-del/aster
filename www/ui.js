(function () {
  var SET = AsterStore.SET;
  var HIST = AsterStore.HIST;

  var $ = function (id) { return document.getElementById(id); };
  var cl = $("cl"), ta = $("ta"), sendBtn = $("send");
  var settings = $("settings");
  var busy = false;

  function meName() { return (SET.me || "").trim() || "你"; }
  function heName() { return (SET.he || "").trim() || "对方"; }

  function avatarEl(role) {
    var url = role === "user" ? SET.avMe : SET.avHe;
    var nm = role === "user" ? meName() : heName();
    var a = document.createElement("div");
    a.className = "av";
    if (url) {
      a.style.backgroundImage = "url(\"" + url + "\")";
    } else {
      a.textContent = nm.slice(0, 1);
    }
    return a;
  }

  function fmtTime(ts) {
    if (!ts) return "";
    var d = new Date(ts);
    function p(n) { return (n < 10 ? "0" : "") + n; }
    return d.getFullYear() + "年" + (d.getMonth() + 1) + "月" + d.getDate() + "日 " +
      p(d.getHours()) + ":" + p(d.getMinutes());
  }

  function row(m) {
    var isUser = m.role === "user";
    var d = document.createElement("div");
    d.className = "row " + (isUser ? "u" : "a");
    var msg = document.createElement("div");
    msg.className = "msg";

    msg.appendChild(avatarEl(isUser ? "user" : "assistant"));

    var nm = document.createElement("div");
    nm.className = "nm";
    nm.textContent = isUser ? meName() : heName();
    msg.appendChild(nm);

    var tm = document.createElement("div");
    tm.className = "tm";
    tm.textContent = fmtTime(m.ts);
    if (tm.textContent) msg.appendChild(tm);

    var b = document.createElement("div");
    b.className = "bubble" + (m.err ? " err" : "");
    b.textContent = m.content;
    msg.appendChild(b);

    if (!isUser && m.usage && SET.showMeta !== false) {
      var meta = document.createElement("div");
      meta.className = "meta";
      var parts = [];
      if (m.model) parts.push(m.model);
      var u = m.usage;
      if (u.prompt_tokens != null) parts.push("输入 " + u.prompt_tokens);
      if (u.completion_tokens != null) parts.push("输出 " + u.completion_tokens);
      if (u.total_tokens != null) parts.push("共 " + u.total_tokens + " tokens");
      meta.textContent = parts.join(" · ");
      msg.appendChild(meta);
    }

    d.appendChild(msg);
    return { el: d, bubble: b };
  }

  function showEmpty() {
    cl.innerHTML = "";
    var e = document.createElement("div");
    e.className = "empty";
    var line = document.createElement("i");
    e.appendChild(line);
    e.appendChild(document.createTextNode("还没有开始说话"));
    cl.appendChild(e);
  }

  function draw() {
    if (!HIST.length) { showEmpty(); return; }
    cl.innerHTML = "";
    for (var i = 0; i < HIST.length; i++) cl.appendChild(row(HIST[i]).el);
    cl.scrollTop = cl.scrollHeight;
  }

  function appendMsg(m) {
    var em = cl.querySelector(".empty");
    if (em) em.remove();
    var r = row(m);
    cl.appendChild(r.el);
    cl.scrollTop = cl.scrollHeight;
    return r;
  }

  function typingRow() {
    var d = document.createElement("div");
    d.className = "row a";
    d.id = "typingRow";
    var msg = document.createElement("div");
    msg.className = "msg";
    msg.appendChild(avatarEl("assistant"));
    var nm = document.createElement("div");
    nm.className = "nm";
    nm.textContent = heName();
    var b = document.createElement("div");
    b.className = "bubble";
    var span = document.createElement("span");
    span.className = "typing";
    span.innerHTML = "<b></b><b></b><b></b>";
    b.appendChild(span);
    msg.appendChild(nm);
    msg.appendChild(b);
    d.appendChild(msg);
    return d;
  }

  function sysPrompt() {
    var s = (SET.sys || "").trim();
    var id = "你叫" + heName() + "，对方叫" + meName() + "。";
    return (s ? s + "\n\n" : "") + id;
  }

  function syncSend() {
    sendBtn.disabled = busy || !ta.value.trim();
  }

  function grow() {
    ta.style.height = "auto";
    ta.style.height = Math.min(ta.scrollHeight, 112) + "px";
    syncSend();
  }

  function send() {
    var t = ta.value.trim();
    if (!t || busy) return;
    ta.value = "";
    ta.focus();
    grow();

    busy = true;
    HIST.push({ role: "user", content: t, ts: Date.now() });
    AsterStore.saveHist();
    appendMsg(HIST[HIST.length - 1]);
    syncSend();

    var m = { role: "assistant", content: "", ts: Date.now() };
    var sr = appendMsg(m);
    sr.bubble.innerHTML = "<span class=\"typing\"><b></b><b></b><b></b></span>";

    var msgs = [{ role: "system", content: sysPrompt() }].concat(HIST.map(function (x) {
      return { role: x.role, content: x.content };
    }));

    var started = false;
    function onDelta(piece, full) {
      if (!started) { started = true; sr.bubble.innerHTML = ""; }
      m.content = full;
      sr.bubble.textContent = full;
      if (cl.scrollHeight - cl.scrollTop - cl.clientHeight < 140) cl.scrollTop = cl.scrollHeight;
    }

    function fail(err) {
      if (sr.el.parentNode) sr.el.remove();
      busy = false;
      var em = { role: "assistant", content: "（没能连上：" + (err && err.message ? err.message : String(err)) + "）", err: true, ts: Date.now() };
      HIST.push(em);
      AsterStore.saveHist();
      appendMsg(em);
      syncSend();
    }

    AsterApi.stream(msgs, { onDelta: onDelta }).then(function (res) {
      if (sr.el.parentNode) sr.el.remove();
      busy = false;
      m.content = res.text;
      if (res.model) m.model = res.model;
      if (res.usage) m.usage = res.usage;
      HIST.push(m);
      AsterStore.saveHist();
      appendMsg(m);
      syncSend();
    }).catch(fail);
  }

  sendBtn.addEventListener("pointerdown", function (e) { e.preventDefault(); });
  sendBtn.addEventListener("click", send);
  ta.addEventListener("input", grow);
  function fitViewport() {
    var h = (window.visualViewport && window.visualViewport.height) || window.innerHeight;
    document.documentElement.style.height = h + "px";
    document.body.style.height = h + "px";
    window.scrollTo(0, 0);
    document.documentElement.scrollTop = 0;
    document.body.scrollTop = 0;
  }
  if (window.visualViewport) {
    window.visualViewport.addEventListener("resize", fitViewport);
    window.visualViewport.addEventListener("scroll", fitViewport);
  }
  window.addEventListener("resize", fitViewport);
  window.addEventListener("orientationchange", function () { setTimeout(fitViewport, 250); });
  ta.addEventListener("focus", function () {
    setTimeout(function () { fitViewport(); cl.scrollTop = cl.scrollHeight; }, 300);
    setTimeout(function () { fitViewport(); cl.scrollTop = cl.scrollHeight; }, 700);
  });
  ta.addEventListener("keydown", function (e) {
    if (e.key === "Enter" && !e.shiftKey) {
      e.preventDefault();
      send();
    }
  });

  /* 设置 */
  function showPv(el, url, name) {
    el.innerHTML = "";
    if (url) {
      var img = document.createElement("img");
      img.src = url;
      el.appendChild(img);
    } else {
      el.textContent = (name || "").trim().slice(0, 1) || "·";
    }
  }

  function pickAvatar(cb) {
    var Cap = window.Capacitor;
    if (Cap && Cap.Plugins && Cap.Plugins.Camera) {
      Cap.Plugins.Camera.getPhoto({
        quality: 85,
        width: 320,
        height: 320,
        correctOrientation: true,
        allowEditing: false,
        resultType: "dataUrl",
        source: "Photos"
      }).then(function (p) {
        if (p && p.dataUrl) cb(p.dataUrl);
      }).catch(function (e) {
        var m = String((e && e.message) || e || "");
        if (!/cancel/i.test(m)) pickAvatarWeb(cb);
      });
      return;
    }
    pickAvatarWeb(cb);
  }

  function pickAvatarWeb(cb) {
    var inp = $("avFile");
    inp.value = "";
    inp.onchange = function () {
      var f = inp.files && inp.files[0];
      if (!f) return;
      var objUrl = URL.createObjectURL(f);
      var img = new Image();
      img.onload = function () {
        var c = document.createElement("canvas");
        var s = Math.min(img.width, img.height);
        c.width = 160; c.height = 160;
        c.getContext("2d").drawImage(img, (img.width - s) / 2, (img.height - s) / 2, s, s, 0, 0, 160, 160);
        URL.revokeObjectURL(objUrl);
        cb(c.toDataURL("image/jpeg", 0.86));
      };
      img.onerror = function () { URL.revokeObjectURL(objUrl); };
      img.src = objUrl;
    };
    inp.click();
  }

  function refreshPv() {
    showPv($("pvMe"), SET.avMe, meName());
    showPv($("pvHe"), SET.avHe, heName());
  }

  function refreshSums() {
    $("sumMe").textContent = meName();
    $("sumHe").textContent = heName();
    var sel = $("fModel");
    var opt = sel.options[sel.selectedIndex];
    $("sumModel").textContent = opt ? opt.text : "";
    $("sumView").textContent = "模型与 Token：" + (SET.showMeta !== false ? "开" : "关");
  }

  var PANE_TITLE = { Root: "设置", Me: "我的资料", He: "角色", Model: "模型与接口", View: "显示", Voice: "语音" };
  var curPane = "Root";

  function showPane(name) {
    curPane = name;
    ["Root", "Me", "He", "Model", "View", "Voice"].forEach(function (n) {
      $("pane" + n).classList.toggle("hidden", n !== name);
    });
    $("setTitle").textContent = PANE_TITLE[name] || "设置";
    $("backSet").textContent = name === "Root" ? "‹ 关闭" : "‹ 设置";
    $("saveSet").classList.toggle("hidden", name === "Root" || name === "Voice");
    $("clearHist").classList.toggle("hidden", name !== "Root");
    $("setBar").classList.toggle("hidden", name === "Voice");
    refreshSums();
    $("setBody").scrollTop = 0;
  }

  function openSettings() {
    $("fMe").value = SET.me || "";
    $("fHe").value = SET.he || "";
    $("fSys").value = SET.sys || "";
    $("fKey").value = SET.key || "";
    $("fBase").value = SET.base || "";
    $("fModel").value = SET.model || "deepseek-v4-pro";
    $("fMeta").checked = SET.showMeta !== false;
    refreshPv();
    showPane("Root");
    settings.classList.remove("hidden");
  }
  function closeSettings() {
    if (document.activeElement && document.activeElement.blur) document.activeElement.blur();
    settings.classList.add("hidden");
  }

  $("gear").addEventListener("click", openSettings);
  $("backSet").addEventListener("click", function () {
    if (curPane === "Root") closeSettings();
    else showPane("Root");
  });
  Array.prototype.forEach.call(document.querySelectorAll(".item"), function (b) {
    b.addEventListener("click", function () { showPane(b.getAttribute("data-go")); });
  });
  $("saveSet").addEventListener("click", function () {
    SET.me = $("fMe").value.trim();
    SET.he = $("fHe").value.trim() || "对方";
    SET.sys = $("fSys").value;
    SET.key = $("fKey").value.replace(/[^\x21-\x7E]/g, "");
    SET.base = $("fBase").value.trim() || "https://api.deepseek.com/v1";
    SET.model = $("fModel").value;
    AsterStore.saveSet();
    if (document.activeElement && document.activeElement.blur) document.activeElement.blur();
    refreshPv();
    showPane("Root");
    draw();
  });
  $("fMeta").addEventListener("change", function () {
    SET.showMeta = this.checked;
    AsterStore.saveSet();
    draw();
    refreshSums();
  });

  $("clearHist").addEventListener("click", function () {
    if (!window.confirm("确定清空所有聊天记录吗？")) return;
    AsterStore.clearHist();
    draw();
  });

  $("pickMe").addEventListener("click", function () {
    pickAvatar(function (url) { SET.avMe = url; AsterStore.saveSet(); refreshPv(); draw(); });
  });
  $("pickHe").addEventListener("click", function () {
    pickAvatar(function (url) { SET.avHe = url; AsterStore.saveSet(); refreshPv(); draw(); });
  });
  $("delMe").addEventListener("click", function () { SET.avMe = ""; AsterStore.saveSet(); refreshPv(); draw(); });
  $("delHe").addEventListener("click", function () { SET.avHe = ""; AsterStore.saveSet(); refreshPv(); draw(); });

  fitViewport();
  /* 开屏动画 */
  var splash = document.getElementById("splash");
  var CapSplash = window.Capacitor && window.Capacitor.Plugins && window.Capacitor.Plugins.SplashScreen;
  if (CapSplash) {
    try {
      var sh = CapSplash.hide();
      if (sh && sh.catch) sh.catch(function () {});
    } catch (e) {}
  }
  if (splash) {
    splash.classList.add("go");
    setTimeout(function () {
      splash.classList.add("out");
      setTimeout(function () {
        if (splash.parentNode) splash.parentNode.removeChild(splash);
      }, 520);
    }, 1800);
  }
  /* 启动 */
  if (!SET.key && location.search.indexOf("demo") < 0) setTimeout(openSettings, 300);
  if (location.search.indexOf("demo") >= 0 && !HIST.length) {
    var base = new Date(2026, 11, 18, 20, 12).getTime();
    var demoUsage = function (p, c) { return { prompt_tokens: p, completion_tokens: c, total_tokens: p + c }; };
    HIST.push({ role: "assistant", content: "晚上好。今天过得怎么样？", ts: base, model: "deepseek-v4-pro", usage: demoUsage(312, 24) });
    HIST.push({ role: "user", content: "还行，有点累。", ts: base + 60000 });
    HIST.push({ role: "assistant", content: "那就早点休息，别太勉强自己。", ts: base + 120000, model: "deepseek-v4-pro", usage: demoUsage(346, 16) });
    HIST.push({ role: "user", content: "嗯，你也是。", ts: base + 240000 });
    HIST.push({ role: "assistant", content: "我会的。需要我的时候说一声就行。", ts: base + 300000, model: "deepseek-v4-pro", usage: demoUsage(372, 20) });
    settings.classList.add("hidden");
    draw();
  }
  draw();
  grow();
})();
