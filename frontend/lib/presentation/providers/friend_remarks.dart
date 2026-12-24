import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// 仅在本机保存，不写入对方资料、聊天消息或通知。
class FriendRemarks extends ChangeNotifier {
  static const _storage = FlutterSecureStorage();
  static const maxLength = 24;
  String? _owner;
  int _generation = 0;
  Map<String, String> _names = {};
  Future<void>? _loading;
  bool _saving = false;

  int get generation => _generation;
  String? operator [](String? peer) => _names[peer];
  String get _key => 'heartlake.friendRemarks.$_owner';

  Future<void> bind(String? owner) {
    if (_owner == owner) return _loading ?? Future.value();
    _generation++;
    _owner = owner;
    _names = {};
    _saving = false;
    _loading = owner == null ? null : _load(_generation);
    notifyListeners();
    return _loading ?? Future.value();
  }

  bool _loaded = false;
  Future<void> _load(int session) async {
    _loaded = false;
    try {
      final raw = await _storage.read(key: _key);
      if (session != _generation) return;
      if (raw != null) {
        _names = Map<String, String>.from(jsonDecode(raw) as Map);
      }
      _loaded = true;
      notifyListeners();
    } catch (_) {
      // 读取失败时禁止覆盖原有备注，下次编辑前重试。
    }
  }

  Future<bool> ready(int session) async {
    if (_owner == null || session != _generation) return false;
    await _loading;
    if (session != _generation) return false;
    if (!_loaded) await (_loading = _load(session));
    return session == _generation && _loaded;
  }

  Future<bool> save(String peer, String value, int session) async {
    final name = value.trim();
    if (peer.isEmpty ||
        name.characters.length > maxLength ||
        !await ready(session) ||
        session != _generation ||
        _saving) {
      return false;
    }
    _saving = true;
    try {
      final next = {..._names};
      if (name.isEmpty) {
        next.remove(peer);
      } else {
        next[peer] = name;
      }
      if (next.isEmpty) {
        await _storage.delete(key: _key);
      } else {
        await _storage.write(key: _key, value: jsonEncode(next));
      }
      if (session != _generation) return false;
      _names = next;
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    } finally {
      if (session == _generation) _saving = false;
    }
  }

  static Future<void> eraseAccount(String owner) =>
      _storage.delete(key: 'heartlake.friendRemarks.$owner');

  @override
  void dispose() {
    _generation++;
    super.dispose();
  }
}
