var AsterApi = (function () {
  function chat(messages) {
    var SET = AsterStore.SET;
    var base = String(SET.base || "https://api.deepseek.com/v1").replace(/[^\x21-\x7E]/g, "").replace(/\/+$/, "");
    var key = String(SET.key || "").replace(/[^\x21-\x7E]/g, "");
    return fetch(base + "/chat/completions", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "Authorization": "Bearer " + key
      },
      body: JSON.stringify({
        model: SET.model || "deepseek-v4-pro",
        messages: messages,
        stream: false
      })
    }).then(function (r) {
      if (!r.ok) {
        return r.text().then(function (t) {
          var msg = t;
          try { msg = (JSON.parse(t).error || {}).message || t; } catch (e) {}
          throw new Error("HTTP " + r.status + "：" + msg);
        });
      }
      return r.json();
    }).then(function (j) {
      var c = j && j.choices && j.choices[0];
      var text = c && c.message && c.message.content;
      if (!text) throw new Error("返回内容为空");
      return { text: text, usage: j.usage || null, model: j.model || SET.model };
    });
  }
  return { chat: chat };
})();