// 主题与二十四境宋韵湖景画卷状态管理
//
// 支持白天/黑夜双模式，每种模式内置 5 套完整主题预设（配色 + 质感 + 专属画卷），
// 并提供 24 境宋韵湖景画卷自由切换，所有偏好持久化至 SharedPreferences。

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 二十四境宋韵湖景画卷预设（17 昼境 + 7 夜境）
enum LakeBackdropStyle {
  auto('auto', '随境流转', '按页面与主题自动映照'),
  // 昼境（17 境）
  qinglan('qinglan', '青岚黛山', '远山叠翠，一叶纸舟'),
  songyan('songyan', '烟波竹岸', '竹影垂柳，烟水沙洲'),
  muxia('muxia', '暮岚亭影', '苍松古亭，暮霞沉碧'),
  zhuying('zhuying', '竹露清晓', '修竹疏柳，晨峰远影'),
  liushui('liushui', '烟柳春波', '碧柳含烟，春水初平'),
  songfeng('songfeng', '苍松听涛', '苍松临岸，靛岚云涛'),
  qiushui('qiushui', '秋水霜岚', '暖霞秋峰，静水浮舟'),
  hantan('hantan', '寒潭墨翠', '深竹寒潭，翠墨微雨'),
  xiaowu('xiaowu', '晓雾远峰', '高云晓雾，晴蓝远岫'),
  canyang('canyang', '残阳渡口', '暮霞紫岚，松亭晚渡'),
  yuxie('yuxie', '雨歇青苔', '雨后松亭，翠竹清波'),
  yunhe('yunhe', '云壑孤亭', '云海叠峦，烟波孤亭'),
  daishan('daishan', '黛山听雨', '黛紫远峰，疏竹细雨'),
  hefeng('hefeng', '荷风清影', '清荷晓雾，松青烟水'),
  xuefeng('xuefeng', '雪峰晴岚', '霜雪远峰，冷玉澄湖'),
  fenglin('fenglin', '枫林晚渡', '金秋暖霞，松亭清波'),
  lanqiao('lanqiao', '兰舟烟渚', '紫岚疏竹，一叶孤舟'),
  // 夜境（7 境）
  yueying('yueying', '霜月墨湖', '星月沉潭，墨蓝夜湖'),
  tingyue('tingyue', '月照孤亭', '星夜孤亭，松影寒波'),
  xinghe('xinghe', '碧落星河', '碧月星河，静夜青潭'),
  yeyu('yeyu', '夜雨听湖', '清冽靛蓝，微雨静水'),
  zhuyue('zhuyue', '月映清波', '清蓝夜湖，素月含波'),
  ziwei('ziwei', '紫微星夜', '靛紫星河，夜山静湖'),
  hanjiang('hanjiang', '寒江灯火', '暮亭夜波，暖灯微澜');

  const LakeBackdropStyle(this.storageKey, this.label, this.subtitle);

  final String storageKey;
  final String label;
  final String subtitle;

  /// 是否属于夜境深色画卷
  bool get isNocturnal =>
      this == LakeBackdropStyle.yueying ||
      this == LakeBackdropStyle.tingyue ||
      this == LakeBackdropStyle.xinghe ||
      this == LakeBackdropStyle.yeyu ||
      this == LakeBackdropStyle.zhuyue ||
      this == LakeBackdropStyle.ziwei ||
      this == LakeBackdropStyle.hanjiang;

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

  static List<LakeBackdropStyle> get dayScenes => values
      .where((s) => s != LakeBackdropStyle.auto && !s.isNocturnal)
      .toList();

  static List<LakeBackdropStyle> get nightScenes =>
      values.where((s) => s.isNocturnal).toList();
}

/// 白天模式 5 套主题预设
enum DayThemePreset {
  qinglan(
    storageKey: 'qinglan',
    label: '青岚墨蓝',
    subtitle: '宋画青黛 · 澄澈清润',
    primary: Color(0xFF2B5B8A),
    secondary: Color(0xFF4E7CA6),
    tertiary: Color(0xFF8BB2D6),
    surfaceBase: Color(0xFFC8D8E7),
    defaultBackdrop: LakeBackdropStyle.qinglan,
  ),
  songyan(
    storageKey: 'songyan',
    label: '烟波松青',
    subtitle: '青瓷竹影 · 静水微澜',
    primary: Color(0xFF216873),
    secondary: Color(0xFF438B96),
    tertiary: Color(0xFF84BCC4),
    surfaceBase: Color(0xFFC5DBE0),
    defaultBackdrop: LakeBackdropStyle.songyan,
  ),
  muxia(
    storageKey: 'muxia',
    label: '暮岚暖霞',
    subtitle: '靛青暮色 · 晚亭微暖',
    primary: Color(0xFF395580),
    secondary: Color(0xFFB36F45),
    tertiary: Color(0xFFD6A47E),
    surfaceBase: Color(0xFFD3D6E2),
    defaultBackdrop: LakeBackdropStyle.muxia,
  ),
  fenglin(
    storageKey: 'fenglin',
    label: '秋水晴金',
    subtitle: '琥珀暖光 · 温润宣纸',
    primary: Color(0xFF735533),
    secondary: Color(0xFFA17B4E),
    tertiary: Color(0xFFD4B589),
    surfaceBase: Color(0xFFDFD8CC),
    defaultBackdrop: LakeBackdropStyle.fenglin,
  ),
  daishan(
    storageKey: 'daishan',
    label: '黛紫听雨',
    subtitle: '暮山紫岚 · 疏雨沉静',
    primary: Color(0xFF504B86),
    secondary: Color(0xFF7671AE),
    tertiary: Color(0xFFA9A5D4),
    surfaceBase: Color(0xFFD2D2E4),
    defaultBackdrop: LakeBackdropStyle.daishan,
  );

  const DayThemePreset({
    required this.storageKey,
    required this.label,
    required this.subtitle,
    required this.primary,
    required this.secondary,
    required this.tertiary,
    required this.surfaceBase,
    required this.defaultBackdrop,
  });

  final String storageKey;
  final String label;
  final String subtitle;
  final Color primary;
  final Color secondary;
  final Color tertiary;
  final Color surfaceBase;
  final LakeBackdropStyle defaultBackdrop;

  static DayThemePreset fromKey(String? key) {
    for (final item in DayThemePreset.values) {
      if (item.storageKey == key) return item;
    }
    return DayThemePreset.qinglan;
  }
}

/// 黑夜模式 5 套主题预设
enum NightThemePreset {
  yueying(
    storageKey: 'yueying',
    label: '霜月墨蓝',
    subtitle: '静夜星月 · 沉静蓝调',
    primary: Color(0xFF7BB0E8),
    secondary: Color(0xFF9AC5F2),
    tertiary: Color(0xFFE5AE4E),
    deepBg: Color(0xFF0A1324),
    surfaceBg: Color(0xFF122036),
    surfaceElevated: Color(0xFF192B45),
    defaultBackdrop: LakeBackdropStyle.yueying,
  ),
  xinghe(
    storageKey: 'xinghe',
    label: '星河澄蓝',
    subtitle: '澄澈钴蓝 · 星月映湖',
    primary: Color(0xFF72B4F2),
    secondary: Color(0xFF9ACDF8),
    tertiary: Color(0xFF94BEEB),
    deepBg: Color(0xFF07152B),
    surfaceBg: Color(0xFF102442),
    surfaceElevated: Color(0xFF183257),
    defaultBackdrop: LakeBackdropStyle.xinghe,
  ),
  zhuyue(
    storageKey: 'zhuyue',
    label: '月映清波',
    subtitle: '晴夜浅蓝 · 素月含波',
    primary: Color(0xFF82B8EC),
    secondary: Color(0xFFA6CEF5),
    tertiary: Color(0xFF99BBE0),
    deepBg: Color(0xFF08172E),
    surfaceBg: Color(0xFF122745),
    surfaceElevated: Color(0xFF1B365C),
    defaultBackdrop: LakeBackdropStyle.zhuyue,
  ),
  ziwei(
    storageKey: 'ziwei',
    label: '紫微星夜',
    subtitle: '紫岚夜空 · 温润微光',
    primary: Color(0xFFAFA2EB),
    secondary: Color(0xFFCBC2F5),
    tertiary: Color(0xFFE6B58A),
    deepBg: Color(0xFF0E0D24),
    surfaceBg: Color(0xFF181736),
    surfaceElevated: Color(0xFF22214A),
    defaultBackdrop: LakeBackdropStyle.ziwei,
  ),
  hanjiang(
    storageKey: 'hanjiang',
    label: '寒江灯火',
    subtitle: '孤亭微灯 · 暖金映波',
    primary: Color(0xFFD8A86C),
    secondary: Color(0xFFE6C291),
    tertiary: Color(0xFF7FA8D6),
    deepBg: Color(0xFF0A1322),
    surfaceBg: Color(0xFF142033),
    surfaceElevated: Color(0xFF1D2C45),
    defaultBackdrop: LakeBackdropStyle.hanjiang,
  );

  const NightThemePreset({
    required this.storageKey,
    required this.label,
    required this.subtitle,
    required this.primary,
    required this.secondary,
    required this.tertiary,
    required this.deepBg,
    required this.surfaceBg,
    required this.surfaceElevated,
    required this.defaultBackdrop,
  });

  final String storageKey;
  final String label;
  final String subtitle;
  final Color primary;
  final Color secondary;
  final Color tertiary;
  final Color deepBg;
  final Color surfaceBg;
  final Color surfaceElevated;
  final LakeBackdropStyle defaultBackdrop;

  static NightThemePreset fromKey(String? key) {
    for (final item in NightThemePreset.values) {
      if (item.storageKey == key) return item;
    }
    return NightThemePreset.yueying;
  }
}

/// 主题模式与湖景画卷状态管理器
class ThemeProvider with ChangeNotifier {
  ThemeMode _themeMode = ThemeMode.light;
  DayThemePreset _dayTheme = DayThemePreset.qinglan;
  NightThemePreset _nightTheme = NightThemePreset.yueying;
  LakeBackdropStyle _backdropStyle = LakeBackdropStyle.auto;
  bool _hasUserOverride = false;

  ThemeMode get themeMode => _themeMode;
  DayThemePreset get dayTheme => _dayTheme;
  NightThemePreset get nightTheme => _nightTheme;
  LakeBackdropStyle get backdropStyle => _backdropStyle;
  bool get isDarkMode => _themeMode == ThemeMode.dark;

  String get currentThemeLabel =>
      isDarkMode ? _nightTheme.label : _dayTheme.label;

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
    if (_hasUserOverride) return;
    final isDark = _readBoolCompat(prefs, 'isDarkMode');
    _themeMode = isDark ? ThemeMode.dark : ThemeMode.light;
    _dayTheme = DayThemePreset.fromKey(prefs.getString('dayThemePreset'));
    _nightTheme = NightThemePreset.fromKey(prefs.getString('nightThemePreset'));
    _backdropStyle =
        LakeBackdropStyle.fromKey(prefs.getString('lakeBackdropStyle'));
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _hasUserOverride = true;
    if (_themeMode == mode) return;
    _themeMode = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('isDarkMode', _themeMode == ThemeMode.dark);
    notifyListeners();
  }

  Future<void> toggleTheme() async {
    await setThemeMode(
      _themeMode == ThemeMode.light ? ThemeMode.dark : ThemeMode.light,
    );
  }

  Future<void> setDayTheme(DayThemePreset preset,
      {bool switchToLight = true}) async {
    _hasUserOverride = true;
    _dayTheme = preset;
    if (switchToLight) {
      _themeMode = ThemeMode.light;
    }
    // 切换主题时，若用户之前锁定的是夜境画卷，则恢复随境流转以匹配新主题
    if (_backdropStyle.isNocturnal) {
      _backdropStyle = LakeBackdropStyle.auto;
    }
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('dayThemePreset', preset.storageKey);
    await prefs.setBool('isDarkMode', _themeMode == ThemeMode.dark);
    await prefs.setString('lakeBackdropStyle', _backdropStyle.storageKey);
  }

  Future<void> setNightTheme(NightThemePreset preset,
      {bool switchToDark = true}) async {
    _hasUserOverride = true;
    _nightTheme = preset;
    if (switchToDark) {
      _themeMode = ThemeMode.dark;
    }
    // 切换黑夜主题时，若之前锁定的是昼境画卷，则恢复随境流转以匹配夜境主题
    if (_backdropStyle != LakeBackdropStyle.auto &&
        !_backdropStyle.isNocturnal) {
      _backdropStyle = LakeBackdropStyle.auto;
    }
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('nightThemePreset', preset.storageKey);
    await prefs.setBool('isDarkMode', _themeMode == ThemeMode.dark);
    await prefs.setString('lakeBackdropStyle', _backdropStyle.storageKey);
  }

  Future<void> setBackdropStyle(LakeBackdropStyle style) async {
    _hasUserOverride = true;
    if (_backdropStyle == style) return;
    _backdropStyle = style;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('lakeBackdropStyle', style.storageKey);
    notifyListeners();
  }
}
