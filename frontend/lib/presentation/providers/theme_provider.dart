// 主题与十六境宋韵湖景画卷状态管理
//
// 持久化用户的亮/暗色偏好与湖景画卷选择到 SharedPreferences，
// 初始化时自动恢复上次选择，切换后立即写入本地存储。

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 十六境宋韵湖景画卷预设（供各页面随境映照，也可全局自选）
enum LakeBackdropStyle {
  auto('auto', '随境流转', '按页面自动映照十六境湖景'),
  qinglan('qinglan', '青岚黛山', '远山叠翠，一叶纸舟'),
  songyan('songyan', '烟波竹岸', '竹影垂柳，烟水沙洲'),
  muxia('muxia', '暮岚亭影', '苍松古亭，暮霞沉碧'),
  yueying('yueying', '霜月墨湖', '星月沉潭，墨蓝夜湖'),
  zhuying('zhuying', '竹露清晓', '修竹疏柳，晨峰远影'),
  tingyue('tingyue', '月照孤亭', '星夜孤亭，松影寒波'),
  liushui('liushui', '烟柳春波', '碧柳含烟，春水初平'),
  songfeng('songfeng', '苍松听涛', '苍松临岸，靛岚云涛'),
  qiushui('qiushui', '秋水霜岚', '暖霞秋峰，静水浮舟'),
  hantan('hantan', '寒潭墨翠', '深竹寒潭，翠墨微雨'),
  xiaowu('xiaowu', '晓雾远峰', '高云晓雾，晴蓝远岫'),
  canyang('canyang', '残阳渡口', '暮霞紫岚，松亭晚渡'),
  yuxie('yuxie', '雨歇青苔', '雨后松亭，翠竹清波'),
  yunhe('yunhe', '云壑孤亭', '云海叠峦，烟波孤亭'),
  xinghe('xinghe', '碧落星河', '碧月星河，静夜青潭'),
  daishan('daishan', '黛山听雨', '黛紫远峰，疏竹细雨');

  const LakeBackdropStyle(this.storageKey, this.label, this.subtitle);

  final String storageKey;
  final String label;
  final String subtitle;

  /// 是否属于夜境深色画卷
  bool get isNocturnal =>
      this == LakeBackdropStyle.yueying ||
      this == LakeBackdropStyle.tingyue ||
      this == LakeBackdropStyle.xinghe;

  String get assetPath {
    if (this == LakeBackdropStyle.auto) {
      return 'assets/images/bg_qinglan.jpg';
    }
    return 'assets/images/bg_$storageKey.jpg';
  }

  static LakeBackdropStyle fromKey(String? key) {
    for (final item in LakeBackdropStyle.values) {
      if (item.storageKey == key) return item;
    }
    return LakeBackdropStyle.auto;
  }
}

/// 主题模式与湖景画卷状态管理器
class ThemeProvider with ChangeNotifier {
  ThemeMode _themeMode = ThemeMode.light;
  LakeBackdropStyle _backdropStyle = LakeBackdropStyle.auto;

  ThemeMode get themeMode => _themeMode;
  LakeBackdropStyle get backdropStyle => _backdropStyle;

  ThemeProvider() {
    _loadThemeMode();
  }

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

  Future<void> _loadThemeMode() async {
    final prefs = await SharedPreferences.getInstance();
    final isDark = _readBoolCompat(prefs, 'isDarkMode');
    _themeMode = isDark ? ThemeMode.dark : ThemeMode.light;
    _backdropStyle =
        LakeBackdropStyle.fromKey(prefs.getString('lakeBackdropStyle'));
    notifyListeners();
  }

  Future<void> toggleTheme() async {
    _themeMode =
        _themeMode == ThemeMode.light ? ThemeMode.dark : ThemeMode.light;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('isDarkMode', _themeMode == ThemeMode.dark);
    notifyListeners();
  }

  Future<void> setBackdropStyle(LakeBackdropStyle style) async {
    if (_backdropStyle == style) return;
    _backdropStyle = style;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('lakeBackdropStyle', style.storageKey);
    notifyListeners();
  }
}
