// 应用内新消息提示条
//
// 悬浮在页面顶部（状态栏下方），毛玻璃宣纸质感，不遮挡输入框与底部导航。
// 点击进入通知页，上滑或 4 秒后自动收起；新消息到来时替换旧提示。

import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';

import 'lake_symbol.dart';

class LakeArrivalBanner {
  LakeArrivalBanner._();

  static OverlayEntry? _entry;
  static Timer? _timer;
  static GlobalKey<_BannerState>? _key;

  static void show(
    OverlayState overlay, {
    required String message,
    required VoidCallback onTap,
  }) {
    dismiss(immediately: true);
    final key = GlobalKey<_BannerState>();
    _key = key;
    _entry = OverlayEntry(
      builder: (_) => _Banner(
        key: key,
        message: message,
        onTap: () {
          dismiss();
          onTap();
        },
        onDismissed: () => dismiss(),
      ),
    );
    overlay.insert(_entry!);
    _timer = Timer(const Duration(seconds: 4), dismiss);
  }

  static void dismiss({bool immediately = false}) {
    _timer?.cancel();
    _timer = null;
    final entry = _entry;
    final key = _key;
    _entry = null;
    _key = null;
    if (entry == null) return;
    final state = key?.currentState;
    if (immediately || state == null) {
      entry.remove();
      return;
    }
    state.hide().whenComplete(entry.remove);
  }
}

class _Banner extends StatefulWidget {
  final String message;
  final VoidCallback onTap;
  final VoidCallback onDismissed;

  const _Banner({
    super.key,
    required this.message,
    required this.onTap,
    required this.onDismissed,
  });

  @override
  State<_Banner> createState() => _BannerState();
}

class _BannerState extends State<_Banner> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  )..forward();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> hide() async {
    if (mounted) await _ctrl.reverse();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).colorScheme.primary;
    final curved = CurvedAnimation(
      parent: _ctrl,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    final top = MediaQuery.of(context).padding.top + 10;

    return Positioned(
      top: top,
      left: 16,
      right: 16,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, -1.6),
          end: Offset.zero,
        ).animate(curved),
        child: FadeTransition(
          opacity: curved,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            onVerticalDragEnd: (d) {
              if ((d.primaryVelocity ?? 0) < -120) widget.onDismissed();
            },
            child: Material(
              color: Colors.transparent,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(26),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(14, 11, 16, 11),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF12233D).withValues(alpha: 0.84)
                          : Colors.white.withValues(alpha: 0.82),
                      borderRadius: BorderRadius.circular(26),
                      border: Border.all(
                        color: Colors.white
                            .withValues(alpha: isDark ? 0.16 : 0.9),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF061021)
                              .withValues(alpha: isDark ? 0.4 : 0.16),
                          blurRadius: 22,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        LakeSymbol(
                          LakeSymbolKind.bell,
                          size: 24,
                          color: isDark ? const Color(0xFFBBD6F6) : primary,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            widget.message,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              color: isDark
                                  ? const Color(0xFFF2F6FC)
                                  : const Color(0xFF13263B),
                            ),
                          ),
                        ),
                        Text(
                          '查看',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: isDark ? const Color(0xFF8FC0F5) : primary,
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
