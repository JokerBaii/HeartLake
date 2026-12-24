// 诗意版本更新弹窗（支持强制更新与可选更新）
//
// 宋画微景顶部画卷 + 呼吸涟漪纸舟 + 宣纸毛玻璃主体，
// 昼夜主题自适应，强制更新模式下拦截返回键与遮罩点击。

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../router/app_router.dart';
import '../../utils/app_config.dart';
import 'app_update_tile.dart';
import 'lake_symbol.dart';

/// 启动时静默检查强制更新（仅 Android 真机/模拟器生效，自动去重）
class LakeUpdateGate {
  LakeUpdateGate._();

  static const _channel = MethodChannel('heartlake/updates');
  static bool _checked = false;
  static bool _showing = false;

  static Future<void> checkAndPromptIfMandatory() async {
    if (kIsWeb || !Platform.isAndroid || _checked || _showing) return;
    _checked = true;
    final client = Dio(BaseOptions(
      followRedirects: false,
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 20),
    ));
    try {
      final info = await _channel.invokeMapMethod<String, dynamic>('info');
      if (info == null) return;
      final currentBuild = info['build'] as int? ?? 0;
      final currentVersion = info['version'] as String? ?? '';
      final apkPath = info['path'] as String?;
      if (apkPath == null || apkPath.isEmpty) return;

      const override = String.fromEnvironment('ANDROID_UPDATE_URL');
      final uri = Uri.parse(override.isEmpty
          ? '${AppConfig().apiBaseUrl}/app/android.json'
          : override);
      if (!AndroidRelease.validUrl(uri)) return;

      final response = await client.getUri<Map<String, dynamic>>(uri);
      if (response.statusCode != 200 || response.data == null) return;
      final release = AndroidRelease.fromJson(response.data!, uri);
      if (release.build <= currentBuild) return;
      if (!release.isMandatoryFor(currentBuild)) return;

      final ctx = rootNavigatorKey.currentContext;
      if (ctx == null || !ctx.mounted || _showing) return;
      _showing = true;
      try {
        await showLakeUpdateDialog(
          ctx,
          release: release,
          currentVersion: currentVersion,
          apkFile: File(apkPath),
          mandatory: true,
        );
      } finally {
        _showing = false;
      }
    } catch (_) {
      // 网络离线或测试环境静默忽略，不打扰用户启动
    } finally {
      client.close(force: true);
    }
  }
}

/// 弹出诗意「心湖」更新对话框
Future<bool?> showLakeUpdateDialog(
  BuildContext context, {
  required AndroidRelease release,
  required String currentVersion,
  required File apkFile,
  bool mandatory = false,
  Future<void> Function(
    void Function(double? progress, String stage) onProgress,
  )? customDownloader,
}) {
  return showGeneralDialog<bool>(
    context: context,
    barrierDismissible: !mandatory,
    barrierLabel: '关闭更新提示',
    barrierColor: const Color(0xFF060E1D).withValues(alpha: 0.62),
    transitionDuration: const Duration(milliseconds: 340),
    pageBuilder: (dialogContext, _, __) {
      return LakeUpdateDialog(
        release: release,
        currentVersion: currentVersion,
        apkFile: apkFile,
        mandatory: mandatory,
        customDownloader: customDownloader,
      );
    },
    transitionBuilder: (context, anim, _, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

enum _UpdatePhase { idle, downloading, verifying, ready, error }

class LakeUpdateDialog extends StatefulWidget {
  final AndroidRelease release;
  final String currentVersion;
  final File apkFile;
  final bool mandatory;
  final Future<void> Function(
    void Function(double? progress, String stage) onProgress,
  )? customDownloader;

  const LakeUpdateDialog({
    super.key,
    required this.release,
    required this.currentVersion,
    required this.apkFile,
    this.mandatory = false,
    this.customDownloader,
  });

  @override
  State<LakeUpdateDialog> createState() => _LakeUpdateDialogState();
}

class _LakeUpdateDialogState extends State<LakeUpdateDialog>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const _channel = MethodChannel('heartlake/updates');
  late final AnimationController _rippleCtrl;
  final _client = Dio(BaseOptions(
    followRedirects: false,
    connectTimeout: const Duration(seconds: 12),
    receiveTimeout: const Duration(seconds: 60),
  ));

  _UpdatePhase _phase = _UpdatePhase.idle;
  double? _progress;
  String _stageText = '';
  bool _waitingPermission = false;
  CancelToken? _cancel;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _rippleCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3600),
    )..repeat();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cancel?.cancel();
    _client.close(force: true);
    _rippleCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _waitingPermission &&
        _phase != _UpdatePhase.downloading) {
      _waitingPermission = false;
      _startUpdate(resuming: true);
    }
  }

  Future<void> _startUpdate({bool resuming = false}) async {
    if (_phase == _UpdatePhase.downloading ||
        _phase == _UpdatePhase.verifying) {
      return;
    }

    if (widget.customDownloader != null) {
      setState(() {
        _phase = _UpdatePhase.downloading;
        _progress = 0;
        _stageText = '新潮载舟，正在迎风而来…';
      });
      try {
        await widget.customDownloader!((p, stage) {
          if (!mounted) return;
          setState(() {
            _progress = p;
            _stageText = stage;
          });
        });
        if (!mounted) return;
        setState(() {
          _phase = _UpdatePhase.ready;
          _stageText = '船印已核，请确认安装';
        });
      } catch (_) {
        if (!mounted) return;
        setState(() {
          _phase = _UpdatePhase.error;
          _stageText = '风浪暂阻，轻点再试';
        });
      }
      return;
    }

    final release = widget.release;
    setState(() {
      _phase = _UpdatePhase.verifying;
      _progress = null;
      _stageText = '正在核验船印…';
    });

    try {
      if (!await release.matches(widget.apkFile)) {
        if (!mounted || resuming) throw const FormatException('missing');
        await widget.apkFile.parent.create(recursive: true);
        if (!mounted) return;
        final cancel = CancelToken();
        _cancel = cancel;
        setState(() {
          _phase = _UpdatePhase.downloading;
          _progress = 0;
          _stageText = '新潮载舟，正在迎风而来…';
        });
        await _client.downloadUri(
          release.url,
          widget.apkFile.path,
          cancelToken: cancel,
          onReceiveProgress: (received, total) {
            if (received > release.size || total > release.size) {
              cancel.cancel('size');
              return;
            }
            if (!mounted) return;
            setState(() {
              _progress = (received / release.size).clamp(0.0, 1.0);
            });
          },
        );
        if (!mounted) return;
        setState(() {
          _cancel = null;
          _phase = _UpdatePhase.verifying;
          _progress = null;
          _stageText = '正在核验船印…';
        });
        if (!await release.matches(widget.apkFile)) {
          if (await widget.apkFile.exists()) await widget.apkFile.delete();
          throw const FormatException('checksum');
        }
      }
      if (!mounted) return;
      final started = await _channel.invokeMethod<bool>(
        resuming ? 'resumeInstall' : 'install',
        release.build,
      );
      _waitingPermission = !resuming && started == false;
      setState(() {
        _phase = _UpdatePhase.ready;
        _stageText = started == true
            ? '请在系统界面确认安装'
            : '请允许「心湖」安装应用后轻点重试';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _cancel = null;
        _phase = _UpdatePhase.error;
        _stageText = '风浪暂阻，轻点再试';
      });
    }
  }

  List<String> _formattedNotes() {
    final raw = widget.release.notes.trim();
    if (raw.isEmpty) {
      return const [
        '换上全新的昼夜宋画湖景，静谧更有温度',
        '重绘双层矢量图标与交互细节，轻盈顺手',
        '修复已知瑕疵，只愿每一次驻足都更安宁',
      ];
    }
    final lines = raw
        .split('\n')
        .map((s) => s.trim().replaceFirst(RegExp(r'^[-•·*]\s*'), ''))
        .where((s) => s.isNotEmpty)
        .toList();
    return lines.isEmpty ? [raw] : lines;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).colorScheme.primary;
    final cardBg = isDark
        ? const Color(0xFF0E1D34).withValues(alpha: 0.88)
        : const Color(0xFFF6F9FC).withValues(alpha: 0.90);
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.14)
        : Colors.white.withValues(alpha: 0.85);
    final titleColor =
        isDark ? const Color(0xFFF2F6FC) : const Color(0xFF13263B);
    final bodyColor =
        isDark ? const Color(0xFFB6C7DC) : const Color(0xFF3E556D);
    final subtleColor =
        isDark ? const Color(0xFF8AA1BE) : const Color(0xFF667E96);
    final heroAsset = isDark
        ? 'assets/images/bg_yueying.jpg'
        : 'assets/images/bg_canyang.jpg';
    final sizeMb = (widget.release.size / 1048576).toStringAsFixed(1);
    final notes = _formattedNotes();
    final isBusy = _phase == _UpdatePhase.downloading ||
        _phase == _UpdatePhase.verifying;

    return PopScope(
      canPop: !widget.mandatory,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 26),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 368),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(30),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                child: Container(
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(30),
                    border: Border.all(color: borderColor, width: 1.2),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF061021)
                            .withValues(alpha: isDark ? 0.48 : 0.22),
                        blurRadius: 40,
                        offset: const Offset(0, 18),
                      ),
                    ],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // 顶部宋画微景 + 呼吸涟漪纸舟
                        SizedBox(
                          height: 158,
                          width: double.infinity,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              ShaderMask(
                                shaderCallback: (rect) => const LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  stops: [0.0, 0.54, 1.0],
                                  colors: [
                                    Colors.white,
                                    Colors.white,
                                    Colors.transparent,
                                  ],
                                ).createShader(rect),
                                blendMode: BlendMode.dstIn,
                                child: Image.asset(
                                  heroAsset,
                                  fit: BoxFit.cover,
                                  alignment: Alignment.center,
                                  errorBuilder: (_, __, ___) => DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: isDark
                                            ? const [
                                                Color(0xFF152E54),
                                                Color(0xFF0E1D34),
                                              ]
                                            : const [
                                                Color(0xFF6B9DD1),
                                                Color(0xFFBBD3E8),
                                              ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              // 顶部轻盈标识胶囊
                              Positioned(
                                top: 14,
                                right: 16,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 11,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black
                                        .withValues(alpha: isDark ? 0.34 : 0.26),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color:
                                          Colors.white.withValues(alpha: 0.32),
                                      width: 0.8,
                                    ),
                                  ),
                                  child: Text(
                                    widget.mandatory ? '需更新后启程' : '新版本',
                                    style: const TextStyle(
                                      color: Color(0xFFF5F8FC),
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                      letterSpacing: 0.4,
                                    ),
                                  ),
                                ),
                              ),
                              // 中心呼吸涟漪与纸舟
                              Center(
                                child: Padding(
                                  padding: const EdgeInsets.only(top: 12),
                                  child: AnimatedBuilder(
                                    animation: _rippleCtrl,
                                    builder: (context, child) {
                                      return CustomPaint(
                                        painter: _RippleWavePainter(
                                          progress: _rippleCtrl.value,
                                          color: isDark
                                              ? const Color(0xFFD6E6FA)
                                              : Colors.white,
                                        ),
                                        child: SizedBox(
                                          width: 112,
                                          height: 112,
                                          child: Center(child: child),
                                        ),
                                      );
                                    },
                                    child: Container(
                                      width: 58,
                                      height: 58,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: isDark
                                            ? const Color(0xFF1A355D)
                                                .withValues(alpha: 0.72)
                                            : Colors.white
                                                .withValues(alpha: 0.82),
                                        border: Border.all(
                                          color: Colors.white
                                              .withValues(alpha: 0.72),
                                          width: 1.2,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: const Color(0xFF0A1B33)
                                                .withValues(alpha: 0.22),
                                            blurRadius: 16,
                                            offset: const Offset(0, 6),
                                          ),
                                        ],
                                      ),
                                      child: Center(
                                        child: LakeSymbol(
                                          LakeSymbolKind.lake,
                                          size: 30,
                                          color: isDark
                                              ? const Color(0xFFF5E6C8)
                                              : primary,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        // 文案主体
                        Padding(
                          padding: const EdgeInsets.fromLTRB(26, 2, 26, 24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                widget.mandatory ? '湖面已换新波' : '纸舟载来新风',
                                style: TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w700,
                                  color: titleColor,
                                  letterSpacing: 1.6,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                widget.mandatory
                                    ? '旧舟难渡今宵浪，轻启新程再相逢'
                                    : '这一程风轻水阔，邀你先睹为快',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  height: 1.5,
                                  color: bodyColor,
                                  letterSpacing: 0.4,
                                ),
                              ),
                              const SizedBox(height: 14),

                              // 版本流转胶囊
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 13,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: primary
                                      .withValues(alpha: isDark ? 0.16 : 0.09),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    widget.currentVersion.isNotEmpty
                                        ? '${widget.currentVersion}  →  ${widget.release.version}  ·  $sizeMb MB'
                                        : 'v${widget.release.version}  ·  $sizeMb MB',
                                    maxLines: 1,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: isDark
                                          ? const Color(0xFFBBD6F6)
                                          : primary,
                                    ),
                                  ),
                                ),
                              ),

                              const SizedBox(height: 16),

                              // 更新日志（素雅无边框轻底）
                              ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxHeight: 132),
                                child: SingleChildScrollView(
                                  child: Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 15,
                                      vertical: 12,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? Colors.white.withValues(alpha: 0.05)
                                          : const Color(0xFF1F4266)
                                              .withValues(alpha: 0.045),
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        for (var i = 0;
                                            i < notes.length;
                                            i++) ...[
                                          Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Padding(
                                                padding: const EdgeInsets.only(
                                                  top: 7,
                                                  right: 8,
                                                ),
                                                child: Container(
                                                  width: 4.5,
                                                  height: 4.5,
                                                  decoration: BoxDecoration(
                                                    shape: BoxShape.circle,
                                                    color: primary.withValues(
                                                      alpha: 0.72,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              Expanded(
                                                child: Text(
                                                  notes[i],
                                                  style: TextStyle(
                                                    fontSize: 13,
                                                    height: 1.55,
                                                    color: bodyColor,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          if (i < notes.length - 1)
                                            const SizedBox(height: 6),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              ),

                              const SizedBox(height: 20),

                              // 下载进度条或主操作按钮
                              if (isBusy) ...[
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(99),
                                  child: LinearProgressIndicator(
                                    value: _phase == _UpdatePhase.downloading
                                        ? _progress
                                        : null,
                                    minHeight: 7,
                                    backgroundColor: primary.withValues(
                                      alpha: isDark ? 0.20 : 0.12,
                                    ),
                                    valueColor:
                                        AlwaysStoppedAnimation<Color>(primary),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  _phase == _UpdatePhase.downloading &&
                                          _progress != null
                                      ? '$_stageText  ${(_progress! * 100).round()}%'
                                      : _stageText,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: subtleColor,
                                  ),
                                ),
                              ] else ...[
                                if (_stageText.isNotEmpty) ...[
                                  Text(
                                    _stageText,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: _phase == _UpdatePhase.error
                                          ? const Color(0xFFD97C63)
                                          : subtleColor,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                ],
                                SizedBox(
                                  width: double.infinity,
                                  height: 48,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(24),
                                      gradient: LinearGradient(
                                        colors: isDark
                                            ? const [
                                                Color(0xFF4C86C9),
                                                Color(0xFF2D5F9E),
                                              ]
                                            : [
                                                primary,
                                                Color.lerp(
                                                      primary,
                                                      const Color(0xFF1E4C80),
                                                      0.32,
                                                    ) ??
                                                    primary,
                                              ],
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: primary.withValues(
                                            alpha: isDark ? 0.34 : 0.26,
                                          ),
                                          blurRadius: 14,
                                          offset: const Offset(0, 6),
                                        ),
                                      ],
                                    ),
                                    child: ElevatedButton(
                                      onPressed: _startUpdate,
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: Colors.transparent,
                                        shadowColor: Colors.transparent,
                                        foregroundColor: Colors.white,
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(24),
                                        ),
                                      ),
                                      child: Text(
                                        _phase == _UpdatePhase.error
                                            ? '重新启程'
                                            : _phase == _UpdatePhase.ready
                                                ? '前往安装'
                                                : '启程更新',
                                        style: const TextStyle(
                                          fontSize: 15.5,
                                          fontWeight: FontWeight.w600,
                                          letterSpacing: 1.2,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],

                              if (!widget.mandatory && !isBusy) ...[
                                const SizedBox(height: 8),
                                TextButton(
                                  onPressed: () =>
                                      Navigator.of(context).pop(false),
                                  style: TextButton.styleFrom(
                                    foregroundColor: subtleColor,
                                    minimumSize: const Size(120, 36),
                                  ),
                                  child: const Text(
                                    '稍后再渡',
                                    style: TextStyle(
                                      fontSize: 13,
                                      letterSpacing: 0.6,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RippleWavePainter extends CustomPainter {
  final double progress;
  final Color color;

  const _RippleWavePainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    for (var i = 0; i < 2; i++) {
      final t = (progress + i * 0.5) % 1.0;
      final radius = 29.0 + t * 28.0;
      final opacity = (1.0 - t) * 0.42 * math.sin(t * math.pi).clamp(0.25, 1.0);
      final paint = Paint()
        ..color = color.withValues(alpha: opacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4;
      canvas.drawCircle(center, radius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _RippleWavePainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}
