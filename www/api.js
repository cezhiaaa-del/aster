var AsterApi = (function () {
  function conf() {
    var SET = AsterStore.SET;
    return {
      base: String(SET.base || "https://api.deepseek.com/v1").replace(/[^\x21-\x7E]/g, "").replace(/\/+$/, ""),
      key: String(SET.key || "").replace(/[^\x21-\x7E]/g, ""),
      model: SET.model || "deepseek-v4-pro"
    };
  }

  function httpError(r) {
    return r.text().then(function (t) {
      var msg = t;
      try { msg = (JSON.parse(t).error || {}).message || t; } catch (e) {}
      throw new Error("HTTP " + r.status + "：" + msg);
    });
  }

  function readAll(r, stream, onDelta) {
    var c = r && r.choices && r.choices[0];
    var text = (c && c.message && c.message.content) || "";
    if (!text) throw new Error("返回内容为空");
    if (onDelta) onDelta(text);
    return { text: text, usage: r.usage || null, model: r.model || stream.model };
  }

  function streamChat(messages, opts) {
    opts = opts || {};
    var onDelta = opts.onDelta;
    var s = conf();
    return fetch(s.base + "/chat/completions", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "Authorization": "Bearer " + s.key
      },
      body: JSON.stringify({
        model: s.model,
        messages: messages,
        stream: true,
        stream_options: { include_usage: true }
      }),
      signal: opts.signal
    }).then(function (r) {
      if (!r.ok) return httpError(r);
      var ct = (r.headers.get("content-type") || "").toLowerCase();
      if (ct.indexOf("text/event-stream") < 0 || !r.body || !r.body.getReader) {
        return r.json().then(function (j) { return readAll(j, s, onDelta); });
      }
      var reader = r.body.getReader();
      var dec = new TextDecoder("utf-8");
      var buf = "";
      var text = "";
      var usage = null;
      var model = s.model;
      function handle(line) {
        if (!line || line.slice(0, 5) !== "data:") return;
        var payload = line.slice(5).trim();
        if (!payload || payload === "[DONE]") return;
        var j;
        try { j = JSON.parse(payload); } catch (e) { return; }
        if (j.usage) usage = j.usage;
        if (j.model) model = j.model;
        var c = j.choices && j.choices[0];
        var d = c && (c.delta || c.message);
        var piece = d && typeof d.content === "string" ? d.content : "";
        if (piece) {
          text += piece;
          if (onDelta) onDelta(piece, text);
        }
      }
      function finish() {
        if (!text) throw new Error("返回内容为空");
        return { text: text, usage: usage, model: model };
      }
      function pump() {
        return reader.read().then(function (res) {
          if (res.done) {
            buf += dec.decode();
            buf.split(/\r?\n/).forEach(handle);
            return finish();
          }
          buf += dec.decode(res.value, { stream: true });
          var nl;
          while ((nl = buf.indexOf("\n")) >= 0) {
            var line = buf.slice(0, nl);
            buf = buf.slice(nl + 1);
            handle(line);
          }
          return pump();
        });
      }
      return pump();
    });
  }

  function chat(messages) {
    var s = conf();
    return fetch(s.base + "/chat/completions", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "Authorization": "Bearer " + s.key
      },
      body: JSON.stringify({
        model: s.model,
        messages: messages,
        stream: false
      })
    }).then(function (r) {
      if (!r.ok) return httpError(r);
      return r.json();
    }).then(function (j) {
      var c = j && j.choices && j.choices[0];
      var text = c && c.message && c.message.content;
      if (!text) throw new Error("返回内容为空");
      return { text: text, usage: j.usage || null, model: j.model || s.model };
    });
  }

  return { chat: chat, stream: streamChat };
})();