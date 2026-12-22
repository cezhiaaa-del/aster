import 'dart:convert';
import 'dart:io';

import 'model.dart';

class ApiResult {
  final String text;
  final String? model;
  final Map<String, dynamic>? usage;
  ApiResult(this.text, this.model, this.usage);
}

class AsterApi {
  static String _base(AsterSettings s) {
    final b = s.base.trim();
    if (b.isEmpty) return 'https://api.deepseek.com/v1';
    return b.replaceAll(RegExp(r'/+$'), '');
  }

  static String _errBody(String body) {
    try {
      final j = jsonDecode(body);
      if (j is Map) {
        final e = j['error'];
        if (e is Map && e['message'] != null) return e['message'].toString();
      }
    } catch (_) {}
    return body;
  }

  static ApiResult _parseAll(dynamic j, String fallbackModel) {
    var text = '';
    final choices = j is Map ? j['choices'] : null;
    if (choices is List && choices.isNotEmpty) {
      final first = choices[0];
      if (first is Map) {
        final m = first['message'];
        if (m is Map && m['content'] != null) text = m['content'].toString();
      }
    }
    if (text.isEmpty) throw Exception('返回内容为空');
    String? model = fallbackModel;
    if (j is Map && j['model'] != null) model = j['model'].toString();
    Map<String, dynamic>? usage;
    if (j is Map && j['usage'] is Map) {
      usage = Map<String, dynamic>.from(j['usage'] as Map);
    }
    return ApiResult(text, model, usage);
  }

  static Future<ApiResult> chat(
      AsterSettings s, List<Map<String, String>> messages) async {
    final client = HttpClient();
    try {
      final req = await client.postUrl(Uri.parse('${_base(s)}/chat/completions'));
      req.headers.set('Content-Type', 'application/json');
      req.headers.set('Authorization', 'Bearer ${s.key}');
      req.add(utf8.encode(jsonEncode({
        'model': s.model,
        'messages': messages,
        'stream': false,
      })));
      final res = await req.close();
      final body = await res.transform(utf8.decoder).join();
      if (res.statusCode != 200) {
        throw Exception('HTTP ${res.statusCode}：${_errBody(body)}');
      }
      return _parseAll(jsonDecode(body), s.model);
    } finally {
      client.close(force: true);
    }
  }

  static Future<ApiResult> stream(
    AsterSettings s,
    List<Map<String, String>> messages,
    void Function(String piece, String full) onDelta,
  ) async {
    final client = HttpClient();
    try {
      final req = await client.postUrl(Uri.parse('${_base(s)}/chat/completions'));
      req.headers.set('Content-Type', 'application/json');
      req.headers.set('Authorization', 'Bearer ${s.key}');
      req.headers.set('Accept', 'text/event-stream');
      req.add(utf8.encode(jsonEncode({
        'model': s.model,
        'messages': messages,
        'stream': true,
        'stream_options': {'include_usage': true},
      })));
      final res = await req.close();
      if (res.statusCode != 200) {
        final body = await res.transform(utf8.decoder).join();
        throw Exception('HTTP ${res.statusCode}：${_errBody(body)}');
      }

      final ct = (res.headers.contentType?.mimeType ?? '').toLowerCase();
      if (!ct.contains('text/event-stream')) {
        final body = await res.transform(utf8.decoder).join();
        final r = _parseAll(jsonDecode(body), s.model);
        onDelta(r.text, r.text);
        return r;
      }

      var text = '';
      String? model = s.model;
      Map<String, dynamic>? usage;
      final pending = StringBuffer();

      void handle(String line) {
        if (!line.startsWith('data:')) return;
        final payload = line.substring(5).trim();
        if (payload.isEmpty || payload == '[DONE]') return;
        dynamic j;
        try {
          j = jsonDecode(payload);
        } catch (_) {
          return;
        }
        if (j is! Map) return;
        if (j['usage'] is Map) {
          usage = Map<String, dynamic>.from(j['usage'] as Map);
        }
        if (j['model'] != null) model = j['model'].toString();
        final choices = j['choices'];
        if (choices is List && choices.isNotEmpty) {
          final c0 = choices[0];
          if (c0 is Map) {
            final d = c0['delta'] ?? c0['message'];
            if (d is Map && d['content'] is String) {
              final piece = d['content'] as String;
              if (piece.isNotEmpty) {
                text += piece;
                onDelta(piece, text);
              }
            }
          }
        }
      }

      await for (final chunk in res.transform(utf8.decoder)) {
        pending.write(chunk);
        var buf = pending.toString();
        var idx = buf.indexOf('\n');
        while (idx >= 0) {
          final line = buf.substring(0, idx);
          buf = buf.substring(idx + 1);
          handle(line);
          idx = buf.indexOf('\n');
        }
        pending.clear();
        pending.write(buf);
      }
      final tail = pending.toString();
      if (tail.trim().isNotEmpty) {
        for (final line in tail.split('\n')) {
          handle(line);
        }
      }
      if (text.isEmpty) throw Exception('返回内容为空');
      return ApiResult(text, model, usage);
    } finally {
      client.close(force: true);
    }
  }
}