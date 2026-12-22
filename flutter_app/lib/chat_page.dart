import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'bubbles.dart';
import 'memory.dart';
import 'model.dart';
import 'settings_page.dart';
import 'store.dart';
import 'theme.dart';

class ChatPage extends StatefulWidget {
  const ChatPage({super.key});

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final TextEditingController _ta = TextEditingController();
  final ScrollController _sc = ScrollController();
  bool _busy = false;
  bool _streaming = false;
  String _streamText = '';
  int _extractCount = 0;
  bool _summarizing = false;
  bool _extracting = false;
  bool _booting = true;

  @override
  void initState() {
    super.initState();
    _ta.addListener(() => setState(() {}));
    _boot();
  }

  Future<void> _boot() async {
    await AsterStore.i.boot();
    if (!mounted) return;
    setState(() => _booting = false);
    if (AsterStore.i.set.key.isEmpty) {
      Future.delayed(const Duration(milliseconds: 400), () {
        if (mounted) _openSettings();
      });
    }
  }

  @override
  void dispose() {
    _ta.dispose();
    _sc.dispose();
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

  String _fmtTime(int ts) {
    if (ts <= 0) return '';
    final d = DateTime.fromMillisecondsSinceEpoch(ts);
    String p(int n) => n < 10 ? '0$n' : '$n';
    return '${d.year}年${d.month}月${d.day}日 ${p(d.hour)}:${p(d.minute)}';
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_sc.hasClients) return;
      _sc.jumpTo(_sc.position.maxScrollExtent);
    });
  }

  void _autoScroll() {
    if (!_sc.hasClients) return;
    final max = _sc.position.maxScrollExtent;
    if (max - _sc.position.pixels < 140) {
      _sc.jumpTo(max);
    }
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const SettingsPage()),
    );
    if (!mounted) return;
    setState(() {});
  }

  String get _lastUserText {
    final h = AsterStore.i.hist;
    for (var i = h.length - 1; i >= 0; i--) {
      if (h[i].role == 'user') return h[i].content;
    }
    return '';
  }

  String _sysPrompt(String lastText) {
    final st = AsterStore.i.set;
    final s = st.sys.trim();
    final id = '你叫$_heName，对方叫$_meName。';
    final mem = memoryBlock(lastText);
    final parts = <String>[];
    if (s.isNotEmpty) parts.add(s);
    parts.add(id);
    if (mem.isNotEmpty) parts.add(mem);
    return parts.join('\n\n');
  }

  String _summaryText(int earlyCount) {
    final st = AsterStore.i;
    final parts = <String>[];
    if (st.sumText.isNotEmpty) parts.add(st.sumText);
    final start = math.max(st.sumUpto, earlyCount - 20);
    for (var i = start; i < earlyCount; i++) {
      final c = st.hist[i].content.replaceAll(RegExp(r'\s+'), ' ');
      final clipped = c.length > 40 ? c.substring(0, 40) : c;
      if (clipped.isNotEmpty) {
        parts.add('${st.hist[i].role == 'user' ? _meName : _heName}：$clipped');
      }
    }
    return parts.isEmpty ? '（暂无）' : parts.join('\n');
  }

  List<Map<String, String>> _buildMessages() {
    final st = AsterStore.i;
    var sysContent = _sysPrompt(_lastUserText);
    final earlyCount = st.hist.length - kMaxRecent;
    if (earlyCount > 0) {
      sysContent += '\n\n（更早对话的摘要，供参考）：\n${_summaryText(earlyCount)}';
    }
    final arr = <Map<String, String>>[
      {'role': 'system', 'content': sysContent},
    ];
    for (var i = earlyCount > 0 ? earlyCount : 0; i < st.hist.length; i++) {
      arr.add({'role': st.hist[i].role, 'content': st.hist[i].content});
    }
    return arr;
  }

  Future<void> _send() async {
    final t = _ta.text.trim();
    if (t.isEmpty || _busy) return;
    _ta.clear();
    final st = AsterStore.i;
    st.hist.add(Msg(
      role: 'user',
      content: t,
      ts: DateTime.now().millisecondsSinceEpoch,
    ));
    await st.saveHist();
    if (!mounted) return;
    setState(() {});
    _scrollToBottom();
    _requestAI();
  }

  Future<void> _requestAI() async {
    if (_busy) return;
    final st = AsterStore.i;
    setState(() {
      _busy = true;
      _streaming = true;
      _streamText = '';
    });
    final msgs = _buildMessages();
    try {
      final res = await AsterApi.stream(st.set, msgs, (piece, full) {
        if (!mounted) return;
        setState(() => _streamText = full);
        _autoScroll();
      });
      st.hist.add(Msg(
        role: 'assistant',
        content: res.text,
        ts: DateTime.now().millisecondsSinceEpoch,
        model: res.model,
        usage: res.usage,
      ));
      await st.saveHist();
      if (!mounted) return;
      setState(() {
        _busy = false;
        _streaming = false;
        _streamText = '';
      });
      _scrollToBottom();
      _maybeExtract();
      _maybeSummarize();
    } catch (e) {
      final m = Msg(
        role: 'assistant',
        content: '（没能连上：${_errText(e)}）',
        ts: DateTime.now().millisecondsSinceEpoch,
        err: true,
      );
      st.hist.add(m);
      await st.saveHist();
      if (!mounted) return;
      setState(() {
        _busy = false;
        _streaming = false;
        _streamText = '';
      });
      _scrollToBottom();
    }
  }

  String _errText(Object e) {
    final s = e.toString();
    if (s.startsWith('Exception: ')) return s.substring(11);
    return s;
  }

  Future<void> _maybeExtract() async {
    _extractCount++;
    if (_extractCount < 4 || _extracting) return;
    _extractCount = 0;
    _extracting = true;
    try {
      final added = await extractMemories();
      if (added > 0 && mounted) {
        setState(() {});
      }
    } finally {
      _extracting = false;
    }
  }

  Future<void> _maybeSummarize() async {
    if (_summarizing) return;
    _summarizing = true;
    try {
      await maybeSummarize();
    } finally {
      _summarizing = false;
    }
  }

  void _regenerate() {
    if (_busy) return;
    final st = AsterStore.i;
    while (st.hist.isNotEmpty && st.hist.last.role == 'assistant') {
      st.hist.removeLast();
    }
    st.saveHist();
    setState(() {});
    _requestAI();
  }

  void _copyMsg(Msg m) {
    Clipboard.setData(ClipboardData(text: m.content));
    asterToast(context, '已复制');
  }

  void _removeMsg(int index) {
    final st = AsterStore.i;
    if (index < 0 || index >= st.hist.length) return;
    st.hist.removeAt(index);
    st.saveHist();
    setState(() {});
  }

  void _showMsgMenu(int index) {
    final st = AsterStore.i;
    if (index < 0 || index >= st.hist.length) return;
    final m = st.hist[index];
    final isLastAssistant =
        index == st.hist.length - 1 && m.role == 'assistant' && !m.err;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: kGlass2,
      barrierColor: const Color(0x33000000),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) {
        Widget btn(String label, VoidCallback fn, {bool danger = false}) {
          return TextButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              fn();
            },
            style: TextButton.styleFrom(
              foregroundColor: danger ? kDanger : kInk,
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 20),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: Text(label, style: const TextStyle(fontSize: 15)),
          );
        }

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                btn('复制', () => _copyMsg(m)),
                if (isLastAssistant) btn('重新生成', _regenerate),
                btn('删除', () => _removeMsg(index), danger: true),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final st = AsterStore.i;
    final items = st.hist.length;
    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: Stack(
        children: [
          const Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(gradient: kBgGradient))),
          _blobs(context),
          SafeArea(
            bottom: false,
            child: Column(
              children: [
                _topBar(),
                Expanded(
                  child: _booting
                      ? const SizedBox.shrink()
                      : (items == 0 && !_streaming)
                          ? _empty()
                          : ListView.builder(
                              controller: _sc,
                              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                              itemCount: items + (_streaming ? 1 : 0),
                              itemBuilder: (context, i) {
                                if (i >= items) return _streamRow();
                                return _row(st.hist[i], i);
                              },
                            ),
                ),
                _composer(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _blobs(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return Positioned.fill(
      child: IgnorePointer(
        child: Stack(
          children: [
            Positioned(
              left: -size.width * 0.24,
              top: -size.height * 0.2,
              child: _blob(size.width * 0.74, const Color(0xFFC4D7E3)),
            ),
            Positioned(
              right: -size.width * 0.22,
              bottom: -size.height * 0.1,
              child: _blob(size.width * 0.64, const Color(0xFFE6D9BE)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _blob(double s, Color c) {
    return ImageFiltered(
      imageFilter: ImageFilter.blur(sigmaX: 70, sigmaY: 70),
      child: Container(
        width: s,
        height: s,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [c.withOpacity(0.55), c.withOpacity(0.0)],
            stops: const [0.0, 0.7],
          ),
        ),
      ),
    );
  }

  Widget _topBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 12),
      child: Row(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Aster',
                style: TextStyle(
                  fontFamily: 'serif',
                  fontSize: 26,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 4.2,
                  color: kInk,
                ),
              ),
              Container(
                width: 34,
                height: 1,
                margin: const EdgeInsets.only(top: 9),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [kGold, Color(0x00A38A5C)],
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(top: 7),
                child: Text(
                  'A QUIET PLACE',
                  style: TextStyle(
                    fontSize: 9,
                    letterSpacing: 3.0,
                    color: kGold,
                  ),
                ),
              ),
            ],
          ),
          const Spacer(),
          if (AsterStore.i.hist.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: GestureDetector(
                onTap: _clearChatConfirm,
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: kGlass,
                    border: Border.all(color: kLineHi),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x143E5460),
                        blurRadius: 18,
                        offset: Offset(0, 6),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.delete_sweep_outlined,
                      size: 19, color: kInk2),
                ),
              ),
            ),
          GestureDetector(
            onTap: _openSettings,
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: kGlass,
                border: Border.all(color: kLineHi),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x143E5460),
                    blurRadius: 18,
                    offset: Offset(0, 6),
                  ),
                ],
              ),
              child: const Icon(Icons.settings_outlined, size: 19, color: kInk2),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _clearChatConfirm() async {
    if (_busy) return;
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
    if (ok != true) return;
    await AsterStore.i.clearHist();
    if (!mounted) return;
    setState(() {});
    asterToast(context, '已清空聊天记录');
  }

  Widget _empty() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 1,
            height: 28,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [kGold, Color(0x00A38A5C)],
              ),
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            '还没有开始说话',
            style: TextStyle(fontSize: 12, letterSpacing: 2.4, color: kInk3),
          ),
        ],
      ),
    );
  }

  Widget _avatar(String role) {
    final isUser = role == 'user';
    final path = isUser ? AsterStore.i.set.avMe : AsterStore.i.set.avHe;
    final name = isUser ? _meName : _heName;
    final hasImg = path.isNotEmpty && File(path).existsSync();
    return Container(
      width: 44,
      height: 44,
      margin: const EdgeInsets.only(bottom: 6),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: kGlass,
        border: Border.all(color: kLineHi),
        boxShadow: const [
          BoxShadow(
            color: Color(0x143E5460),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
        image: hasImg
            ? DecorationImage(image: FileImage(File(path)), fit: BoxFit.cover)
            : null,
      ),
      child: hasImg
          ? null
          : Text(
              name.substring(0, 1),
              style: const TextStyle(
                fontFamily: 'serif',
                fontSize: 16,
                color: kInk2,
              ),
            ),
    );
  }

  Widget _nameRow(String name, bool isUser) {
    final line = Container(
      width: 12,
      height: 1,
      color: kGold.withOpacity(0.8),
    );
    final t = Text(
      name,
      style: TextStyle(
        fontSize: 10,
        letterSpacing: 2.2,
        color: isUser ? kGold : kInk3,
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(left: 4, right: 4, bottom: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: isUser
            ? [t, const SizedBox(width: 6), line]
            : [line, const SizedBox(width: 6), t],
      ),
    );
  }

  Widget _bubble(String text, bool isUser, bool err) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: isUser ? kGlass2 : kGlass,
        border: Border.all(
          color: isUser ? const Color(0xD9FFFFFF) : kLineHi,
        ),
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(isUser ? 16 : 4),
          topRight: Radius.circular(isUser ? 4 : 16),
          bottomLeft: const Radius.circular(16),
          bottomRight: const Radius.circular(16),
        ),
        boxShadow: kShadow,
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 14,
          height: 1.55,
          color: err ? kDanger : kInk,
        ),
      ),
    );
  }

  Widget _row(Msg m, int index) {
    final isUser = m.role == 'user';
    final w = MediaQuery.of(context).size.width;
    final name = isUser ? _meName : _heName;
    final split = !isUser && !m.err && AsterStore.i.set.bubbleSplit;
    var segs = split ? splitBubbles(m.content) : <String>[m.content];
    if (segs.isEmpty) segs = <String>[''];
    final usage = m.usage;
    final showMeta =
        !isUser && usage != null && AsterStore.i.set.showMeta;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: () => _showMsgMenu(index),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Row(
          mainAxisAlignment:
              isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: w * 0.74),
              child: Column(
                crossAxisAlignment:
                    isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                children: [
                  _avatar(m.role),
                  _nameRow(name, isUser),
                  if (m.ts > 0)
                    Padding(
                      padding: const EdgeInsets.only(left: 4, right: 4, bottom: 5),
                      child: Text(
                        _fmtTime(m.ts),
                        style: TextStyle(
                          fontSize: 9.5,
                          letterSpacing: 0.6,
                          color: isUser
                              ? kGold.withOpacity(0.8)
                              : kInk3,
                        ),
                      ),
                    ),
                  for (final tx in segs)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: _bubble(tx, isUser, m.err),
                    ),
                  if (showMeta)
                    Padding(
                      padding: const EdgeInsets.only(top: 0, left: 5, right: 5),
                      child: Text(
                        _metaText(m),
                        style: const TextStyle(
                          fontSize: 9,
                          letterSpacing: 0.3,
                          color: kInk3,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _metaText(Msg m) {
    final parts = <String>[];
    if (m.model != null && m.model!.isNotEmpty) parts.add(m.model!);
    final u = m.usage;
    if (u != null) {
      if (u['prompt_tokens'] != null) parts.add('输入 ${u['prompt_tokens']}');
      if (u['completion_tokens'] != null) parts.add('输出 ${u['completion_tokens']}');
      if (u['total_tokens'] != null) parts.add('共 ${u['total_tokens']} tokens');
    }
    return parts.join(' · ');
  }

  Widget _streamRow() {
    final w = MediaQuery.of(context).size.width;
    final split = AsterStore.i.set.bubbleSplit;
    var segs = _streamText.trim().isEmpty
        ? <String>[]
        : (split ? splitBubbles(_streamText) : <String>[_streamText]);
    if (segs.isEmpty) segs = <String>[''];

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: w * 0.74),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _avatar('assistant'),
                _nameRow(_heName, false),
                if (_streamText.trim().isEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                    decoration: BoxDecoration(
                      color: kGlass,
                      border: Border.all(color: kLineHi),
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(4),
                        topRight: Radius.circular(16),
                        bottomLeft: Radius.circular(16),
                        bottomRight: Radius.circular(16),
                      ),
                      boxShadow: kShadow,
                    ),
                    child: const _TypingDots(),
                  )
                else
                  for (final tx in segs)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: _bubble(tx, false, false),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _composer() {
    final canSend = !_busy && _ta.text.trim().isNotEmpty;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        14,
        10,
        14,
        14 + MediaQuery.of(context).padding.bottom * 0.3,
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 6, 6, 6),
        decoration: BoxDecoration(
          color: kGlass,
          border: Border.all(color: kLineHi),
          borderRadius: BorderRadius.circular(24),
          boxShadow: kShadow,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: _ta,
                minLines: 1,
                maxLines: 4,
                keyboardType: TextInputType.multiline,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _send(),
                style: const TextStyle(fontSize: 15, height: 1.5, color: kInk),
                decoration: const InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(vertical: 9),
                  hintText: '说点什么…',
                  hintStyle: TextStyle(fontSize: 15, color: kInk3),
                ),
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: canSend ? _send : null,
              child: Opacity(
                opacity: canSend ? 1 : 0.45,
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const RadialGradient(
                      center: Alignment(-0.4, -0.5),
                      radius: 1.0,
                      colors: [Color(0xCCFFFFFF), Color(0x59FFFFFF)],
                    ),
                    border: Border.all(color: kGold),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x29A38A5C),
                        blurRadius: 12,
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.arrow_upward, size: 17, color: kAccent),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TypingDots extends StatefulWidget {
  const _TypingDots();

  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (i) {
            final t = (_c.value + i * 0.15) % 1.0;
            final v = 0.5 + 0.5 * math.sin(t * math.pi * 2);
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2.5, vertical: 3),
              child: Transform.translate(
                offset: Offset(0, -2.5 * v),
                child: Opacity(
                  opacity: 0.25 + 0.75 * v,
                  child: Container(
                    width: 5,
                    height: 5,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: kInk3,
                    ),
                  ),
                ),
              ),
            );
          }),
        );
      },
    );
  }
}