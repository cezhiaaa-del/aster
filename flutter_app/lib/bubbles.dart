/// 把一条回复切成多个气泡：先按换行分块，再按句末标点切句；代码块不拆
List<String> splitBubbles(String t) {
  var src = t.replaceAll('\r', '').trim();
  if (src.isEmpty) return <String>[];

  final blocks = <String>[];
  const ph = '\u0001C';
  const sep = '\u0001';

  src = src.replaceAllMapped(RegExp(r'```[\s\S]*?```'), (m) {
    blocks.add(m.group(0)!);
    return '\n$ph${blocks.length - 1}$sep\n';
  });
  final lastOpen = src.lastIndexOf('```');
  if (lastOpen >= 0) {
    final tail = src.substring(lastOpen);
    blocks.add(tail);
    src = '${src.substring(0, lastOpen)}\n$ph${blocks.length - 1}$sep\n';
  }
  src = src.replaceAllMapped(RegExp(r'`[^`\n]+`'), (m) {
    blocks.add(m.group(0)!);
    return '$ph${blocks.length - 1}$sep';
  });
  src = src.replaceAllMapped(RegExp(r'\*\*[^*\n]+\*\*'), (m) {
    blocks.add(m.group(0)!);
    return '$ph${blocks.length - 1}$sep';
  });

  String restore(String x) => x.replaceAllMapped(
        RegExp(r'\u0001C(\d+)\u0001'),
        (m) => blocks[int.parse(m.group(1)!)] ?? '',
      );
  bool hasPh(String x) => RegExp(r'\u0001C\d+\u0001').hasMatch(x);
  bool isPh(String x) => RegExp(r'^\s*\u0001C\d+\u0001\s*$').hasMatch(x);

  var out = <String>[];
  for (var block in src.split(RegExp(r'\n+'))) {
    block = block.trim();
    if (block.isEmpty) continue;
    if (isPh(block)) {
      out.add(block);
      continue;
    }
    final ms = RegExp(r'[^。！？!?…~～；;]+[。！？!?…~～；;]*')
        .allMatches(block)
        .map((m) => m.group(0)!.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (ms.isEmpty) {
      out.add(block);
    } else {
      out.addAll(ms);
    }
  }

  final out2 = <String>[];
  for (final seg in out) {
    if (hasPh(seg)) {
      out2.add(seg);
      continue;
    }
    if (seg.length <= 28) {
      out2.add(seg);
      continue;
    }
    final parts = RegExp(r'[^，,]+[，,]?')
        .allMatches(seg)
        .map((m) => m.group(0)!)
        .toList();
    final use = parts.isEmpty ? <String>[seg] : parts;
    var buf = '';
    for (final pt in use) {
      if (buf.isNotEmpty && (buf + pt).length > 36) {
        out2.add(buf);
        buf = pt;
      } else {
        buf += pt;
      }
    }
    if (buf.isNotEmpty) out2.add(buf);
  }

  var res = <String>[];
  for (final seg in out2) {
    if (isPh(seg)) {
      res.add(seg);
      continue;
    }
    final bare = seg.replaceAll(RegExp(r'[\s，,。！？!?…~～；;、]'), '');
    if (res.isNotEmpty && bare.length <= 2 && !hasPh(res.last)) {
      res[res.length - 1] = res[res.length - 1] + seg;
    } else {
      res.add(seg);
    }
  }

  if (res.length > 6) {
    final tailRes = <String>[];
    for (var ri = 6; ri < res.length; ri++) {
      if (isPh(res[ri])) {
        tailRes.add(res[ri]);
      } else {
        res[5] = '${res[5]}\n${res[ri]}';
      }
    }
    res = res.sublist(0, 6) + tailRes;
  }

  return res.map(restore).toList();
}