// 兼容封装层：统一映射到心湖双层分层矢量图标系统（无笨重外框与塑料反光）
//
// 依据 Apple HIG (`sf-symbols.md`, `icons.md`, `toolbars.md`) 与 `frontend-design`：
// 列表与功能行直接呈现光学对齐的双层分层矢量符号，由外层宣纸分组承担结构容器，不再给每个图标套方框。

import 'package:flutter/material.dart';
import 'lake_symbol.dart';

class LakeGlyphColors {
  LakeGlyphColors._();

  static const Color indigo = LakeSymbolColors.indigo;
  static const Color celadon = LakeSymbolColors.celadon;
  static const Color jade = LakeSymbolColors.jade;
  static const Color amber = LakeSymbolColors.amber;
  static const Color vermilion = LakeSymbolColors.vermilion;
  static const Color violet = LakeSymbolColors.violet;
  static const Color coral = LakeSymbolColors.coral;
  static const Color slate = LakeSymbolColors.slate;
}

/// 无冗余外框的光学居中双层分层图标容器（保持既有调用签名兼容）
class LakeIconBadge extends StatelessWidget {
  final IconData? icon;
  final LakeSymbolKind? symbol;
  final Color color;
  final double size;
  final double? iconSize;
  final bool isCircle;

  const LakeIconBadge({
    super.key,
    this.icon,
    this.symbol,
    required this.color,
    this.size = 34,
    this.iconSize,
    this.isCircle = false,
  });

  LakeSymbolKind? _inferSymbol(IconData? data) {
    if (symbol != null) return symbol;
    if (data == null) return null;
    if (data == Icons.calendar_month_rounded || data == Icons.calendar_month_outlined) {
      return LakeSymbolKind.calendar;
    }
    if (data == Icons.auto_graph_rounded || data == Icons.show_chart_rounded) {
      return LakeSymbolKind.trend;
    }
    if (data == Icons.grid_view_rounded) return LakeSymbolKind.heatmap;
    if (data == Icons.water_rounded || data == Icons.water_outlined || data == Icons.water_drop_rounded) {
      return LakeSymbolKind.ripple;
    }
    if (data == Icons.lightbulb_rounded || data == Icons.lightbulb_outline_rounded) {
      return LakeSymbolKind.lamp;
    }
    if (data == Icons.volunteer_activism_rounded || data == Icons.volunteer_activism_outlined) {
      return LakeSymbolKind.guardian;
    }
    if (data == Icons.spa_rounded || data == Icons.spa_outlined) {
      return LakeSymbolKind.harbor;
    }
    if (data == Icons.psychology_rounded || data == Icons.psychology_outlined) {
      return LakeSymbolKind.consult;
    }
    if (data == Icons.palette_rounded || data == Icons.palette_outlined) {
      return LakeSymbolKind.scroll;
    }
    if (data == Icons.settings_rounded || data == Icons.settings_outlined) {
      return LakeSymbolKind.settings;
    }
    if (data == Icons.public_rounded) return LakeSymbolKind.eyePublic;
    if (data == Icons.visibility_off_rounded || data == Icons.visibility_off_outlined) {
      return LakeSymbolKind.eyeHidden;
    }
    if (data == Icons.notifications_rounded || data == Icons.notifications_outlined) {
      return LakeSymbolKind.bell;
    }
    if (data == Icons.shield_rounded || data == Icons.shield_outlined) {
      return LakeSymbolKind.shield;
    }
    if (data == Icons.devices_rounded ||
        data == Icons.devices_outlined ||
        data == Icons.smartphone_rounded ||
        data == Icons.phone_iphone_rounded ||
        data == Icons.tablet_mac_rounded ||
        data == Icons.laptop_mac_rounded ||
        data == Icons.language_rounded) {
      return LakeSymbolKind.devices;
    }
    if (data == Icons.system_update_rounded) return LakeSymbolKind.update;
    if (data == Icons.help_rounded || data == Icons.help_outline_rounded) {
      return LakeSymbolKind.help;
    }
    if (data == Icons.mail_rounded || data == Icons.mail_outline_rounded) {
      return LakeSymbolKind.mail;
    }
    if (data == Icons.phone_in_talk_rounded || data == Icons.phone_in_talk_outlined) {
      return LakeSymbolKind.phone;
    }
    if (data == Icons.article_rounded || data == Icons.article_outlined) {
      return LakeSymbolKind.article;
    }
    if (data == Icons.download_rounded) return LakeSymbolKind.download;
    if (data == Icons.pause_circle_rounded || data == Icons.pause_circle_outline_rounded) {
      return LakeSymbolKind.pause;
    }
    if (data == Icons.delete_forever_rounded) return LakeSymbolKind.trash;
    if (data == Icons.photo_library_rounded) return LakeSymbolKind.photo;
    if (data == Icons.photo_camera_rounded) return LakeSymbolKind.camera;
    if (data == Icons.video_library_rounded) return LakeSymbolKind.video;
    if (data == Icons.videocam_rounded) return LakeSymbolKind.camcorder;
    if (data == Icons.mic_rounded) return LakeSymbolKind.voice;
    if (data == Icons.auto_awesome_rounded) return LakeSymbolKind.lakeGod;
    if (data == Icons.sailing_rounded || data == Icons.sailing_outlined) {
      return LakeSymbolKind.lake;
    }
    if (data == Icons.chat_bubble_rounded || data == Icons.chat_bubble_outline_rounded) {
      return LakeSymbolKind.consult;
    }
    if (data == Icons.person_rounded || data == Icons.person_outline_rounded) {
      return LakeSymbolKind.friends;
    }
    if (data == Icons.radio_button_checked_rounded) {
      return LakeSymbolKind.resonance;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final adaptiveColor = LakeSymbolColors.adaptive(context, color);
    final resolvedSymbol = _inferSymbol(icon);
    final glyphSize = iconSize ?? (size * 0.84).clamp(26.0, 34.0);

    return SizedBox(
      width: size,
      height: size,
      child: Center(
        child: resolvedSymbol != null
            ? LakeSymbol(
                resolvedSymbol,
                size: glyphSize,
                color: adaptiveColor,
                hierarchical: true,
              )
            : Icon(
                icon ?? Icons.circle,
                size: glyphSize * 0.9,
                color: adaptiveColor,
              ),
      ),
    );
  }
}

/// 底部导航栏选中态（Apple HIG Liquid Glass Tab Bar：极简半透墨晕胶囊 + 双层分层专属图标）
class LakeNavSelectedGlyph extends StatelessWidget {
  final IconData? icon;
  final LakeSymbolKind? symbol;
  final Color? color;

  const LakeNavSelectedGlyph({
    super.key,
    this.icon,
    this.symbol,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = color ?? Theme.of(context).colorScheme.primary;

    return Container(
      width: 50,
      height: 34,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(17),
        color: accent.withValues(alpha: isDark ? 0.22 : 0.13),
      ),
      child: Center(
        child: symbol != null
            ? LakeSymbol(
                symbol!,
                size: 26,
                color: accent,
                hierarchical: true,
              )
            : Icon(
                icon ?? Icons.circle,
                size: 24,
                color: accent,
              ),
      ),
    );
  }
}
