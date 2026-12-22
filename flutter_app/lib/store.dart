import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'model.dart';

class AsterStore {
  static final AsterStore i = AsterStore._();
  AsterStore._();

  AsterSettings set = AsterSettings();
  List<Msg> hist = <Msg>[];
  String sumText = '';
  int sumUpto = 0;
  List<Mem> mems = <Mem>[];
  Directory? dir;
  bool ready = false;

  File _f(String name) => File('${dir!.path}/$name');

  Future<void> boot() async {
    final d = await getApplicationDocumentsDirectory();
    final ad = Directory('${d.path}/aster');
    if (!await ad.exists()) await ad.create(recursive: true);
    dir = ad;

    try {
      final s = await _readJson('set.json');
      if (s is Map) set = AsterSettings.fromJson(Map<String, dynamic>.from(s));
    } catch (_) {}

    try {
      final h = await _readJson('hist.json');
      if (h is List) {
        hist = h
            .whereType<Map>()
            .map((e) => Msg.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
    } catch (_) {}

    try {
      final s = await _readJson('sum.json');
      if (s is Map) {
        sumText = (s['text'] ?? '').toString();
        sumUpto = (s['upto'] is num) ? (s['upto'] as num).toInt() : 0;
      }
    } catch (_) {}

    try {
      final m = await _readJson('mem.json');
      if (m is List) {
        mems = m
            .whereType<Map>()
            .map((e) => Mem.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
    } catch (_) {}

    ready = true;
  }

  Future<dynamic> _readJson(String name) async {
    final f = _f(name);
    if (!await f.exists()) return null;
    final raw = await f.readAsString();
    if (raw.trim().isEmpty) return null;
    return jsonDecode(raw);
  }

  Future<void> _writeJson(String name, dynamic data) async {
    try {
      await _f(name).writeAsString(jsonEncode(data));
    } catch (_) {}
  }

  Future<void> saveSet() => _writeJson('set.json', set.toJson());

  Future<void> saveHist() =>
      _writeJson('hist.json', hist.map((e) => e.toJson()).toList());

  Future<void> saveSum() =>
      _writeJson('sum.json', {'text': sumText, 'upto': sumUpto});

  Future<void> saveMems() =>
      _writeJson('mem.json', mems.map((e) => e.toJson()).toList());

  Future<void> clearHist() async {
    hist.clear();
    sumText = '';
    sumUpto = 0;
    await saveHist();
    await saveSum();
  }
}