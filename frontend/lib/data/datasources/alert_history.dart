/// 每个登录会话只保留最近的通知编号，不存消息正文。首次连接建立基线。
class AlertHistory {
  AlertHistory([List<String>? saved])
      : _initialized = saved != null,
        _ids = {...?saved};

  bool _initialized;
  final Set<String> _ids;

  List<String> get snapshot => _ids.toList();

  bool record(String id) {
    if (id.isEmpty || !_ids.add(id)) return false;
    if (_ids.length > 128) _ids.remove(_ids.first);
    return true;
  }

  /// 服务端按时间倒序返回。断线期间多条新消息只弹一条汇总提醒。
  String? reconcile(List<Map<String, dynamic>> newestFirst) {
    String? latest;
    for (final item in newestFirst.reversed) {
      final id = (item['notification_id'] ?? item['id'])?.toString() ?? '';
      if (record(id) && _initialized) {
        latest = id;
      }
    }
    _initialized = true;
    return latest;
  }
}
