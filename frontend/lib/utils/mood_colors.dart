// 情绪色彩映射系统

library;

import 'package:flutter/material.dart';

/// 情绪类型枚举（产品统一 8 种）
enum MoodType {
  happy, // 开心
  calm, // 平静
  sad, // 悲伤
  anxious, // 焦虑
  angry, // 愤怒
  surprised, // 惊喜
  confused, // 迷茫
  neutral, // 中性（默认）
}

/// 情绪色彩配置
class MoodColorConfig {
  /// 主色调
  final Color primary;

  /// 背景渐变起始色
  final Color gradientStart;

  /// 背景渐变结束色
  final Color gradientEnd;

  /// 湖面颜色
  final Color lakeColor;

  /// 粒子/波纹颜色
  final Color rippleColor;

  /// 文字颜色
  final Color textColor;

  /// 图标颜色
  final Color iconColor;

  /// 卡片背景色
  final Color cardColor;

  /// 情绪名称
  final String name;

  /// 情绪描述
  final String description;

  /// 情绪图标
  final IconData icon;

  const MoodColorConfig({
    required this.primary,
    required this.gradientStart,
    required this.gradientEnd,
    required this.lakeColor,
    required this.rippleColor,
    required this.textColor,
    required this.iconColor,
    required this.cardColor,
    required this.name,
    required this.description,
    required this.icon,
  });
}

/// 情绪色彩管理器
///
/// 将情绪类型映射为完整的视觉配色方案（主色、渐变、湖面色、文字色等），
/// 支持从字符串名称、情感分数推断情绪类型，
/// 并提供创建背景渐变和湖面渐变的便捷方法。
class MoodColors {
  /// 显式情绪优先，缺少情绪和分数时由调用方决定空状态。
  static MoodType? resolve(String? mood, double? score) {
    if (mood != null) return fromString(mood);
    return score == null ? null : fromSentimentScore(score);
  }

  MoodColors._();

  /// 情绪色彩映射表
  static const Map<MoodType, MoodColorConfig> _colorConfigs = {
    // 开心 - 暖橙色系，充满阳光与活力
    MoodType.happy: MoodColorConfig(
      primary: Color(0xFFFF8A65),
      gradientStart: Color(0xFFFFF8E1),
      gradientEnd: Color(0xFFFFE0B2),
      lakeColor: Color(0xFFFFCC80),
      rippleColor: Color(0xFFFFAB40),
      textColor: Color(0xFF5D4037),
      iconColor: Color(0xFFFF6D00),
      cardColor: Color(0xFFFFF3E0),
      name: '开心',
      description: '阳光灿烂的心情',
      icon: Icons.sentiment_very_satisfied,
    ),

    // 平静 - 淡蓝绿色系，宁静祥和
    MoodType.calm: MoodColorConfig(
      primary: Color(0xFF26A69A),
      gradientStart: Color(0xFFE0F7FA),
      gradientEnd: Color(0xFFB2DFDB),
      lakeColor: Color(0xFF80CBC4),
      rippleColor: Color(0xFF4DB6AC),
      textColor: Color(0xFF004D40),
      iconColor: Color(0xFF00897B),
      cardColor: Color(0xFFE0F2F1),
      name: '平静',
      description: '内心安宁',
      icon: Icons.spa,
    ),

    // 悲伤 - 深蓝灰色系，静谧沉思
    MoodType.sad: MoodColorConfig(
      primary: Color(0xFF78909C),
      gradientStart: Color(0xFFCFD8DC),
      gradientEnd: Color(0xFF90A4AE),
      lakeColor: Color(0xFF607D8B),
      rippleColor: Color(0xFF546E7A),
      textColor: Color(0xFF37474F),
      iconColor: Color(0xFF455A64),
      cardColor: Color(0xFFECEFF1),
      name: '悲伤',
      description: '需要温暖的陪伴',
      icon: Icons.sentiment_dissatisfied,
    ),

    // 焦虑 - 浅紫色系，带有不安感
    MoodType.anxious: MoodColorConfig(
      primary: Color(0xFFBA68C8),
      gradientStart: Color(0xFFF3E5F5),
      gradientEnd: Color(0xFFE1BEE7),
      lakeColor: Color(0xFFCE93D8),
      rippleColor: Color(0xFFAB47BC),
      textColor: Color(0xFF4A148C),
      iconColor: Color(0xFF8E24AA),
      cardColor: Color(0xFFFCE4EC),
      name: '焦虑',
      description: '心中有些许不安',
      icon: Icons.psychology,
    ),

    // 愤怒 - 暗红色系，压抑的火焰
    MoodType.angry: MoodColorConfig(
      primary: Color(0xFFE57373),
      gradientStart: Color(0xFFFFEBEE),
      gradientEnd: Color(0xFFFFCDD2),
      lakeColor: Color(0xFFEF9A9A),
      rippleColor: Color(0xFFEF5350),
      textColor: Color(0xFFB71C1C),
      iconColor: Color(0xFFD32F2F),
      cardColor: Color(0xFFFFF5F5),
      name: '愤怒',
      description: '需要释放的情绪',
      icon: Icons.sentiment_very_dissatisfied,
    ),

    // 惊喜 - 金黄色系，闪耀的光芒
    MoodType.surprised: MoodColorConfig(
      primary: Color(0xFFFFD54F),
      gradientStart: Color(0xFFFFFDE7),
      gradientEnd: Color(0xFFFFF9C4),
      lakeColor: Color(0xFFFFEB3B),
      rippleColor: Color(0xFFFFC107),
      textColor: Color(0xFFF57F17),
      iconColor: Color(0xFFFFB300),
      cardColor: Color(0xFFFFFBE8),
      name: '惊喜',
      description: '意外的喜悦',
      icon: Icons.celebration,
    ),

    // 迷茫 - 淡紫蓝色系，朦胧的雾气
    MoodType.confused: MoodColorConfig(
      primary: Color(0xFF9FA8DA),
      gradientStart: Color(0xFFE8EAF6),
      gradientEnd: Color(0xFFC5CAE9),
      lakeColor: Color(0xFF7986CB),
      rippleColor: Color(0xFF5C6BC0),
      textColor: Color(0xFF283593),
      iconColor: Color(0xFF3949AB),
      cardColor: Color(0xFFF0F1F8),
      name: '迷茫',
      description: '寻找方向中',
      icon: Icons.help_outline,
    ),

    // 中性 - 标准蓝色系
    MoodType.neutral: MoodColorConfig(
      primary: Color(0xFF64B5F6),
      gradientStart: Color(0xFFFFFDF5),
      gradientEnd: Color(0xFFE3F2FD),
      lakeColor: Color(0xFF42A5F5),
      rippleColor: Color(0xFF2196F3),
      textColor: Color(0xFF1565C0),
      iconColor: Color(0xFF1976D2),
      cardColor: Color(0xFFF5F9FF),
      name: '中性',
      description: '平常的一天',
      icon: Icons.sentiment_neutral,
    ),
  };

  /// 获取情绪色彩配置
  static MoodColorConfig getConfig(MoodType mood) {
    return _colorConfigs[mood] ?? _colorConfigs[MoodType.neutral]!;
  }

  /// 根据字符串获取情绪类型
  ///
  /// 支持英文枚举名和中文别名（如 '开心'、'快乐'、'高兴' 均映射到 happy），
  /// 无法识别时返回 [MoodType.neutral]。
  static MoodType fromString(String? mood) {
    if (mood == null || mood.isEmpty) return MoodType.neutral;

    switch (mood.toLowerCase()) {
      case 'happy':
      case 'joy':
      case 'love':
      case 'happiness':
      case '开心':
      case '快乐':
      case '高兴':
        return MoodType.happy;
      case 'calm':
      case 'peaceful':
      case 'serene':
      case '平静':
      case '安宁':
      case '宁静':
        return MoodType.calm;
      case 'sad':
      case 'sadness':
      case '悲伤':
      case '忧伤':
      case '难过':
      case '伤心':
      case 'lonely':
      case '孤独':
      case '寂寞':
        return MoodType.sad;
      case 'anxious':
      case 'fear':
      case 'fearful':
      case 'stressed':
      case 'worried':
      case '焦虑':
      case '担忧':
      case '紧张':
        return MoodType.anxious;
      case 'angry':
      case 'anger':
      case '愤怒':
      case '生气':
        return MoodType.angry;
      case 'surprised':
      case 'surprise':
      case '惊喜':
      case '惊讶':
        return MoodType.surprised;
      case 'confused':
      case 'uncertain':
      case '迷茫':
      case '困惑':
        return MoodType.confused;
      case 'hopeful':
      case '希望':
      case '期待':
      case '平和':
      case '祥和':
        return MoodType.calm;
      case 'grateful':
      case 'gratitude':
      case '感恩':
      case '感激':
        return MoodType.happy;
      default:
        return MoodType.neutral;
    }
  }

  /// 根据情感分数推断情绪类型
  ///
  /// [score] 范围 -1.0 到 1.0，负数为消极，正数为积极。
  /// 按阈值分段映射：happy > calm > neutral > confused > sad > angry。
  static MoodType fromSentimentScore(double score) {
    if (score >= 0.6) return MoodType.happy;
    if (score >= 0.3) return MoodType.calm;
    if (score >= 0.0) return MoodType.neutral;
    if (score >= -0.3) return MoodType.confused;
    if (score >= -0.6) return MoodType.sad;
    return MoodType.angry;
  }

  /// 获取产品当前支持的情绪类型（单一来源）
  static const List<MoodType> supportedMoods = [
    MoodType.happy,
    MoodType.calm,
    MoodType.sad,
    MoodType.anxious,
    MoodType.angry,
    MoodType.surprised,
    MoodType.confused,
    MoodType.neutral,
  ];

  /// 后端接口统一使用的情绪字符串（与 supportedMoods 一一对应）
  static const List<String> supportedMoodKeys = [
    'happy',
    'calm',
    'sad',
    'anxious',
    'angry',
    'surprised',
    'confused',
    'neutral',
    'hopeful',
    'grateful',
    'lonely',
  ];

  /// 获取所有可用的情绪类型
  static List<MoodType> get allMoods => List.unmodifiable(supportedMoods);

  /// 创建情绪背景渐变
  static LinearGradient createGradient(
    MoodType mood, {
    AlignmentGeometry begin = Alignment.topCenter,
    AlignmentGeometry end = Alignment.bottomCenter,
  }) {
    final config = getConfig(mood);
    return LinearGradient(
      begin: begin,
      end: end,
      colors: [
        config.gradientStart,
        config.gradientEnd,
      ],
    );
  }

  /// 创建完整的湖面渐变（天空 -> 水面过渡 -> 湖底）
  ///
  /// 五段式渐变，模拟从天空到湖底的自然过渡效果。
  static LinearGradient createLakeGradient(MoodType mood) {
    final config = getConfig(mood);
    return LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        config.gradientStart,
        config.gradientEnd,
        config.lakeColor.withValues(alpha: 0.6),
        config.lakeColor,
        config.lakeColor.withValues(alpha: 0.8),
      ],
      stops: const [0.0, 0.35, 0.45, 0.7, 1.0],
    );
  }
}
