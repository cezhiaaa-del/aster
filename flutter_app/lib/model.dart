class Msg {
  String role;
  String content;
  int ts;
  String? model;
  Map<String, dynamic>? usage;
  bool err;

  Msg({
    required this.role,
    required this.content,
    required this.ts,
    this.model,
    this.usage,
    this.err = false,
  });

  Map<String, dynamic> toJson() => {
        'role': role,
        'content': content,
        'ts': ts,
        if (model != null) 'model': model,
        if (usage != null) 'usage': usage,
        if (err) 'err': true,
      };

  static Msg fromJson(Map<String, dynamic> j) => Msg(
        role: (j['role'] ?? 'assistant').toString(),
        content: (j['content'] ?? '').toString(),
        ts: (j['ts'] is num) ? (j['ts'] as num).toInt() : 0,
        model: j['model']?.toString(),
        usage: j['usage'] is Map
            ? Map<String, dynamic>.from(j['usage'] as Map)
            : null,
        err: j['err'] == true,
      );
}

class Mem {
  String id;
  String title;
  String content;
  String category;
  String status; // confirmed | pending
  List<String> tags;
  String source;
  bool pinned;
  int createdAt;
  int updatedAt;

  Mem({
    required this.id,
    required this.title,
    required this.content,
    this.category = '其他',
    this.status = 'confirmed',
    List<String>? tags,
    this.source = 'manual',
    this.pinned = false,
    required this.createdAt,
    required this.updatedAt,
  }) : tags = tags ?? <String>[];

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'content': content,
        'category': category,
        'status': status,
        'tags': tags,
        'source': source,
        'pinned': pinned,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
      };

  static Mem fromJson(Map<String, dynamic> j) => Mem(
        id: (j['id'] ?? '').toString(),
        title: (j['title'] ?? '').toString(),
        content: (j['content'] ?? '').toString(),
        category: (j['category'] ?? '其他').toString(),
        status: (j['status'] ?? 'confirmed').toString(),
        tags: (j['tags'] is List)
            ? (j['tags'] as List).map((e) => e.toString()).toList()
            : <String>[],
        source: (j['source'] ?? 'manual').toString(),
        pinned: j['pinned'] == true,
        createdAt: (j['createdAt'] is num) ? (j['createdAt'] as num).toInt() : 0,
        updatedAt: (j['updatedAt'] is num) ? (j['updatedAt'] as num).toInt() : 0,
      );
}

String _cleanAscii(String v) => v.replaceAll(RegExp(r'[^\x21-\x7E]'), '');

class AsterSettings {
  String me = '';
  String he = '对方';
  String avMe = '';
  String avHe = '';
  bool showMeta = true;
  bool bubbleSplit = true;
  String sys = '你说话温和、简洁，带一点旧书页般的安静气质。';
  String key = '';
  String model = 'deepseek-v4-pro';
  String base = 'https://api.deepseek.com/v1';

  Map<String, dynamic> toJson() => {
        'me': me,
        'he': he,
        'avMe': avMe,
        'avHe': avHe,
        'showMeta': showMeta,
        'bubbleSplit': bubbleSplit,
        'sys': sys,
        'key': key,
        'model': model,
        'base': base,
      };

  static AsterSettings fromJson(Map<String, dynamic> j) {
    final o = AsterSettings();
    o.me = (j['me'] ?? '').toString();
    o.he = (j['he'] ?? '对方').toString();
    o.avMe = (j['avMe'] ?? '').toString();
    o.avHe = (j['avHe'] ?? '').toString();
    o.showMeta = j['showMeta'] != false;
    o.bubbleSplit = j['bubbleSplit'] != false;
    o.sys = (j['sys'] ?? o.sys).toString();
    o.key = _cleanAscii((j['key'] ?? '').toString());
    o.model = (j['model'] ?? 'deepseek-v4-pro').toString();
    final b = (j['base'] ?? '').toString().trim();
    o.base = b.isEmpty ? 'https://api.deepseek.com/v1' : b;
    return o;
  }
}
