import 'dart:convert';
import 'dart:math';

import 'api.dart';
import 'model.dart';
import 'store.dart';

const kMaxRecent = 20;
const kCategories = [
  '人物档案',
  '世界观',
  '个人偏好',
  '事件时间线',
  '重要决策',
  '项目资料',
  '临时记忆',
  '其他'
];

Set<String> _bigrams(String text) {
  final s = text.replaceAll(RegExp(r'\s+'), '');
  final out = <String>{};
  for (var i = 0; i + 1 < s.length; i++) {
    out.add(s.substring(i, i + 2));
  }
  return out;
}

String memoryBlock(String lastText) {
  final list = AsterStore.i.mems;
  if (list.isEmpty) return '';
  final bg = _bigrams(lastText);
  final scored = <MapEntry<Mem, int>>[];
  for (final m in list) {
    var sc = 0;
    if (m.pinned) sc += 120;
    if (m.status == 'confirmed') sc += 60;
    final hay = '${m.title} ${m.content} ${m.tags.join(' ')}';
    for (final k in bg) {
      if (hay.contains(k)) sc += 8;
    }
    scored.add(MapEntry(m, sc));
  }
  scored.sort((a, b) => b.value - a.value);
  final lines = <String>[];
  var total = 0;
  for (final e in scored) {
    final t = (e.key.content.isNotEmpty ? e.key.content : e.key.title).trim();
    if (t.isEmpty) continue;
    final line = '- $t';
    if (total + line.length > 1500) break;
    lines.add(line);
    total += line.length;
  }
  if (lines.isEmpty) return '';
  return '关于对方，你长期记得这些（自然地在合适时体现，不要机械复述）：\n${lines.join('\n')}';
}

String _normMem(String x) =>
    x.replaceAll(RegExp(r'[\s，。,.!！?？、；;：:]'), '').toLowerCase();

bool dupMem(String t) {
  final n = _normMem(t);
  if (n.isEmpty) return true;
  for (final m in AsterStore.i.mems) {
    if (_normMem(m.content.isNotEmpty ? m.content : m.title) == n) return true;
  }
  return false;
}

List<String> parseMemArray(String text) {
  try {
    final j = jsonDecode(text);
    if (j is List) return j.map((e) => e.toString()).toList();
  } catch (_) {}
  final m = RegExp(r'\[[\s\S]*\]').firstMatch(text);
  if (m != null) {
    try {
      final j = jsonDecode(m.group(0)!);
      if (j is List) return j.map((e) => e.toString()).toList();
    } catch (_) {}
  }
  return <String>[];
}

String _displayName(Msg m) {
  final st = AsterStore.i.set;
  if (m.role == 'user') {
    final n = st.me.trim();
    return n.isEmpty ? '你' : n;
  }
  final n = st.he.trim();
  return n.isEmpty ? '对方' : n;
}

Future<int> extractMemories() async {
  final st = AsterStore.i;
  if (st.set.key.isEmpty || st.hist.length < 2) return 0;
  final tail = st.hist.length > 8
      ? st.hist.sublist(st.hist.length - 8)
      : st.hist;
  final recent = tail.map((m) => '${_displayName(m)}：${m.content}').join('\n');
  if (recent.trim().isEmpty) return 0;
  const prompt =
      '你是记忆提炼助手。阅读对话，提取「对方（用户）」值得长期记住的信息：名字/身份/职业、喜好厌恶习惯、重要事件计划约定、对 AI 的要求等。只记长期有效的事实，忽略寒暄客套和一次性话题。没有则返回 []。严格只输出 JSON 数组（字符串项，最多 5 项，每项不超过 30 字），不要输出任何多余文字。\n\n对话：\n';
  try {
    final res = await AsterApi.chat(st.set, [
      {'role': 'system', 'content': '你只输出 JSON 数组，不要解释。'},
      {'role': 'user', 'content': prompt + recent},
    ]);
    final arr = parseMemArray(res.text);
    final now = DateTime.now().millisecondsSinceEpoch;
    final rnd = Random();
    var added = 0;
    for (final raw in arr) {
      final t = raw.trim();
      if (t.isEmpty || dupMem(t)) continue;
      final cut = t.length > 200 ? t.substring(0, 200) : t;
      st.mems.add(Mem(
        id: 'm$now${rnd.nextInt(9000) + 1000}',
        title: cut.length > 15 ? cut.substring(0, 15) : cut,
        content: cut,
        category: '其他',
        status: 'pending',
        source: 'ai',
        createdAt: now,
        updatedAt: now,
      ));
      added++;
      if (added >= 5) break;
    }
    if (added > 0) await st.saveMems();
    return added;
  } catch (_) {
    return 0;
  }
}

Future<void> maybeSummarize() async {
  final st = AsterStore.i;
  final earlyCount = st.hist.length - kMaxRecent;
  if (earlyCount <= 0 || st.sumUpto >= earlyCount) return;
  final start = st.sumUpto < 0 ? 0 : st.sumUpto;
  final part = st.hist
      .sublist(start, earlyCount)
      .map((m) => '${_displayName(m)}：${m.content}')
      .join('\n');
  if (part.trim().isEmpty) return;
  final prompt =
      '你已有旧摘要：\n${st.sumText.isEmpty ? '（无）' : st.sumText}\n\n结合下面的新对话，输出更新后的完整中文摘要（保留事实、约定、关键信息，省略寒暄，120 字以内）：\n\n$part';
  try {
    final res = await AsterApi.chat(st.set, [
      {'role': 'system', 'content': '你是对话摘要助手，只输出摘要正文。'},
      {'role': 'user', 'content': prompt},
    ]);
    final t = res.text.trim();
    if (t.isEmpty) return;
    st.sumText = t.length > 500 ? t.substring(0, 500) : t;
    st.sumUpto = earlyCount;
    await st.saveSum();
  } catch (_) {}
}