import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import 'memory.dart';
import 'model.dart';
import 'store.dart';
import 'theme.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, this.onChanged});

  final VoidCallback? onChanged;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  String _pane = 'Root';

  late final TextEditingController _fMe;
  late final TextEditingController _fHe;
  late final TextEditingController _fSys;
  late final TextEditingController _fKey;
  late final TextEditingController _fBase;
  late final TextEditingController _memSearch;

  final TextEditingController _fTitle = TextEditingController();
  final TextEditingController _fContent = TextEditingController();
  final TextEditingController _fTags = TextEditingController();
  final TextEditingController _fSource = TextEditingController();

  String _fModel = 'deepseek-v4-pro';
  bool _fMeta = true;
  bool _fBubble = true;

  String _memFilter = '全部';
  String _memQuery = '';
  bool _memFormOpen = false;
  String? _editingId;
  String _fCategory = '其他';
  String _fStatus = 'confirmed';
  bool _fPinned = false;

  @override
  void initState() {
    super.initState();
    final s = AsterStore.i.set;
    _fMe = TextEditingController(text: s.me);
    _fHe = TextEditingController(text: s.he);
    _fSys = TextEditingController(text: s.sys);
    _fKey = TextEditingController(text: s.key);
    _fBase = TextEditingController(text: s.base);
    _fModel = s.model;
    _fMeta = s.showMeta;
    _fBubble = s.bubbleSplit;
    _memSearch = TextEditingController();
    _memSearch.addListener(() => setState(() => _memQuery = _memSearch.text));
  }

  @override
  void dispose() {
    _fMe.dispose();
    _fHe.dispose();
    _fSys.dispose();
    _fKey.dispose();
    _fBase.dispose();
    _memSearch.dispose();
    _fTitle.dispose();
    _fContent.dispose();
    _fTags.dispose();
    _fSource.dispose();
    super.dispose();
  }

  String get _meName {
    final n = AsterStore.i.set.me.trim();
    return n.isEmpty ? '你' : n;
  }

  String get _heName {
    final n = AsterStore.i.set.he.trim();
    return n.isEmpty ? '对方' : n;
  }

  void _refresh() {
    if (mounted) setState(() {});
    widget.onChanged?.call();
  }

  /* ---------------- 保存 ---------------- */

  Future<void> _saveAll() async {
    final s = AsterStore.i.set;
    s.me = _fMe.text.trim();
    s.he = _fHe.text.trim().isEmpty ? '对方' : _fHe.text.trim();
    s.sys = _fSys.text;
    s.key = _fKey.text.replaceAll(RegExp(r'[^\x21-\x7E]'), '');
    final b = _fBase.text.trim();
    s.base = b.isEmpty ? 'https://api.deepseek.com/v1' : b;
    s.model = _fModel;
    s.showMeta = _fMeta;
    s.bubbleSplit = _fBubble;
    await AsterStore.i.saveSet();
    FocusScope.of(context).unfocus();
    setState(() => _pane = 'Root');
    widget.onChanged?.call();
  }

  Future<void> _toggleMeta(bool v) async {
    AsterStore.i.set.showMeta = v;
    await AsterStore.i.saveSet();
    setState(() => _fMeta = v);
    widget.onChanged?.call();
  }

  Future<void> _toggleBubble(bool v) async {
    AsterStore.i.set.bubbleSplit = v;
    await AsterStore.i.saveSet();
    setState(() => _fBubble = v);
    widget.onChanged?.call();
  }

  Future<void> _clearHist() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: kBgA,
        title: const Text('清空聊天', style: TextStyle(fontSize: 16, color: kInk)),
        content: const Text('确定清空所有聊天记录吗？', style: TextStyle(fontSize: 14, color: kInk2)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消', style: TextStyle(color: kInk3)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('清空', style: TextStyle(color: kDanger)),
          ),
        ],
      ),
    );
    if (ok == true) {
      await AsterStore.i.clearHist();
      _refresh();
      if (mounted) asterToast(context, '已清空聊天记录');
    }
  }

  /* ---------------- 头像 ---------------- */

  Future<void> _pickAvatar(bool mine) async {
    try {
      final p = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 320,
        maxHeight: 320,
        imageQuality: 85,
      );
      if (p == null) return;
      final d = await getApplicationDocumentsDirectory();
      final avDir = Directory('${d.path}/aster/avatars');
      if (!await avDir.exists()) await avDir.create(recursive: true);
      // 每次换头像都用新文件名，避免 Flutter 的 FileImage 缓存旧图
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final dst = '${avDir.path}/${mine ? 'me' : 'he'}_$stamp.jpg';
      await File(p.path).copy(dst);
      final s = AsterStore.i.set;
      final old = mine ? s.avMe : s.avHe;
      if (mine) {
        s.avMe = dst;
      } else {
        s.avHe = dst;
      }
      await AsterStore.i.saveSet();
      if (old.isNotEmpty && old != dst) {
        try {
          await FileImage(File(old)).evict();
        } catch (_) {}
        try {
          await File(old).delete();
        } catch (_) {}
      }
      _refresh();
    } catch (_) {
      if (mounted) asterToast(context, '选图失败');
    }
  }

  Future<void> _clearAvatar(bool mine) async {
    final s = AsterStore.i.set;
    if (mine) {
      s.avMe = '';
    } else {
      s.avHe = '';
    }
    await AsterStore.i.saveSet();
    _refresh();
  }

  /* ---------------- 记忆库 ---------------- */

  List<Mem> get _filteredMem {
    final q = _memQuery.trim().toLowerCase();
    return AsterStore.i.mems.where((m) {
      if (_memFilter != '全部' && m.category != _memFilter) return false;
      if (q.isNotEmpty) {
        final hay = '${m.title} ${m.content} ${m.tags.join(' ')}'.toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  void _showMemForm(Mem? m) {
    _editingId = m?.id;
    _fTitle.text = m?.title ?? '';
    _fContent.text = m?.content ?? '';
    _fTags.text = (m?.tags ?? <String>[]).join(', ');
    _fSource.text = m?.source ?? '';
    _fCategory = (m != null && kCategories.contains(m.category))
        ? m.category
        : '其他';
    _fStatus = (m != null && m.status == 'pending') ? 'pending' : 'confirmed';
    _fPinned = m?.pinned ?? false;
    setState(() => _memFormOpen = true);
  }

  Future<void> _saveMemForm() async {
    final title = _fTitle.text.trim();
    final content = _fContent.text.trim();
    if (content.isEmpty && title.isEmpty) {
      asterToast(context, '内容不能为空');
      return;
    }
    final text = content.isEmpty ? title : content;
    final now = DateTime.now().millisecondsSinceEpoch;
    final st = AsterStore.i;
    Mem? existing;
    if (_editingId != null) {
      for (final m in st.mems) {
        if (m.id == _editingId) {
          existing = m;
          break;
        }
      }
    }
    final tags = _fTags.text
        .split(RegExp(r'[,，]'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (existing != null) {
      existing.title = title.isEmpty ? text.substring(0, text.length > 15 ? 15 : text.length) : title;
      existing.content = text;
      existing.category = _fCategory;
      existing.status = _fStatus;
      existing.tags = tags;
      existing.source = _fSource.text.trim().isEmpty
          ? (existing.source.isEmpty ? 'manual' : existing.source)
          : _fSource.text.trim();
      existing.pinned = _fPinned;
      existing.updatedAt = now;
    } else {
      st.mems.add(Mem(
        id: 'm$now${st.mems.length}',
        title: title.isEmpty ? (text.length > 15 ? text.substring(0, 15) : text) : title,
        content: text,
        category: _fCategory,
        status: _fStatus,
        tags: tags,
        source: _fSource.text.trim().isEmpty ? 'manual' : _fSource.text.trim(),
        pinned: _fPinned,
        createdAt: now,
        updatedAt: now,
      ));
    }
    await st.saveMems();
    if (!mounted) return;
    setState(() {
      _memFormOpen = false;
      _editingId = null;
      _pane = 'Mem';
    });
    widget.onChanged?.call();
    asterToast(context, '已保存');
  }

  Future<void> _confirmMem(Mem m) async {
    m.status = 'confirmed';
    m.updatedAt = DateTime.now().millisecondsSinceEpoch;
    await AsterStore.i.saveMems();
    _refresh();
  }

  Future<void> _togglePin(Mem m) async {
    m.pinned = !m.pinned;
    m.updatedAt = DateTime.now().millisecondsSinceEpoch;
    await AsterStore.i.saveMems();
    _refresh();
  }

  Future<void> _deleteMem(Mem m) async {
    AsterStore.i.mems.removeWhere((e) => e.id == m.id);
    await AsterStore.i.saveMems();
    _refresh();
  }

  Future<String> _exportDir() async {
    try {
      final ext = await getExternalStorageDirectory();
      if (ext != null) return ext.path;
    } catch (_) {}
    final d = await getApplicationDocumentsDirectory();
    return '${d.path}/aster';
  }

  Future<void> _exportMem() async {
    final list = AsterStore.i.mems;
    if (list.isEmpty) {
      asterToast(context, '没有可导出的记忆');
      return;
    }
    try {
      final dir = await _exportDir();
      final now = DateTime.now();
      String p(int n) => n < 10 ? '0$n' : '$n';
      final name =
          'aster-memories-${now.year}-${p(now.month)}-${p(now.day)}.json';
      final f = File('$dir/$name');
      await f.writeAsString(
          const JsonEncoder.withIndent('  ')
              .convert(list.map((e) => e.toJson()).toList()));
      if (mounted) asterToast(context, '已导出 ${list.length} 条 → ${f.path}');
    } catch (_) {
      if (mounted) asterToast(context, '导出失败');
    }
  }

  Future<void> _importMem() async {
    final ctrl = TextEditingController();
    try {
      final dir = await _exportDir();
      ctrl.text = dir;
    } catch (_) {}
    if (!mounted) return;
    final path = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: kBgA,
        title: const Text('导入记忆', style: TextStyle(fontSize: 16, color: kInk)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: const TextStyle(fontSize: 13, color: kInk),
          decoration: const InputDecoration(
            hintText: 'JSON 文件路径',
            hintStyle: TextStyle(color: kInk3),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消', style: TextStyle(color: kInk3)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: const Text('导入', style: TextStyle(color: kGold)),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (path == null || path.isEmpty) return;
    try {
      final raw = await File(path).readAsString();
      final data = jsonDecode(raw);
      List<dynamic> list;
      if (data is List) {
        list = data;
      } else if (data is Map && data['records'] is List) {
        list = data['records'] as List;
      } else if (data is Map && data['memories'] is List) {
        list = data['memories'] as List;
      } else {
        if (mounted) asterToast(context, '格式不对：没找到记忆数组');
        return;
      }
      final now = DateTime.now().millisecondsSinceEpoch;
      var added = 0;
      for (final item in list) {
        Mem? n;
        if (item is String) {
          n = Mem(
            id: 'm$now$added',
            title: item.length > 15 ? item.substring(0, 15) : item,
            content: item,
            createdAt: now,
            updatedAt: now,
            source: 'import',
          );
        } else if (item is Map) {
          final j = Map<String, dynamic>.from(item);
          final text = (j['content'] ?? j['text'] ?? j['body'] ?? j['value'] ?? '')
              .toString()
              .trim();
          if (text.isEmpty) continue;
          n = Mem(
            id: (j['id'] ?? 'm$now$added').toString(),
            title: (j['title'] ?? text.substring(0, text.length > 15 ? 15 : text.length))
                .toString(),
            content: text,
            category: kCategories.contains(j['category'])
                ? j['category'].toString()
                : '其他',
            status: j['status'] == 'pending' ? 'pending' : 'confirmed',
            tags: j['tags'] is List
                ? (j['tags'] as List).map((e) => e.toString()).toList()
                : <String>[],
            source: (j['source'] ?? 'import').toString(),
            pinned: j['pinned'] == true,
            createdAt: (j['createdAt'] is num)
                ? (j['createdAt'] as num).toInt()
                : now,
            updatedAt: (j['updatedAt'] is num)
                ? (j['updatedAt'] as num).toInt()
                : now,
          );
        }
        if (n != null) {
          AsterStore.i.mems.removeWhere((e) => e.id == n!.id);
          AsterStore.i.mems.add(n);
          added++;
        }
      }
      await AsterStore.i.saveMems();
      _refresh();
      if (mounted) asterToast(context, '已导入 $added 条');
    } catch (_) {
      if (mounted) asterToast(context, '导入失败');
    }
  }

  Future<void> _runExtract() async {
    final st = AsterStore.i;
    if (st.set.key.isEmpty) {
      asterToast(context, '请先在「模型与接口」里填 API Key');
      return;
    }
    if (st.hist.length < 2) {
      asterToast(context, '对话太少，再聊几句吧');
      return;
    }
    asterToast(context, '正在从最近对话提取…');
    final added = await extractMemories();
    if (!mounted) return;
    _refresh();
    asterToast(context, added > 0 ? '新增 $added 条记忆' : '没有发现新记忆');
  }

  /* ---------------- UI ---------------- */

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: Container(
        decoration: const BoxDecoration(gradient: kBgGradient),
        child: SafeArea(
          child: Column(
            children: [
              _header(),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 10, 24, 20),
                  child: _paneBody(),
                ),
              ),
              _bottomBar(),
            ],
          ),
        ),
      ),
    );
  }

  static const _titles = {
    'Root': '设置',
    'Me': '我的资料',
    'He': '角色',
    'Model': '模型与接口',
    'View': '显示',
    'Mem': '记忆库',
    'Voice': '语音',
  };

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 18, 24, 12),
      child: Row(
        children: [
          GestureDetector(
            onTap: () {
              if (_pane == 'Root') {
                Navigator.of(context).pop();
              } else {
                setState(() => _pane = 'Root');
              }
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                _pane == 'Root' ? '‹ 关闭' : '‹ 设置',
                style: const TextStyle(fontSize: 15, color: kInk2),
              ),
            ),
          ),
          const Expanded(
            child: SizedBox.shrink(),
          ),
          Text(
            _titles[_pane] ?? '设置',
            style: const TextStyle(
              fontFamily: 'serif',
              fontSize: 18,
              letterSpacing: 3.6,
              color: kInk,
            ),
          ),
          const Expanded(
            child: SizedBox.shrink(),
          ),
          const SizedBox(width: 36),
        ],
      ),
    );
  }

  Widget _bottomBar() {
    if (_pane == 'Voice' || _pane == 'Mem') return const SizedBox.shrink();
    if (_pane == 'Root') {
      return Padding(
        padding: EdgeInsets.fromLTRB(24, 12, 24, 18 + MediaQuery.of(context).padding.bottom * 0.2),
        child: Row(
          children: [
            TextButton(
              onPressed: _clearHist,
              child: const Text('清空聊天', style: TextStyle(fontSize: 13, color: kInk3)),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 12, 24, 18 + MediaQuery.of(context).padding.bottom * 0.2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          GestureDetector(
            onTap: _saveAll,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 11),
              decoration: BoxDecoration(
                color: kGlass2,
                border: Border.all(color: kGold),
                borderRadius: BorderRadius.circular(22),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x29A38A5C),
                    blurRadius: 16,
                    offset: Offset(0, 6),
                  ),
                ],
              ),
              child: const Text(
                '保存',
                style: TextStyle(fontSize: 15, letterSpacing: 1.8, color: kInk),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _paneBody() {
    switch (_pane) {
      case 'Me':
        return _paneMe();
      case 'He':
        return _paneHe();
      case 'Model':
        return _paneModel();
      case 'View':
        return _paneView();
      case 'Mem':
        return _paneMem();
      case 'Voice':
        return _paneVoice();
      default:
        return _paneRoot();
    }
  }

  Widget _grp(String t) {
    return Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 8, left: 2, right: 2),
      child: Text(
        t,
        style: const TextStyle(
          fontSize: 10,
          letterSpacing: 2.6,
          color: kGold,
        ),
      ),
    );
  }

  Widget _item(String label, String value, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 2),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: kLine)),
        ),
        child: Row(
          children: [
            Text(label, style: const TextStyle(fontSize: 15, color: kInk)),
            const Spacer(),
            Flexible(
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: kInk3),
              ),
            ),
            const SizedBox(width: 6),
            const Text(
              '›',
              style: TextStyle(fontFamily: 'serif', fontSize: 18, color: kGold, height: 1),
            ),
          ],
        ),
      ),
    );
  }

  Widget _paneRoot() {
    final memCount = AsterStore.i.mems.length;
    final modelLabel = _fModel == 'deepseek-flash'
        ? 'DeepSeek Flash'
        : 'DeepSeek V4 Pro';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _grp('人物'),
        _item('我的资料', _meName, () => setState(() => _pane = 'Me')),
        _item('角色', _heName, () => setState(() => _pane = 'He')),
        _grp('对话'),
        _item('模型与接口', modelLabel, () => setState(() => _pane = 'Model')),
        _item(
          '显示',
          '模型与 Token：${AsterStore.i.set.showMeta ? '开' : '关'}',
          () => setState(() => _pane = 'View'),
        ),
        _item('记忆库', memCount > 0 ? '$memCount 条' : '无',
            () => setState(() => _pane = 'Mem')),
        _grp('扩展'),
        _item('语音', '未开放', () => setState(() => _pane = 'Voice')),
      ],
    );
  }

  Widget _field(String label, Widget child) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 11, letterSpacing: 1.8, color: kInk2),
          ),
          const SizedBox(height: 7),
          child,
        ],
      ),
    );
  }

  Widget _input(
    TextEditingController c, {
    String? hint,
    bool obscure = false,
    int maxLines = 1,
    TextInputType? kb,
  }) {
    return TextField(
      controller: c,
      obscureText: obscure,
      maxLines: maxLines,
      keyboardType: kb,
      style: const TextStyle(fontSize: 15, color: kInk),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: kInk3),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 8),
        enabledBorder: const UnderlineInputBorder(
          borderSide: BorderSide(color: kLine),
        ),
        focusedBorder: const UnderlineInputBorder(
          borderSide: BorderSide(color: kGold),
        ),
      ),
    );
  }

  Widget _avatarRow(bool mine) {
    final s = AsterStore.i.set;
    final path = mine ? s.avMe : s.avHe;
    final name = mine ? _meName : _heName;
    final hasImg = path.isNotEmpty && File(path).existsSync();
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: kGlass,
            border: Border.all(color: kLineHi),
            image: hasImg
                ? DecorationImage(
                    image: FileImage(File(path)), fit: BoxFit.cover)
                : null,
          ),
          child: hasImg
              ? null
              : Text(
                  name.substring(0, 1),
                  style: const TextStyle(
                    fontFamily: 'serif',
                    fontSize: 15,
                    color: kInk2,
                  ),
                ),
        ),
        const SizedBox(width: 10),
        _miniBtn('选择图片', () => _pickAvatar(mine)),
        const SizedBox(width: 8),
        _miniBtn('清除', () => _clearAvatar(mine), ghost: true),
      ],
    );
  }

  Widget _miniBtn(String label, VoidCallback fn, {bool ghost = false, bool danger = false}) {
    return GestureDetector(
      onTap: fn,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: ghost ? Colors.transparent : kGlass,
          border: Border.all(
            color: ghost ? Colors.transparent : kLineHi,
          ),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            color: danger ? kDanger : (ghost ? kInk3 : kInk),
          ),
        ),
      ),
    );
  }

  Widget _paneMe() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _field('你的显示名', _input(_fMe, hint: '你')),
        _field('你的头像', _avatarRow(true)),
      ],
    );
  }

  Widget _paneHe() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _field('角色的显示名', _input(_fHe, hint: '对方')),
        _field('角色的头像', _avatarRow(false)),
        _field(
          '角色设定',
          _input(_fSys, hint: '写一点 TA 的性格和说话方式…', maxLines: 6, kb: TextInputType.multiline),
        ),
      ],
    );
  }

  Widget _paneModel() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _field(
          '模型',
          Container(
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: kLine)),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                isExpanded: true,
                value: _fModel == 'deepseek-flash'
                    ? 'deepseek-flash'
                    : 'deepseek-v4-pro',
                icon: const Icon(Icons.expand_more, color: kInk3),
                dropdownColor: kBgA,
                style: const TextStyle(fontSize: 15, color: kInk),
                items: const [
                  DropdownMenuItem(
                    value: 'deepseek-v4-pro',
                    child: Text('DeepSeek V4 Pro'),
                  ),
                  DropdownMenuItem(
                    value: 'deepseek-flash',
                    child: Text('DeepSeek Flash'),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _fModel = v);
                },
              ),
            ),
          ),
        ),
        _field('API Key', _input(_fKey, hint: 'sk-…', obscure: true)),
        _field('接口地址', _input(_fBase, hint: 'https://api.deepseek.com/v1')),
      ],
    );
  }

  Widget _switchRow(String label, bool value, ValueChanged<bool> onChanged) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 11, letterSpacing: 1.8, color: kInk2),
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeColor: kGold,
          ),
        ],
      ),
    );
  }

  Widget _paneView() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _switchRow('一句一气泡', _fBubble, _toggleBubble),
        _switchRow('气泡下显示模型与 Token', _fMeta, _toggleMeta),
      ],
    );
  }

  Widget _paneVoice() {
    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        color: kGlass,
        border: Border.all(color: kLineHi),
        borderRadius: BorderRadius.circular(14),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('语音功能还没有加入。', style: TextStyle(fontSize: 13, height: 1.8, color: kInk2)),
          Text('以后这里会放语音服务的配置和地址。', style: TextStyle(fontSize: 13, height: 1.8, color: kInk2)),
        ],
      ),
    );
  }

  Widget _paneMem() {
    if (_memFormOpen) return _memForm();
    final all = AsterStore.i.mems;
    var confirmed = 0;
    var pending = 0;
    for (final m in all) {
      if (m.status == 'pending') {
        pending++;
      } else {
        confirmed++;
      }
    }
    final list = _filteredMem
      ..sort((a, b) {
        final pa = a.pinned ? 1 : 0;
        final pb = b.pinned ? 1 : 0;
        if (pa != pb) return pb - pa;
        return b.updatedAt - a.updatedAt;
      });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _memSearch,
          style: const TextStyle(fontSize: 14, color: kInk),
          decoration: const InputDecoration(
            hintText: '搜索记忆…',
            hintStyle: TextStyle(color: kInk3),
            isDense: true,
            contentPadding: EdgeInsets.symmetric(vertical: 9),
            enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: kLine)),
            focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: kGold)),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          '共 ${all.length} 条 · 已确认 $confirmed · 待确认 $pending',
          style: const TextStyle(fontSize: 11, letterSpacing: 0.6, color: kInk3),
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final cat in ['全部', ...kCategories])
                Padding(
                  padding: const EdgeInsets.only(right: 7),
                  child: GestureDetector(
                    onTap: () => setState(() => _memFilter = cat),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
                      decoration: BoxDecoration(
                        color: _memFilter == cat ? kGlass2 : kGlass,
                        border: Border.all(
                          color: _memFilter == cat ? kGold : kLine,
                        ),
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: Text(
                        cat,
                        style: TextStyle(
                          fontSize: 12,
                          color: _memFilter == cat ? kInk : kInk2,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (list.isEmpty)
          Container(
            margin: const EdgeInsets.only(top: 6),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: kGlass,
              border: Border.all(color: kLineHi),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              all.isNotEmpty ? '没有匹配的记忆' : '还没有记忆。聊得多了，会自动记下关于你的事。',
              style: const TextStyle(fontSize: 13, height: 1.7, color: kInk3),
            ),
          )
        else
          for (final m in list) _memCard(m),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(child: _miniBtn('新建', () => _showMemForm(null))),
            const SizedBox(width: 8),
            Expanded(child: _miniBtn('提取', _runExtract)),
            const SizedBox(width: 8),
            Expanded(child: _miniBtn('导出', _exportMem)),
            const SizedBox(width: 8),
            Expanded(child: _miniBtn('导入', _importMem)),
          ],
        ),
      ],
    );
  }

  Widget _memCard(Mem m) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: BoxDecoration(
        color: kGlass,
        border: Border.all(color: m.pinned ? kGold : kLineHi),
        borderRadius: BorderRadius.circular(14),
        boxShadow: kShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  m.title.isEmpty ? '记忆' : m.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: kInk,
                  ),
                ),
              ),
              if (m.pinned)
                _flag('固定', kAccent, const Color(0x1F47606E)),
              const SizedBox(width: 6),
              m.status == 'pending'
                  ? _flag('待确认', const Color(0xFF8B6D3F), const Color(0x24A38A5C))
                  : _flag('已确认', kGold, const Color(0x24A38A5C)),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            m.content,
            style: const TextStyle(fontSize: 13.5, height: 1.6, color: kInk2),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 5,
            runSpacing: 5,
            children: [
              _tag(m.category),
              for (final t in m.tags) _tag('#$t'),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (m.status == 'pending')
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: _miniBtn('确认', () => _confirmMem(m)),
                ),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: _miniBtn(m.pinned ? '取消固定' : '固定', () => _togglePin(m)),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: _miniBtn('编辑', () => _showMemForm(m)),
              ),
              _miniBtn('删除', () => _deleteMem(m), danger: true),
            ],
          ),
        ],
      ),
    );
  }

  Widget _flag(String text, Color color, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 10, letterSpacing: 0.8, color: color),
      ),
    );
  }

  Widget _tag(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0x0F2B3C46),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Text(text, style: const TextStyle(fontSize: 10, color: kInk3)),
    );
  }

  Widget _memForm() {
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      decoration: BoxDecoration(
        color: kGlass,
        border: Border.all(color: kLineHi),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _field('标题', _input(_fTitle, hint: '简短标题')),
          _field(
            '内容',
            _input(_fContent, hint: '记忆内容', maxLines: 3, kb: TextInputType.multiline),
          ),
          _field(
            '分类',
            DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                isExpanded: true,
                value: _fCategory,
                dropdownColor: kBgA,
                style: const TextStyle(fontSize: 15, color: kInk),
                items: [
                  for (final c in kCategories)
                    DropdownMenuItem(value: c, child: Text(c)),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _fCategory = v);
                },
              ),
            ),
          ),
          _field(
            '状态',
            DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                isExpanded: true,
                value: _fStatus,
                dropdownColor: kBgA,
                style: const TextStyle(fontSize: 15, color: kInk),
                items: const [
                  DropdownMenuItem(value: 'confirmed', child: Text('已确认')),
                  DropdownMenuItem(value: 'pending', child: Text('待确认')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _fStatus = v);
                },
              ),
            ),
          ),
          _field('标签（逗号分隔）', _input(_fTags, hint: '比如：工作, 爱好')),
          _field('来源 / 备注（可选）', _input(_fSource, hint: '比如：手动记录的设定')),
          Row(
            children: [
              const Expanded(
                child: Text(
                  '固定',
                  style: TextStyle(fontSize: 11, letterSpacing: 1.8, color: kInk2),
                ),
              ),
              Switch(
                value: _fPinned,
                onChanged: (v) => setState(() => _fPinned = v),
                activeColor: kGold,
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: _miniBtn(
                    '取消',
                    () => setState(() {
                      _memFormOpen = false;
                      _editingId = null;
                    }),
                    ghost: true,
                  ),
                ),
                _miniBtn('保存', _saveMemForm),
              ],
            ),
          ),
        ],
      ),
    );
  }
}