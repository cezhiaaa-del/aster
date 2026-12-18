(function () {
  var SET = AsterStore.SET;
  var HIST = AsterStore.HIST;
  var MEM = AsterStore.MEM;
  var SUM = AsterStore.SUM;

  var $ = function (id) { return document.getElementById(id); };
  var cl = $("cl"), ta = $("ta"), sendBtn = $("send");
  var settings = $("settings");
  var msgMenu = $("msgMenu");
  var busy = false;
  var longTimer = null, longStart = null, toastTimer = null;
  var extractCount = 0;
  var summarizing = false;
  var MAX_RECENT = 20;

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
    for (var i = 0; i < HIST.length; i++) {
      var r = row(HIST[i]);
      r.el.dataset.index = String(i);
      cl.appendChild(r.el);
    }
    cl.scrollTop = cl.scrollHeight;
  }

  function appendMsg(m) {
    var em = cl.querySelector(".empty");
    if (em) em.remove();
    var r = row(m);
    r.el.dataset.index = String(HIST.length - 1);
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
    var mem = memoryBlock();
    var parts = [];
    if (s) parts.push(s);
    parts.push(id);
    if (mem) parts.push(mem);
    return parts.join("\n\n");
  }

  function memoryBlock() {
    if (!MEM.length) return "";
    var pinned = [], rest = [];
    for (var i = 0; i < MEM.length; i++) {
      (MEM[i].pinned ? pinned : rest).push(MEM[i]);
    }
    var ordered = pinned.concat(rest);
    var lines = [], total = 0;
    for (var j = 0; j < ordered.length && lines.length < 25; j++) {
      var t = String(ordered[j].text || "").trim();
      if (!t) continue;
      if (total + t.length > 1500) break;
      lines.push("- " + t);
      total += t.length;
    }
    if (!lines.length) return "";
    return "关于对方，你长期记得这些（自然地在合适时体现，不要机械复述）：\n" + lines.join("\n");
  }

  function maybeExtract() {
    extractCount++;
    if (extractCount < 4) return;
    extractCount = 0;
    extractMemories();
  }

  function extractMemories(cb) {
    if (!SET.key) return;
    var recent = HIST.slice(-8).map(function (m) {
      return (m.role === "user" ? meName() : heName()) + "：" + m.content;
    }).join("\n");
    if (!recent.trim()) { if (cb) cb(0); return; }
    var prompt = "你是记忆提炼助手。阅读对话，提取「对方（用户）」值得长期记住的信息：名字/身份/职业、喜好厌恶习惯、重要事件计划约定、对 AI 的要求等。只记长期有效的事实，忽略寒暄客套和一次性话题。没有则返回 []。严格只输出 JSON 数组（字符串项，最多 5 项，每项不超过 30 字），不要输出任何多余文字。\n\n对话：\n" + recent;
    AsterApi.chat([
      { role: "system", content: "你只输出 JSON 数组，不要解释。" },
      { role: "user", content: prompt }
    ]).then(function (res) {
      var arr = parseMemArray(res.text);
      var added = 0;
      for (var i = 0; i < arr.length; i++) {
        var t = String(arr[i] == null ? "" : arr[i]).trim().slice(0, 60);
        if (!t || dupMem(t)) continue;
        MEM.push({ id: "m" + Date.now() + Math.random().toString(36).slice(2, 6), text: t, ts: Date.now(), pinned: false });
        added++;
      }
      if (added) { AsterStore.saveMem(); drawMem(); }
      if (cb) cb(added);
    }).catch(function () { if (cb) cb(0); });
  }

  function parseMemArray(text) {
    try {
      var j = JSON.parse(text);
      if (Array.isArray(j)) return j;
    } catch (e) {}
    var m = String(text).match(/\[[\s\S]*\]/);
    if (m) {
      try {
        var j2 = JSON.parse(m[0]);
        if (Array.isArray(j2)) return j2;
      } catch (e2) {}
    }
    return [];
  }

  function dupMem(t) {
    function norm(x) { return String(x || "").replace(/[\s，。,.!！?？、；;：:]/g, "").toLowerCase(); }
    var n = norm(t);
    if (!n) return true;
    for (var i = 0; i < MEM.length; i++) {
      if (norm(MEM[i].text) === n) return true;
    }
    return false;
  }

  function drawMem() {
    var list = $("memList");
    var cnt = $("memCount");
    if (cnt) cnt.textContent = String(MEM.length);
    if (!list) return;
    list.innerHTML = "";
    if (!MEM.length) {
      var e = document.createElement("div");
      e.className = "memempty";
      e.textContent = "还没有记忆。聊得多了，这里会自动记下关于你的事。";
      list.appendChild(e);
      return;
    }
    var ordered = MEM.slice().sort(function (a, b) {
      return (b.pinned ? 1 : 0) - (a.pinned ? 1 : 0);
    });
    for (var i = 0; i < ordered.length; i++) list.appendChild(memRow(ordered[i]));
  }

  function memRow(m) {
    var d = document.createElement("div");
    d.className = "memitem";
    var t = document.createElement("div");
    t.className = "memtext";
    t.textContent = m.text;
    d.appendChild(t);
    var pin = document.createElement("button");
    pin.className = "mini pin" + (m.pinned ? " on" : "");
    pin.textContent = m.pinned ? "已固定" : "固定";
    pin.addEventListener("click", function () {
      m.pinned = !m.pinned;
      AsterStore.saveMem();
      drawMem();
    });
    var del = document.createElement("button");
    del.className = "mini ghost2";
    del.textContent = "删除";
    del.addEventListener("click", function () {
      var idx = MEM.indexOf(m);
      if (idx >= 0) MEM.splice(idx, 1);
      AsterStore.saveMem();
      drawMem();
    });
    d.appendChild(pin);
    d.appendChild(del);
    return d;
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

    requestAI();
  }

  function buildMessages() {
    var sysContent = sysPrompt();
    var earlyCount = HIST.length - MAX_RECENT;
    if (earlyCount > 0) {
      sysContent += "\n\n（更早对话的摘要，供参考）：\n" + summaryText(earlyCount);
    }
    var arr = [{ role: "system", content: sysContent }];
    for (var i = Math.max(0, earlyCount); i < HIST.length; i++) {
      arr.push({ role: HIST[i].role, content: HIST[i].content });
    }
    return arr;
  }

  function summaryText(earlyCount) {
    var parts = [];
    if (SUM.text) parts.push(SUM.text);
    var start = Math.max(SUM.upto || 0, earlyCount - 20);
    for (var i = start; i < earlyCount; i++) {
      var c = String(HIST[i].content || "").replace(/\s+/g, " ").slice(0, 40);
      if (c) parts.push((HIST[i].role === "user" ? meName() : heName()) + "：" + c);
    }
    return parts.join("\n") || "（暂无）";
  }

  function maybeSummarize() {
    if (summarizing) return;
    var earlyCount = HIST.length - MAX_RECENT;
    if (earlyCount <= 0 || (SUM.upto || 0) >= earlyCount) return;
    summarizing = true;
    var start = SUM.upto || 0;
    var newPart = HIST.slice(start, earlyCount).map(function (m) {
      return (m.role === "user" ? meName() : heName()) + "：" + m.content;
    }).join("\n");
    if (!newPart.trim()) return;
    var prompt = "你已有旧摘要：\n" + (SUM.text || "（无）") + "\n\n结合下面的新对话，输出更新后的完整中文摘要（保留事实、约定、关键信息，省略寒暄，120 字以内）：\n\n" + newPart;
    AsterApi.chat([
      { role: "system", content: "你是对话摘要助手，只输出摘要正文。" },
      { role: "user", content: prompt }
    ]).then(function (res) {
      summarizing = false;
      var t = String(res.text || "").trim().slice(0, 500);
      if (!t) return;
      SUM.text = t;
      SUM.upto = earlyCount;
      AsterStore.saveSum();
    }).catch(function () { summarizing = false; });
  }

  function requestAI() {
    busy = true;
    syncSend();

    var m = { role: "assistant", content: "", ts: Date.now() };
    var sr = appendMsg(m);
    sr.el.id = "streamRow";
    sr.bubble.innerHTML = "<span class=\"typing\"><b></b><b></b><b></b></span>";

    var msgs = buildMessages();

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
      maybeExtract();
      maybeSummarize();
    }).catch(fail);
  }

  /* 长按消息菜单 */
  function openMenu(index, x, y) {
    var m = HIST[index];
    var isLastAssistant = index === HIST.length - 1 && m.role === "assistant" && !m.err;
    msgMenu.innerHTML = "";
    menuBtn("复制", function () { copyText(m.content); });
    if (isLastAssistant) menuBtn("重新生成", function () { regenerate(); });
    menuBtn("删除", function () { removeMsg(index); }, true);
    msgMenu.classList.remove("hidden");
    var mw = msgMenu.offsetWidth, mh = msgMenu.offsetHeight;
    var left = Math.max(8, Math.min(x - mw / 2, window.innerWidth - mw - 8));
    var top = y - mh - 10;
    if (top < 8) top = y + 12;
    msgMenu.style.left = left + "px";
    msgMenu.style.top = top + "px";
  }
  function menuBtn(label, fn, danger) {
    var b = document.createElement("button");
    b.textContent = label;
    if (danger) b.className = "danger";
    b.addEventListener("click", function () { closeMenu(); fn(); });
    msgMenu.appendChild(b);
  }
  function closeMenu() { msgMenu.classList.add("hidden"); }
  function copyText(text) {
    if (navigator.clipboard && navigator.clipboard.writeText) {
      navigator.clipboard.writeText(text).then(function () { toast("已复制"); })
        .catch(function () { copyFallback(text); });
    } else {
      copyFallback(text);
    }
  }
  function copyFallback(text) {
    var t2 = document.createElement("textarea");
    t2.value = text;
    t2.setAttribute("readonly", "");
    t2.style.position = "fixed";
    t2.style.left = "-9999px";
    document.body.appendChild(t2);
    t2.select();
    try { document.execCommand("copy"); toast("已复制"); } catch (e) { toast("复制失败"); }
    document.body.removeChild(t2);
  }
  function toast(text) {
    var t = document.getElementById("toast");
    if (!t) {
      t = document.createElement("div");
      t.id = "toast";
      document.body.appendChild(t);
    }
    t.textContent = text;
    t.classList.add("show");
    if (toastTimer) clearTimeout(toastTimer);
    toastTimer = setTimeout(function () { t.classList.remove("show"); }, 1400);
  }
  function removeMsg(index) {
    HIST.splice(index, 1);
    AsterStore.saveHist();
    draw();
  }
  function regenerate() {
    if (busy) return;
    while (HIST.length && HIST[HIST.length - 1].role === "assistant") HIST.pop();
    AsterStore.saveHist();
    draw();
    requestAI();
  }
  function cancelLong() {
    if (longTimer) { clearTimeout(longTimer); longTimer = null; }
  }
  cl.addEventListener("pointerdown", function (e) {
    var t = e.target;
    var rowEl = t && t.closest ? t.closest(".row") : null;
    if (!rowEl || rowEl.id === "streamRow") return;
    var idx = parseInt(rowEl.getAttribute("data-index"), 10);
    if (isNaN(idx) || !HIST[idx]) return;
    longStart = { x: e.clientX, y: e.clientY };
    longTimer = setTimeout(function () {
      longTimer = null;
      openMenu(idx, longStart.x, longStart.y);
    }, 480);
  });
  window.addEventListener("pointermove", function (e) {
    if (!longTimer || !longStart) return;
    var dx = e.clientX - longStart.x, dy = e.clientY - longStart.y;
    if (dx * dx + dy * dy > 144) cancelLong();
  });
  window.addEventListener("pointerup", cancelLong);
  window.addEventListener("pointercancel", cancelLong);
  document.addEventListener("pointerdown", function (e) {
    if (msgMenu.classList.contains("hidden")) return;
    if (!msgMenu.contains(e.target)) closeMenu();
  });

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
    $("sumMem").textContent = MEM.length ? MEM.length + " 条" : "无";
  }

  var PANE_TITLE = { Root: "设置", Me: "我的资料", He: "角色", Model: "模型与接口", View: "显示", Mem: "记忆库", Voice: "语音" };
  var curPane = "Root";

  function showPane(name) {
    curPane = name;
    ["Root", "Me", "He", "Model", "View", "Mem", "Voice"].forEach(function (n) {
      $("pane" + n).classList.toggle("hidden", n !== name);
    });
    $("setTitle").textContent = PANE_TITLE[name] || "设置";
    $("backSet").textContent = name === "Root" ? "‹ 关闭" : "‹ 设置";
    $("saveSet").classList.toggle("hidden", name === "Root" || name === "Voice" || name === "Mem");
    $("clearHist").classList.toggle("hidden", name !== "Root");
    $("setBar").classList.toggle("hidden", name === "Voice" || name === "Mem");
    refreshSums();
    if (name === "Mem") drawMem();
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

  $("addMem").addEventListener("click", function () {
    var inp = $("fMem");
    var t = inp.value.trim();
    if (!t) return;
    if (dupMem(t)) { toast("已经有类似的记忆了"); return; }
    MEM.push({ id: "m" + Date.now() + Math.random().toString(36).slice(2, 6), text: t.slice(0, 60), ts: Date.now(), pinned: false });
    AsterStore.saveMem();
    inp.value = "";
    drawMem();
    refreshSums();
    toast("已添加记忆");
  });
  $("extractMem").addEventListener("click", function () {
    if (!SET.key) { toast("请先在「模型与接口」里填 API Key"); return; }
    if (busy) { toast("正在回复中，稍后再试"); return; }
    if (HIST.length < 2) { toast("对话太少，再聊几句吧"); return; }
    toast("正在从最近对话提取…");
    extractMemories(function (added) {
      toast(added > 0 ? "新增 " + added + " 条记忆" : "没有发现新记忆");
    });
  });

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
      }, 300);
    }, 550);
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
