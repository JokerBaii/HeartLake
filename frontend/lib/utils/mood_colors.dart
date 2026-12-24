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

  /// 明暗模式自适应正文/标题色，确保暗色背景下不出现低对比度深色字
  Color adaptiveTextColor(Brightness brightness) {
    if (brightness == Brightness.dark) {
      return const Color(0xFFE6F1F5);
    }
    return textColor;
  }

  /// 明暗模式自适应强调色（暗色下略提亮，亮色下保持沉稳可读）
  Color adaptiveAccentColor(Brightness brightness) {
    if (brightness == Brightness.dark) {
      return Color.lerp(primary, Colors.white, 0.25) ?? primary;
    }
    return iconColor;
  }

  /// 明暗模式自适应柔光底色（用于标签和情绪提示条）
  Color adaptiveTintColor(Brightness brightness) {
    return primary.withValues(alpha: brightness == Brightness.dark ? 0.18 : 0.11);
  }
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

  /// 情绪色彩映射表（澄澈湖蓝系和谐低饱和色板）
  static const Map<MoodType, MoodColorConfig> _colorConfigs = {
    // 开心 - 暖阳杏橙
    MoodType.happy: MoodColorConfig(
      primary: Color(0xFFE8925A),
      gradientStart: Color(0xFFFFF8F2),
      gradientEnd: Color(0xFFFCE8D8),
      lakeColor: Color(0xFFF2BE98),
      rippleColor: Color(0xFFE8925A),
      textColor: Color(0xFF4A3123),
      iconColor: Color(0xFFCC723A),
      cardColor: Color(0xFFFFF7F0),
      name: '开心',
      description: '阳光灿烂的心情',
      icon: Icons.wb_sunny_outlined,
    ),

    // 平静 - 澄澈湖蓝
    MoodType.calm: MoodColorConfig(
      primary: Color(0xFF3B82D6),
      gradientStart: Color(0xFFF2F7FE),
      gradientEnd: Color(0xFFDCEBFC),
      lakeColor: Color(0xFF83B3EE),
      rippleColor: Color(0xFF3B82D6),
      textColor: Color(0xFF17365C),
      iconColor: Color(0xFF2868BA),
      cardColor: Color(0xFFF0F6FE),
      name: '平静',
      description: '内心安宁',
      icon: Icons.water_outlined,
    ),

    // 悲伤 - 雾霭深蓝
    MoodType.sad: MoodColorConfig(
      primary: Color(0xFF5B7399),
      gradientStart: Color(0xFFF1F4F9),
      gradientEnd: Color(0xFFDDE5F0),
      lakeColor: Color(0xFF889EBF),
      rippleColor: Color(0xFF5B7399),
      textColor: Color(0xFF223148),
      iconColor: Color(0xFF475F85),
      cardColor: Color(0xFFF2F5FA),
      name: '悲伤',
      description: '需要温暖的陪伴',
      icon: Icons.water_drop_outlined,
    ),

    // 焦虑 - 静谧淡紫
    MoodType.anxious: MoodColorConfig(
      primary: Color(0xFF8B7CC8),
      gradientStart: Color(0xFFF6F4FC),
      gradientEnd: Color(0xFFE6E1F7),
      lakeColor: Color(0xFFB0A4E0),
      rippleColor: Color(0xFF8B7CC8),
      textColor: Color(0xFF32275C),
      iconColor: Color(0xFF7060B0),
      cardColor: Color(0xFFF6F4FC),
      name: '焦虑',
      description: '心中有些许不安',
      icon: Icons.air_rounded,
    ),

    // 愤怒 - 柔珊瑚红
    MoodType.angry: MoodColorConfig(
      primary: Color(0xFFD46A6A),
      gradientStart: Color(0xFFFDF4F4),
      gradientEnd: Color(0xFFF6DEDE),
      lakeColor: Color(0xFFE39999),
      rippleColor: Color(0xFFD46A6A),
      textColor: Color(0xFF592222),
      iconColor: Color(0xFFB84E4E),
      cardColor: Color(0xFFFDF4F4),
      name: '愤怒',
      description: '需要释放的情绪',
      icon: Icons.local_fire_department_outlined,
    ),

    // 惊喜 - 晨光暖金
    MoodType.surprised: MoodColorConfig(
      primary: Color(0xFFDFA442),
      gradientStart: Color(0xFFFFFAF0),
      gradientEnd: Color(0xFFF9ECCC),
      lakeColor: Color(0xFFECC57A),
      rippleColor: Color(0xFFDFA442),
      textColor: Color(0xFF523C10),
      iconColor: Color(0xFFC08624),
      cardColor: Color(0xFFFFFAF0),
      name: '惊喜',
      description: '意外的喜悦',
      icon: Icons.auto_awesome_outlined,
    ),

    // 迷茫 - 浅靛蓝
    MoodType.confused: MoodColorConfig(
      primary: Color(0xFF6C82B5),
      gradientStart: Color(0xFFF3F5FA),
      gradientEnd: Color(0xFFE0E6F3),
      lakeColor: Color(0xFF94A7D1),
      rippleColor: Color(0xFF6C82B5),
      textColor: Color(0xFF243154),
      iconColor: Color(0xFF53699E),
      cardColor: Color(0xFFF3F5FA),
      name: '迷茫',
      description: '寻找方向中',
      icon: Icons.cloud_outlined,
    ),

    // 中性 - 晴空浅蓝
    MoodType.neutral: MoodColorConfig(
      primary: Color(0xFF5694E8),
      gradientStart: Color(0xFFF5F8FC),
      gradientEnd: Color(0xFFE4EFFC),
      lakeColor: Color(0xFF8AB8F2),
      rippleColor: Color(0xFF5694E8),
      textColor: Color(0xFF1D3961),
      iconColor: Color(0xFF3A79CC),
      cardColor: Color(0xFFF2F7FE),
      name: '中性',
      description: '平常的一天',
      icon: Icons.blur_circular_rounded,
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
