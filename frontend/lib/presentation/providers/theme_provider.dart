// 主题状态管理
//
// 持久化用户的亮/暗色偏好到 SharedPreferences，
// 初始化时自动恢复上次选择，切换后立即写入本地存储。
// 无外部依赖，仅依赖 [SharedPreferences] 做本地持久化。

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 宋韵湖景画卷预设（供各页面随境切换或全局指定）
enum LakeBackdropStyle {
  auto('auto', '随境流转', '按页面氛围自动映照四时湖景'),
  qinglan('qinglan', '青岚黛山', '远山叠翠，一叶纸舟'),
  songyan('songyan', '烟波竹岸', '竹影垂柳，烟水沙洲'),
  muxia('muxia', '暮岚亭影', '苍松古亭，暮霞沉碧'),
  yueying('yueying', '霜月墨湖', '星月沉潭，普鲁士墨蓝');

  const LakeBackdropStyle(this.storageKey, this.label, this.subtitle);

  final String storageKey;
  final String label;
  final String subtitle;

  String get assetPath {
    switch (this) {
      case LakeBackdropStyle.songyan:
        return 'assets/images/bg_songyan.jpg';
      case LakeBackdropStyle.muxia:
        return 'assets/images/bg_muxia.jpg';
      case LakeBackdropStyle.yueying:
        return 'assets/images/bg_yueying.jpg';
      case LakeBackdropStyle.auto:
      case LakeBackdropStyle.qinglan:
        return 'assets/images/bg_qinglan.jpg';
    }
  }

  static LakeBackdropStyle fromKey(String? key) {
    for (final item in LakeBackdropStyle.values) {
      if (item.storageKey == key) return item;
    }
    return LakeBackdropStyle.auto;
  }
}

/// 主题模式与湖景画卷状态管理器，持久化用户的亮/暗色与背景偏好
class ThemeProvider with ChangeNotifier {
  ThemeMode _themeMode = ThemeMode.light; // 默认浅色模式
  LakeBackdropStyle _backdropStyle = LakeBackdropStyle.auto;

  ThemeMode get themeMode => _themeMode;
  LakeBackdropStyle get backdropStyle => _backdropStyle;

  ThemeProvider() {
    _loadThemeMode();
  }

  /// 兼容读取 bool 值
  bool _readBoolCompat(SharedPreferences prefs, String key,
      {bool fallback = false}) {
    final value = prefs.get(key);
    if (value is bool) return value;
    if (value is String) {
      final normalized = value.trim().toLowerCase();
      if (normalized == 'true') return true;
      if (normalized == 'false') return false;
    }
    return fallback;
  }

  /// 从本地存储加载主题与画卷偏好
  Future<void> _loadThemeMode() async {
    final prefs = await SharedPreferences.getInstance();
    final isDark = _readBoolCompat(prefs, 'isDarkMode');
    _themeMode = isDark ? ThemeMode.dark : ThemeMode.light;
    _backdropStyle =
        LakeBackdropStyle.fromKey(prefs.getString('lakeBackdropStyle'));
    notifyListeners();
  }

  /// 切换亮/暗色主题并持久化到本地存储
  Future<void> toggleTheme() async {
    _themeMode =
        _themeMode == ThemeMode.light ? ThemeMode.dark : ThemeMode.light;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('isDarkMode', _themeMode == ThemeMode.dark);

    notifyListeners();
  }

  /// 切换湖景画卷背景并持久化
  Future<void> setBackdropStyle(LakeBackdropStyle style) async {
    if (_backdropStyle == style) return;
    _backdropStyle = style;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('lakeBackdropStyle', style.storageKey);
    notifyListeners();
  }
}
