import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import '../../data/datasources/background_alerts.dart';

String backgroundHint(String brand) {
  switch (brand.trim().toLowerCase()) {
    case 'huawei':
    case 'honor':
      return '在设置中搜索「应用启动管理」，找到心湖，按需改为手动管理并允许后台活动。';
    case 'xiaomi':
    case 'redmi':
    case 'poco':
      return '在心湖的应用信息中检查「省电策略」，需要时设为「无限制」，再检查「后台自启动」。';
    case 'oppo':
    case 'oneplus':
    case 'realme':
      return '在应用信息中找到「耗电管理」或「电池用量」，允许心湖在后台运行。';
    case 'vivo':
    case 'iqoo':
      return '在设置中搜索「后台耗电管理」，允许心湖后台耗电，再检查自启动权限。';
    default:
      return '在应用信息中查看「电池」或「后台运行」，确认心湖没有被限制。';
  }
}

class BackgroundReceiving extends StatefulWidget {
  const BackgroundReceiving({super.key});

  @override
  State<BackgroundReceiving> createState() => BackgroundReceivingState();
}

class BackgroundReceivingState extends State<BackgroundReceiving>
    with WidgetsBindingObserver {
  static const _native = MethodChannel('heartlake/notifications');
  bool? _active;
  bool _allowed = false;
  bool _banner = true;
  bool _busy = false;
  String _brand = '';
  int _request = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final request = ++_request;
    try {
      final active = await FlutterForegroundTask.isRunningService;
      final status = await _native.invokeMapMethod<String, dynamic>('status');
      if (!mounted || request != _request) return;
      setState(() {
        _active = active;
        _allowed = status?['allowed'] == true;
        _banner = status?['banner'] == true;
        _brand = status?['brand']?.toString() ?? '';
      });
    } on PlatformException {
      if (mounted && request == _request) setState(() => _active = null);
    }
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _toggle(bool enable) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final ok = enable
          ? await BackgroundAlerts.start()
          : await BackgroundAlerts.stop();
      await _refresh();
      if (!mounted) return;
      if (!ok || _active != enable || (enable && !_allowed)) {
        _message(enable ? '未能开启提醒，请检查系统通知权限' : '关闭失败，请稍后重试');
      } else {
        _message(enable ? '已开启。返回桌面或锁屏后也能接收消息。' : '已关闭后台接收');
      }
    } on PlatformException {
      _message('操作未完成，请检查系统权限');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _testNotification() async {
    try {
      final posted = await _native.invokeMethod<bool>('test');
      if (!mounted) return;
      _message(posted == true ? '已提交通知，请下拉通知栏查看' : '请开启心湖通知权限和「消息横幅」');
    } on PlatformException {
      _message('测试通知发送失败，请检查系统通知设置');
    }
  }

  Future<void> _openSettings(String option) async {
    try {
      await _native.invokeMethod<void>(option);
    } on PlatformException {
      _message('请在手机设置中搜索「心湖」查看应用权限');
    }
  }

  Future<void> settings() async {
    await _refresh();
    if (!mounted) return;
    final option = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
          child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 18),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('后台消息设置', style: Theme.of(sheet).textTheme.titleLarge),
          const SizedBox(height: 10),
          ListTile(
            leading: const Icon(Icons.notifications_active_outlined),
            title: Text(_allowed && _banner ? '横幅和锁屏通知' : '检查通知权限与横幅'),
            subtitle: const Text('允许心湖发送通知，并在「消息横幅」中打开悬浮显示。锁屏提醒不含私信正文。'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.pop(sheet, 'settings'),
          ),
          ListTile(
            leading: const Icon(Icons.battery_saver_outlined),
            title: const Text('后台运行与省电设置'),
            subtitle: Text(backgroundHint(_brand)),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.pop(sheet, 'appSettings'),
          ),
          const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text('开启后直接返回桌面即可。系统强行停止心湖后，请重新打开并检查开关。不同机型的设置名称可能略有差异。')),
        ]),
      )),
    );
    if (!mounted || option == null) return;
    await _openSettings(option);
  }

  @override
  Widget build(BuildContext context) {
    final active = _active == true;
    final status = _active == null
        ? '点此检查服务状态'
        : !active
            ? '开启后可锁屏收消息，会保留运行提示并增加耗电。'
            : !_allowed
                ? '服务运行中，系统通知已关闭'
                : !_banner
                    ? '服务运行中，消息横幅已关闭'
                    : '已开启实时接收和定时补查';
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      elevation: 0,
      color: Theme.of(context).colorScheme.surface.withValues(alpha: .88),
      child: Column(children: [
        SwitchListTile.adaptive(
          title: const Text('后台接收'),
          subtitle: Text(status),
          value: active,
          onChanged: _busy
              ? null
              : _active == null
                  ? (_) => _refresh()
                  : _toggle,
        ),
        if (active)
          ListTile(
            dense: true,
            title: const Text('发送测试通知'),
            trailing: const Icon(Icons.notifications_active_outlined, size: 18),
            onTap: _testNotification,
          ),
        if (active)
          ListTile(
            dense: true,
            title: const Text('隐藏后台运行提示'),
            subtitle: const Text('在系统里仅关闭「后台接收状态」，保留「消息横幅」。部分手机仍会显示运行提示。'),
            trailing: const Icon(Icons.chevron_right, size: 18),
            onTap: () => _openSettings('connectionSettings'),
          ),
        const Divider(height: 1, indent: 16, endIndent: 16),
        ListTile(
          dense: true,
          title: Text(
              active && (!_allowed || !_banner) ? '检查系统通知设置' : '收不到消息？查看本机设置'),
          trailing: const Icon(Icons.chevron_right, size: 18),
          onTap: settings,
        ),
      ]),
    );
  }
}
