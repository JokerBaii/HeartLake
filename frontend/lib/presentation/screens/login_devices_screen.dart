import 'package:flutter/material.dart';

import '../../data/datasources/account_service.dart';
import '../../di/service_locator.dart';
import '../../utils/storage_util.dart';

class LoginDevicesScreen extends StatefulWidget {
  const LoginDevicesScreen({super.key});

  @override
  State<LoginDevicesScreen> createState() => _LoginDevicesScreenState();
}

class _LoginDevicesScreenState extends State<LoginDevicesScreen> {
  final _account = sl<AccountService>();
  final _devices = <Map<String, dynamic>>[];
  String? _current;
  bool _loading = false;
  bool _more = true;
  bool _failed = false;
  int _page = 1;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool reset = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _failed = false;
      if (reset) {
        _devices.clear();
        _page = 1;
      }
    });
    try {
      _current = await StorageUtil.getSessionId();
      final result = await _account.getDevices(page: _page);
      final items = (result['devices'] as List).cast<Map<String, dynamic>>();
      _devices.addAll(items);
      _more = items.isNotEmpty && _devices.length < result['total'];
      _page++;
    } catch (_) {
      _failed = true;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _remove(String id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('移除这次登录？'),
        content: const Text('该会话将无法续期，现有登录最多还可使用 24 小时。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context), child: const Text('取消')),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('移除')),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _loading = true);
    try {
      await _account.removeDevice(id);
      if (!mounted) return;
      _loading = false;
      await _load(reset: true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('移除失败，请重试')));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('登录设备')),
        body: RefreshIndicator(
          onRefresh: () => _load(reset: true),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                      '匿名账号与本次安装绑定。换机或清除数据前，请妥善保存首次登录时的恢复密钥。同一设备可能有多次登录。')),
              for (final device in _devices)
                ListTile(
                  leading: Icon(Icons.devices_rounded,
                      color: Theme.of(context).colorScheme.primary),
                  title: Text(device['device_name'] ?? '心湖客户端',
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(device['last_active_at'] ?? ''),
                  trailing: device['session_id'] == _current
                      ? const Text('当前登录')
                      : TextButton(
                          onPressed: _loading || _current == null
                              ? null
                              : () => _remove(device['session_id']),
                          child: const Text('移除')),
                ),
              if (_loading)
                const LinearProgressIndicator()
              else if (_failed || _more)
                TextButton(
                    onPressed: _load,
                    child: Text(_failed ? '加载失败，点击重试' : '加载更多'))
              else if (_devices.isEmpty)
                const Center(child: Text('暂无有效登录')),
            ],
          ),
        ),
      );
}
