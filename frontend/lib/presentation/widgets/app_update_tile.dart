import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../utils/app_config.dart';

class AndroidRelease {
  final int build;
  final String version;
  final String notes;
  final Uri url;
  final String digest;
  final int size;

  AndroidRelease.fromJson(Map<String, dynamic> json, Uri manifest)
      : build = json['build'] as int,
        version = json['version'] as String,
        notes = json['notes'] as String? ?? '',
        url = manifest.resolve(json['url'] as String),
        digest = json['sha256'] as String,
        size = json['size'] as int {
    if (build <= 0 ||
        version.trim().isEmpty ||
        !validUrl(url) ||
        url.origin != manifest.origin ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(digest) ||
        size <= 0 ||
        size > 512 * 1024 * 1024) {
      throw const FormatException('版本信息无效');
    }
  }

  static bool validUrl(Uri uri) =>
      (uri.scheme == 'https' || uri.scheme == 'http') &&
      uri.host.isNotEmpty &&
      uri.userInfo.isEmpty;

  Future<bool> matches(File file) async =>
      await file.exists() &&
      await file.length() == size &&
      (await sha256.bind(file.openRead()).first).toString() == digest;
}

class AppUpdateTile extends StatefulWidget {
  const AppUpdateTile({super.key});

  @override
  State<AppUpdateTile> createState() => _AppUpdateTileState();
}

class _AppUpdateTileState extends State<AppUpdateTile>
    with WidgetsBindingObserver {
  static const _channel = MethodChannel('heartlake/updates');
  final _client = Dio(BaseOptions(
    followRedirects: false,
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 30),
  ));
  AndroidRelease? _release;
  String _current = '';
  String _status = '';
  bool _busy = false;
  bool _waitingPermission = false;
  CancelToken? _download;
  double? _progress;
  late File _apk;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check(silent: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _download?.cancel();
    _client.close(force: true);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _waitingPermission && !_busy) {
      _waitingPermission = false;
      _install(resuming: true);
    }
  }

  Future<void> _check({bool silent = false}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _status = '正在检查版本…';
    });
    try {
      final info = (await _channel.invokeMapMethod<String, dynamic>('info'))!;
      _current = '当前版本 ${info['version']}';
      _apk = File(info['path'] as String);
      const override = String.fromEnvironment('ANDROID_UPDATE_URL');
      final uri = Uri.parse(override.isEmpty
          ? '${AppConfig().apiBaseUrl}/app/android.json'
          : override);
      if (!AndroidRelease.validUrl(uri)) {
        _status = '更新地址无效';
        return;
      }
      final response = await _client.getUri<Map<String, dynamic>>(uri);
      if (response.statusCode == 204) {
        _status = '暂无更新';
        return;
      }
      final release = AndroidRelease.fromJson(response.data!, uri);
      if (!mounted) return;
      if (release.build <= (info['build'] as int)) {
        _status = '已是最新版本';
        return;
      }
      _release = release;
      _status = '发现新版本 ${release.version}';
      if (!silent) await _confirm();
    } catch (_) {
      _status = '暂时无法检查更新，点击重试';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirm() async {
    final release = _release!;
    final accepted = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('心湖 ${release.version}',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            Text(release.notes.isEmpty ? '有新版本可用' : release.notes),
            const SizedBox(height: 20),
            FilledButton.icon(
              icon: const Icon(Icons.downloading_rounded),
              onPressed: () => Navigator.pop(context, true),
              label: Text(
                  '下载更新 · ${(release.size / 1048576).toStringAsFixed(1)} MB'),
            ),
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('稍后再说')),
          ]),
        ),
      ),
    );
    if (mounted && accepted == true) await _install();
  }

  Future<void> _install({bool resuming = false}) async {
    final release = _release!;
    setState(() {
      _busy = true;
      _status = '正在校验安装包…';
    });
    try {
      if (!await release.matches(_apk)) {
        if (!mounted || resuming) throw const FormatException();
        await _apk.parent.create(recursive: true);
        if (!mounted) return;
        final cancel = CancelToken();
        setState(() {
          _download = cancel;
          _status = '正在下载更新…';
        });
        await _client.downloadUri(release.url, _apk.path, cancelToken: cancel,
            onReceiveProgress: (received, total) {
          if (received > release.size || total > release.size) {
            cancel.cancel('size');
            return;
          }
          if (mounted) setState(() => _progress = received / release.size);
        });
        if (!mounted) return;
        setState(() {
          _download = null;
          _status = '正在校验安装包…';
        });
        if (!await release.matches(_apk)) {
          if (await _apk.exists()) await _apk.delete();
          throw const FormatException();
        }
      }
      if (!mounted) return;
      final started = await _channel.invokeMethod<bool>(
          resuming ? 'resumeInstall' : 'install', release.build);
      _waitingPermission = !resuming && started == false;
      _status = started == true ? '请在系统界面确认安装' : '请允许心湖安装应用后重试';
    } catch (_) {
      _status = _download?.cancelError?.error == 'user'
          ? '已取消下载'
          : '更新失败，请检查网络和安装包后重试';
      _release = null;
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _download = null;
          _progress = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return ListTile(
      leading: Icon(Icons.system_update_rounded, color: primary),
      title: const Text('检查更新'),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text([_current, _status].where((s) => s.isNotEmpty).join(' · ')),
        if (_download != null) LinearProgressIndicator(value: _progress),
      ]),
      trailing: _download != null
          ? IconButton(
              tooltip: '取消下载',
              icon: const Icon(Icons.close),
              onPressed: () => _download?.cancel('user'))
          : _busy
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : _release != null
                  ? Icon(Icons.download_rounded, color: primary)
                  : const Icon(Icons.chevron_right),
      onTap: _busy
          ? null
          : _release == null
              ? () => _check()
              : _confirm,
      isThreeLine: _download != null,
      minVerticalPadding: 10,
    );
  }
}
