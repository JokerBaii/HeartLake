// 心湖专属双层分层矢量图标库（Apple SF Symbols Hierarchical/Palette + 宋韵水墨意象）
//
// 严格遵循：
// - Apple HIG `sf-symbols.md › Rendering modes`：主层（100% 墨彩）+ 次层（28%–34% 浅染透色）构建自然层次与材质厚度，无需笨重外框与塑料反光；
// - Apple HIG `icons.md › Best practices`：24x24 光学网格、80% 有效画幅、统一圆润线端与视觉重心；
// - `frontend-design`：扎根「心湖」本身意象（纸舟、心灯、卷轴、涟漪、月影、风铃、荷瓣）。

import 'dart:math' as math;
import 'package:flutter/material.dart';

enum LakeSymbolKind {
  // 底部五导航
  lake,        // 观湖：静水纸舟
  resonance,   // 共鸣：双层同心水波与星露
  throwStone,  // 投石：微石落水涟漪
  friends,     // 好友：前后叠影旅人
  reflection,  // 倒影：弯月映湖

  // 倒影与心绪
  calendar,    // 心绪印记 / 日历
  trend,       // 情绪趋势：山水墨线
  heatmap,     // 情绪热力图：素雅四格
  ripple,      // 我的涟漪：双层水滴

  // 守护与关怀
  lamp,        // 灯火计划：宋韵莲花心灯
  guardian,    // 守护者：叠瓣护心盾
  harbor,      // 安全港湾：宁静港湾叶舟
  consult,     // 心理咨询：双层柔云对话

  // 外观与系统
  scroll,      // 主题与画卷：展开山水卷轴
  settings,    // 设置：极简双滑杆
  eyePublic,   // 公开身份：清朗明眸
  eyeHidden,   // 匿名身份：云雾遮眸
  bell,        // 消息通知：清雅风铃
  shield,      // 隐私与安全：双层安盾
  devices,     // 登录设备：叠影手机与终端
  update,      // 检查更新：清风回环
  help,        // 帮助与反馈：问答素圆
  mail,        // 联系我们：纸笺信封
  lakeGod,     // 湖神：月星微光
  filter,      // 心情筛选：三弦细调
  phone,       // 心理热线：听筒微弧
  article,     // 阅读支持：折页书卷
  download,    // 导出数据：落笺向下
  pause,       // 停用账号：静息双竖
  trash,       // 永久删除：克制清除

  // 聊天富媒体
  photo,       // 相册图片：山水画片
  camera,      // 拍摄照片：镜头方匣
  video,       // 选择视频：画片播映
  camcorder,   // 拍摄视频：录影镜头
  voice,       // 语音消息：清音话筒
}

/// 宋韵矿彩层次色板（亮/暗自适应）
class LakeSymbolColors {
  LakeSymbolColors._();

  static const Color indigo = Color(0xFF2B5B8A);
  static const Color celadon = Color(0xFF286E78);
  static const Color jade = Color(0xFF2F785D);
  static const Color amber = Color(0xFFB57C2E);
  static const Color vermilion = Color(0xFFB5493A);
  static const Color violet = Color(0xFF5E5898);
  static const Color coral = Color(0xFFB86352);
  static const Color slate = Color(0xFF4A627A);

  static Color adaptive(BuildContext context, Color base) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (!isDark) return base;
    return Color.lerp(base, const Color(0xFFEAF4FF), 0.36)!;
  }
}

/// 双层分层矢量图标（无冗余方框，直接融入宣纸与液态玻璃表面）
class LakeSymbol extends StatelessWidget {
  final LakeSymbolKind kind;
  final double size;
  final Color? color;
  final Color? secondaryColor;

  /// 是否启用双层浅染层次（导航未选中态可设为 false 呈纯单色克制形态）
  final bool hierarchical;

  const LakeSymbol(
    this.kind, {
    super.key,
    this.size = 24,
    this.color,
    this.secondaryColor,
    this.hierarchical = true,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = color ?? Theme.of(context).colorScheme.primary;
    final secondary = secondaryColor ??
        primary.withValues(alpha: hierarchical ? (isDark ? 0.34 : 0.24) : 0.16);

    return RepaintBoundary(
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _LakeSymbolPainter(
            kind: kind,
            primary: primary,
            secondary: secondary,
          ),
        ),
      ),
    );
  }
}

class _LakeSymbolPainter extends CustomPainter {
  final LakeSymbolKind kind;
  final Color primary;
  final Color secondary;

  const _LakeSymbolPainter({
    required this.kind,
    required this.primary,
    required this.secondary,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    canvas.save();
    canvas.scale(s, s);

    final fillSec = Paint()
      ..color = secondary
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    final fillPri = Paint()
      ..color = primary
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    final strokePri = Paint()
      ..color = primary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.75
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    final strokeThin = Paint()
      ..color = primary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.45
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    switch (kind) {
      case LakeSymbolKind.lake:
        // 静水一叶纸舟：底层柔水波 + 上层折纸轻舟
        final waterFill = Path()
          ..moveTo(2.5, 16.5)
          ..quadraticBezierTo(7.5, 14.3, 12.0, 16.2)
          ..quadraticBezierTo(16.5, 18.0, 21.5, 15.8)
          ..lineTo(21.5, 19.6)
          ..quadraticBezierTo(16.5, 21.3, 12.0, 19.8)
          ..quadraticBezierTo(7.5, 18.2, 2.5, 20.0)
          ..close();
        canvas.drawPath(waterFill, fillSec);
        // 纸舟帆与船身
        final sail = Path()
          ..moveTo(12.2, 4.2)
          ..lineTo(17.6, 12.8)
          ..lineTo(6.4, 12.8)
          ..close();
        canvas.drawPath(sail, fillSec);
        final hull = Path()
          ..moveTo(4.6, 12.6)
          ..lineTo(19.4, 12.6)
          ..lineTo(16.6, 15.8)
          ..lineTo(7.4, 15.8)
          ..close();
        canvas.drawPath(hull, fillPri);
        canvas.drawLine(const Offset(12.2, 4.5), const Offset(12.2, 12.6), strokeThin);
        canvas.drawLine(const Offset(12.2, 4.5), const Offset(17.4, 12.5), strokeThin);
        final wave = Path()
          ..moveTo(3.2, 18.8)
          ..quadraticBezierTo(7.8, 17.0, 12.0, 18.6)
          ..quadraticBezierTo(16.2, 20.2, 20.8, 18.4);
        canvas.drawPath(wave, strokeThin);
        break;

      case LakeSymbolKind.resonance:
        // 双层水波共鸣 + 中心微露
        canvas.drawCircle(const Offset(12, 12), 9.2, fillSec);
        canvas.drawArc(
          Rect.fromCircle(center: const Offset(12, 12), radius: 8.6),
          -math.pi * 0.78,
          math.pi * 1.48,
          false,
          strokeThin,
        );
        canvas.drawArc(
          Rect.fromCircle(center: const Offset(12, 12), radius: 5.2),
          math.pi * 0.12,
          math.pi * 1.45,
          false,
          strokePri,
        );
        canvas.drawCircle(const Offset(12, 12), 2.2, fillPri);
        break;

      case LakeSymbolKind.throwStone:
        // 圆润心石轻落水面激起柔波
        final ripple = Rect.fromCenter(
            center: const Offset(12, 17.2), width: 17.6, height: 5.4);
        canvas.drawOval(ripple, fillSec);
        canvas.drawArc(ripple, 0.15, math.pi - 0.3, false, strokeThin);
        final stone = RRect.fromRectAndRadius(
          Rect.fromCenter(center: const Offset(12, 10.6), width: 11.4, height: 8.4),
          const Radius.circular(5.5),
        );
        canvas.drawRRect(stone, fillPri);
        // 石面细微光痕
        canvas.drawArc(
          Rect.fromCenter(center: const Offset(10.8, 9.5), width: 5.2, height: 3.4),
          math.pi * 1.05,
          math.pi * 0.65,
          false,
          Paint()
            ..color = Colors.white.withValues(alpha: 0.55)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2
            ..strokeCap = StrokeCap.round,
        );
        break;

      case LakeSymbolKind.friends:
        // 前后叠影双人（Apple SF Symbols person.2.fill 分层质感）
        // 后排旅人（浅染）
        canvas.drawCircle(const Offset(15.6, 8.2), 2.9, fillSec);
        final backBody = Path()
          ..moveTo(11.6, 18.8)
          ..quadraticBezierTo(11.8, 13.6, 15.8, 13.6)
          ..quadraticBezierTo(19.8, 13.6, 20.6, 18.8)
          ..close();
        canvas.drawPath(backBody, fillSec);
        // 前排旅人（实墨）
        canvas.drawCircle(const Offset(9.2, 8.6), 3.3, fillPri);
        final frontBody = Path()
          ..moveTo(3.6, 19.6)
          ..quadraticBezierTo(4.0, 13.6, 9.2, 13.6)
          ..quadraticBezierTo(14.4, 13.6, 14.8, 19.6)
          ..close();
        canvas.drawPath(frontBody, fillPri);
        break;

      case LakeSymbolKind.reflection:
        // 弯月映静水（倒影）
        final waterRect =
            Rect.fromCenter(center: const Offset(12, 17.6), width: 16.5, height: 5.4);
        canvas.drawOval(waterRect, fillSec);
        // 弯月
        final moonOuter = Path()
          ..addOval(Rect.fromCircle(center: const Offset(11.6, 9.2), radius: 5.3));
        final moonCut = Path()
          ..addOval(Rect.fromCircle(center: const Offset(14.2, 7.6), radius: 4.5));
        final crescent =
            Path.combine(PathOperation.difference, moonOuter, moonCut);
        canvas.drawPath(crescent, fillPri);
        // 水面三道倒影细波
        canvas.drawLine(const Offset(6.5, 16.6), const Offset(17.5, 16.6), strokeThin);
        canvas.drawLine(const Offset(8.8, 19.2), const Offset(15.2, 19.2), strokeThin);
        break;

      case LakeSymbolKind.calendar:
        // 心绪印记：宣纸月历 + 心波曲线
        final body = RRect.fromRectAndRadius(
            const Rect.fromLTWH(3.4, 5.2, 17.2, 15.4), const Radius.circular(4.2));
        canvas.drawRRect(body, fillSec);
        final header = RRect.fromRectAndCorners(
          const Rect.fromLTWH(3.4, 5.2, 17.2, 4.6),
          topLeft: const Radius.circular(4.2),
          topRight: const Radius.circular(4.2),
        );
        canvas.drawRRect(header, fillPri);
        canvas.drawLine(const Offset(8.2, 3.2), const Offset(8.2, 6.2), strokePri);
        canvas.drawLine(const Offset(15.8, 3.2), const Offset(15.8, 6.2), strokePri);
        final wave = Path()
          ..moveTo(6.6, 15.6)
          ..cubicTo(9.2, 12.2, 11.4, 17.8, 14.0, 14.0)
          ..quadraticBezierTo(15.6, 12.2, 17.4, 14.4);
        canvas.drawPath(wave, strokePri);
        break;

      case LakeSymbolKind.trend:
        // 情绪趋势：远山曲线与峰顶星点
        final area = Path()
          ..moveTo(3.2, 18.8)
          ..lineTo(3.2, 15.4)
          ..cubicTo(6.4, 14.6, 8.2, 10.0, 11.2, 11.6)
          ..cubicTo(14.0, 13.0, 16.2, 6.6, 20.6, 7.6)
          ..lineTo(20.6, 18.8)
          ..close();
        canvas.drawPath(area, fillSec);
        final line = Path()
          ..moveTo(3.4, 15.4)
          ..cubicTo(6.4, 14.6, 8.2, 10.0, 11.2, 11.6)
          ..cubicTo(14.0, 13.0, 16.2, 6.6, 20.4, 7.6);
        canvas.drawPath(line, strokePri);
        canvas.drawCircle(const Offset(20.0, 7.6), 2.1, fillPri);
        break;

      case LakeSymbolKind.heatmap:
        // 情绪热力图：浓淡错落四方格
        canvas.drawRRect(
            RRect.fromRectAndRadius(const Rect.fromLTWH(3.6, 3.6, 7.2, 7.2),
                const Radius.circular(2.4)),
            fillPri);
        canvas.drawRRect(
            RRect.fromRectAndRadius(const Rect.fromLTWH(13.2, 3.6, 7.2, 7.2),
                const Radius.circular(2.4)),
            fillSec);
        canvas.drawRRect(
            RRect.fromRectAndRadius(const Rect.fromLTWH(3.6, 13.2, 7.2, 7.2),
                const Radius.circular(2.4)),
            fillSec);
        canvas.drawRRect(
            RRect.fromRectAndRadius(const Rect.fromLTWH(13.2, 13.2, 7.2, 7.2),
                const Radius.circular(2.4)),
            fillPri);
        break;

      case LakeSymbolKind.ripple:
        // 我的涟漪：双层清露水滴 + 底部轻漪
        final drop = Path()
          ..moveTo(12.0, 3.2)
          ..cubicTo(12.0, 3.2, 17.8, 10.0, 17.8, 14.2)
          ..arcToPoint(const Offset(6.2, 14.2),
              radius: const Radius.circular(5.8))
          ..cubicTo(6.2, 10.0, 12.0, 3.2, 12.0, 3.2)
          ..close();
        canvas.drawPath(drop, fillSec);
        final innerDrop = Path()
          ..moveTo(12.0, 6.6)
          ..cubicTo(12.0, 6.6, 15.5, 11.0, 15.5, 13.8)
          ..arcToPoint(const Offset(8.5, 13.8),
              radius: const Radius.circular(3.5))
          ..cubicTo(8.5, 11.0, 12.0, 6.6, 12.0, 6.6)
          ..close();
        canvas.drawPath(innerDrop, fillPri);
        canvas.drawArc(
          Rect.fromCenter(center: const Offset(12, 19.4), width: 14.0, height: 3.6),
          0.1,
          math.pi - 0.2,
          false,
          strokeThin,
        );
        break;

      case LakeSymbolKind.lamp:
        // 灯火计划：宋韵纸灯笼 / 暖光心灯
        canvas.drawCircle(const Offset(12, 12.2), 7.8, fillSec);
        final lantern = RRect.fromRectAndRadius(
            Rect.fromCenter(center: const Offset(12, 12.2), width: 10.4, height: 11.6),
            const Radius.circular(5.2));
        canvas.drawRRect(lantern, fillPri);
        // 内部暖芯光晕
        canvas.drawCircle(
          const Offset(12, 12.2),
          2.2,
          Paint()..color = Colors.white.withValues(alpha: 0.78),
        );
        // 灯顶提梁与灯穗
        canvas.drawLine(const Offset(12, 3.2), const Offset(12, 6.2), strokePri);
        canvas.drawLine(const Offset(9.2, 6.4), const Offset(14.8, 6.4), strokePri);
        canvas.drawLine(const Offset(9.6, 18.0), const Offset(14.4, 18.0), strokeThin);
        canvas.drawLine(const Offset(12, 18.2), const Offset(12, 21.0), strokeThin);
        break;

      case LakeSymbolKind.guardian:
        // 守护者：温润护盾 + 内心瓣
        final shield = Path()
          ..moveTo(12.0, 3.0)
          ..lineTo(19.2, 6.0)
          ..lineTo(19.2, 11.8)
          ..cubicTo(19.2, 16.5, 15.8, 19.8, 12.0, 21.2)
          ..cubicTo(8.2, 19.8, 4.8, 16.5, 4.8, 11.8)
          ..lineTo(4.8, 6.0)
          ..close();
        canvas.drawPath(shield, fillSec);
        canvas.drawPath(shield, strokeThin);
        // 内心形微印
        final heart = Path()
          ..moveTo(12.0, 15.6)
          ..cubicTo(9.0, 13.6, 8.2, 11.2, 9.6, 9.8)
          ..cubicTo(10.6, 8.8, 11.7, 9.4, 12.0, 10.3)
          ..cubicTo(12.3, 9.4, 13.4, 8.8, 14.4, 9.8)
          ..cubicTo(15.8, 11.2, 15.0, 13.6, 12.0, 15.6)
          ..close();
        canvas.drawPath(heart, fillPri);
        break;

      case LakeSymbolKind.harbor:
        // 安全港湾：柔瓣青莲 / 庇护之叶
        final leftLeaf = Path()
          ..moveTo(12.0, 18.6)
          ..cubicTo(5.8, 18.2, 3.6, 13.0, 5.2, 8.2)
          ..cubicTo(9.2, 9.2, 11.6, 12.8, 12.0, 18.6)
          ..close();
        final rightLeaf = Path()
          ..moveTo(12.0, 18.6)
          ..cubicTo(18.2, 18.2, 20.4, 13.0, 18.8, 8.2)
          ..cubicTo(14.8, 9.2, 12.4, 12.8, 12.0, 18.6)
          ..close();
        canvas.drawPath(leftLeaf, fillSec);
        canvas.drawPath(rightLeaf, fillSec);
        final centerPetal = Path()
          ..moveTo(12.0, 4.2)
          ..cubicTo(15.6, 8.4, 15.4, 14.4, 12.0, 18.6)
          ..cubicTo(8.6, 14.4, 8.4, 8.4, 12.0, 4.2)
          ..close();
        canvas.drawPath(centerPetal, fillPri);
        canvas.drawLine(const Offset(6.2, 20.2), const Offset(17.8, 20.2), strokeThin);
        break;

      case LakeSymbolKind.consult:
        // 心理咨询：双层柔云对话气泡
        final back = RRect.fromRectAndRadius(
            const Rect.fromLTWH(9.4, 4.4, 11.4, 9.4), const Radius.circular(4.4));
        canvas.drawRRect(back, fillSec);
        final front = RRect.fromRectAndRadius(
            const Rect.fromLTWH(3.4, 8.4, 13.2, 9.8), const Radius.circular(4.8));
        canvas.drawRRect(front, fillPri);
        final tail = Path()
          ..moveTo(6.2, 17.6)
          ..lineTo(4.4, 20.6)
          ..lineTo(9.2, 18.0)
          ..close();
        canvas.drawPath(tail, fillPri);
        // 对话内两枚柔点
        final dot = Paint()..color = Colors.white.withValues(alpha: 0.85);
        canvas.drawCircle(const Offset(8.2, 13.3), 1.15, dot);
        canvas.drawCircle(const Offset(11.8, 13.3), 1.15, dot);
        break;

      case LakeSymbolKind.scroll:
        // 主题与画卷：展开宋画卷轴 + 山影落款
        final paper = RRect.fromRectAndRadius(
            const Rect.fromLTWH(5.2, 5.4, 13.6, 13.2), const Radius.circular(2.4));
        canvas.drawRRect(paper, fillSec);
        // 左右卷轴木杆
        canvas.drawRRect(
            RRect.fromRectAndRadius(
                const Rect.fromLTWH(3.0, 4.0, 2.8, 16.0), const Radius.circular(1.4)),
            fillPri);
        canvas.drawRRect(
            RRect.fromRectAndRadius(
                const Rect.fromLTWH(18.2, 4.0, 2.8, 16.0), const Radius.circular(1.4)),
            fillPri);
        // 画心山峦
        final mountain = Path()
          ..moveTo(6.4, 16.2)
          ..lineTo(10.0, 11.0)
          ..lineTo(12.6, 13.6)
          ..lineTo(15.2, 9.8)
          ..lineTo(17.6, 16.2)
          ..close();
        canvas.drawPath(mountain, fillPri);
        break;

      case LakeSymbolKind.settings:
        // 设置：极简平衡三弦滑杆
        canvas.drawLine(const Offset(4.0, 7.2), const Offset(20.0, 7.2), strokeThin);
        canvas.drawLine(const Offset(4.0, 12.0), const Offset(20.0, 12.0), strokeThin);
        canvas.drawLine(const Offset(4.0, 16.8), const Offset(20.0, 16.8), strokeThin);
        canvas.drawCircle(const Offset(9.2, 7.2), 3.1, fillSec);
        canvas.drawCircle(const Offset(9.2, 7.2), 2.0, fillPri);
        canvas.drawCircle(const Offset(15.4, 12.0), 3.1, fillSec);
        canvas.drawCircle(const Offset(15.4, 12.0), 2.0, fillPri);
        canvas.drawCircle(const Offset(10.8, 16.8), 3.1, fillSec);
        canvas.drawCircle(const Offset(10.8, 16.8), 2.0, fillPri);
        break;

      case LakeSymbolKind.eyePublic:
        final eye = Path()
          ..moveTo(2.8, 12.0)
          ..quadraticBezierTo(12.0, 4.2, 21.2, 12.0)
          ..quadraticBezierTo(12.0, 19.8, 2.8, 12.0)
          ..close();
        canvas.drawPath(eye, fillSec);
        canvas.drawCircle(const Offset(12.0, 12.0), 3.4, fillPri);
        canvas.drawPath(eye, strokeThin);
        break;

      case LakeSymbolKind.eyeHidden:
        final eye = Path()
          ..moveTo(2.8, 12.0)
          ..quadraticBezierTo(12.0, 4.6, 21.2, 12.0)
          ..quadraticBezierTo(12.0, 19.4, 2.8, 12.0)
          ..close();
        canvas.drawPath(eye, fillSec);
        canvas.drawCircle(const Offset(12.0, 12.0), 2.8, fillPri);
        canvas.drawLine(const Offset(4.4, 19.2), const Offset(19.6, 4.8), strokePri);
        break;

      case LakeSymbolKind.bell:
        // 清雅风铃
        final dome = Path()
          ..moveTo(12.0, 4.2)
          ..cubicTo(8.0, 4.2, 6.2, 7.4, 6.2, 12.0)
          ..lineTo(4.6, 16.6)
          ..lineTo(19.4, 16.6)
          ..lineTo(17.8, 12.0)
          ..cubicTo(17.8, 7.4, 16.0, 4.2, 12.0, 4.2)
          ..close();
        canvas.drawPath(dome, fillPri);
        canvas.drawCircle(const Offset(12.0, 18.8), 2.2, fillSec);
        canvas.drawArc(
          Rect.fromCenter(center: const Offset(12.0, 18.2), width: 4.8, height: 4.2),
          0.1,
          math.pi - 0.2,
          false,
          strokePri,
        );
        break;

      case LakeSymbolKind.shield:
        final shield = Path()
          ..moveTo(12.0, 3.0)
          ..lineTo(19.2, 6.0)
          ..lineTo(19.2, 12.0)
          ..cubicTo(19.2, 16.6, 15.8, 19.8, 12.0, 21.2)
          ..cubicTo(8.2, 19.8, 4.8, 16.6, 4.8, 12.0)
          ..lineTo(4.8, 6.0)
          ..close();
        canvas.drawPath(shield, fillSec);
        canvas.drawPath(shield, strokePri);
        final check = Path()
          ..moveTo(8.8, 12.2)
          ..lineTo(11.1, 14.5)
          ..lineTo(15.4, 9.8);
        canvas.drawPath(check, strokePri);
        break;

      case LakeSymbolKind.devices:
        // 叠影终端（Apple iphone.and.ipad 分层感）
        final back = RRect.fromRectAndRadius(
            const Rect.fromLTWH(3.4, 5.2, 12.8, 10.6), const Radius.circular(2.4));
        canvas.drawRRect(back, fillSec);
        canvas.drawLine(const Offset(6.2, 18.2), const Offset(12.8, 18.2), strokeThin);
        final phone = RRect.fromRectAndRadius(
            const Rect.fromLTWH(13.2, 8.6, 7.4, 11.8), const Radius.circular(2.2));
        canvas.drawRRect(phone, fillPri);
        canvas.drawLine(
          const Offset(15.6, 18.2),
          const Offset(18.2, 18.2),
          Paint()
            ..color = Colors.white.withValues(alpha: 0.78)
            ..strokeWidth = 1.3
            ..strokeCap = StrokeCap.round,
        );
        break;

      case LakeSymbolKind.update:
        canvas.drawCircle(const Offset(12, 12), 8.2, fillSec);
        canvas.drawArc(
          Rect.fromCircle(center: const Offset(12, 12), radius: 6.8),
          -math.pi * 0.72,
          math.pi * 1.55,
          false,
          strokePri,
        );
        final arrow = Path()
          ..moveTo(15.8, 4.8)
          ..lineTo(18.2, 7.6)
          ..lineTo(14.5, 8.6);
        canvas.drawPath(arrow, strokePri);
        break;

      case LakeSymbolKind.help:
        canvas.drawCircle(const Offset(12, 12), 8.8, fillSec);
        final q = Path()
          ..moveTo(9.4, 9.4)
          ..cubicTo(9.4, 7.4, 11.0, 6.6, 12.2, 6.6)
          ..cubicTo(13.8, 6.6, 14.8, 7.6, 14.8, 9.0)
          ..cubicTo(14.8, 10.6, 12.0, 11.2, 12.0, 13.4);
        canvas.drawPath(q, strokePri);
        canvas.drawCircle(const Offset(12.0, 16.8), 1.25, fillPri);
        break;

      case LakeSymbolKind.mail:
        final env = RRect.fromRectAndRadius(
            const Rect.fromLTWH(3.4, 5.8, 17.2, 12.4), const Radius.circular(3.2));
        canvas.drawRRect(env, fillSec);
        canvas.drawRRect(env, strokeThin);
        final flap = Path()
          ..moveTo(4.2, 7.0)
          ..lineTo(12.0, 13.0)
          ..lineTo(19.8, 7.0);
        canvas.drawPath(flap, strokePri);
        break;

      case LakeSymbolKind.lakeGod:
        // 湖神：四芒星芒 + 伴月微星
        final star = Path()
          ..moveTo(12.0, 3.2)
          ..quadraticBezierTo(12.4, 11.4, 20.4, 12.0)
          ..quadraticBezierTo(12.4, 12.6, 12.0, 20.8)
          ..quadraticBezierTo(11.6, 12.6, 3.6, 12.0)
          ..quadraticBezierTo(11.6, 11.4, 12.0, 3.2)
          ..close();
        canvas.drawPath(star, fillPri);
        canvas.drawCircle(const Offset(17.8, 6.2), 2.1, fillSec);
        canvas.drawCircle(const Offset(17.8, 6.2), 1.0, fillPri);
        break;

      case LakeSymbolKind.filter:
        canvas.drawLine(const Offset(4.2, 7.2), const Offset(19.8, 7.2), strokePri);
        canvas.drawLine(const Offset(6.8, 12.0), const Offset(17.2, 12.0), strokePri);
        canvas.drawLine(const Offset(9.8, 16.8), const Offset(14.2, 16.8), strokePri);
        break;

      case LakeSymbolKind.phone:
        canvas.drawCircle(const Offset(12, 12), 8.6, fillSec);
        final receiver = Path()
          ..moveTo(8.4, 7.6)
          ..lineTo(10.4, 9.8)
          ..quadraticBezierTo(9.2, 11.6, 12.4, 14.8)
          ..lineTo(14.6, 13.6)
          ..lineTo(16.6, 15.8)
          ..quadraticBezierTo(15.2, 18.2, 12.4, 17.0)
          ..cubicTo(8.2, 15.0, 6.4, 10.6, 8.4, 7.6)
          ..close();
        canvas.drawPath(receiver, fillPri);
        break;

      case LakeSymbolKind.article:
        final doc = RRect.fromRectAndRadius(
            const Rect.fromLTWH(5.0, 3.6, 14.0, 16.8), const Radius.circular(3.0));
        canvas.drawRRect(doc, fillSec);
        canvas.drawLine(const Offset(8.4, 9.0), const Offset(15.6, 9.0), strokePri);
        canvas.drawLine(const Offset(8.4, 12.6), const Offset(15.6, 12.6), strokeThin);
        canvas.drawLine(const Offset(8.4, 16.0), const Offset(12.8, 16.0), strokeThin);
        break;

      case LakeSymbolKind.download:
        final tray = RRect.fromRectAndRadius(
            const Rect.fromLTWH(4.0, 14.2, 16.0, 5.6), const Radius.circular(2.6));
        canvas.drawRRect(tray, fillSec);
        canvas.drawLine(const Offset(12.0, 4.4), const Offset(12.0, 14.2), strokePri);
        final head = Path()
          ..moveTo(8.4, 10.8)
          ..lineTo(12.0, 14.6)
          ..lineTo(15.6, 10.8);
        canvas.drawPath(head, strokePri);
        break;

      case LakeSymbolKind.pause:
        canvas.drawCircle(const Offset(12, 12), 8.6, fillSec);
        canvas.drawLine(const Offset(9.6, 8.6), const Offset(9.6, 15.4), strokePri);
        canvas.drawLine(const Offset(14.4, 8.6), const Offset(14.4, 15.4), strokePri);
        break;

      case LakeSymbolKind.trash:
        final bin = RRect.fromRectAndRadius(
            const Rect.fromLTWH(6.2, 8.0, 11.6, 12.0), const Radius.circular(2.8));
        canvas.drawRRect(bin, fillSec);
        canvas.drawLine(const Offset(4.4, 7.2), const Offset(19.6, 7.2), strokePri);
        canvas.drawLine(const Offset(9.2, 4.6), const Offset(14.8, 4.6), strokePri);
        canvas.drawLine(const Offset(10.0, 11.0), const Offset(10.0, 16.6), strokeThin);
        canvas.drawLine(const Offset(14.0, 11.0), const Offset(14.0, 16.6), strokeThin);
        break;

      case LakeSymbolKind.photo:
        final frame = RRect.fromRectAndRadius(
            const Rect.fromLTWH(3.4, 4.8, 17.2, 14.4), const Radius.circular(3.6));
        canvas.drawRRect(frame, fillSec);
        canvas.drawCircle(const Offset(8.4, 9.2), 1.8, fillPri);
        final hills = Path()
          ..moveTo(4.2, 17.8)
          ..lineTo(9.4, 12.2)
          ..lineTo(12.6, 15.0)
          ..lineTo(16.0, 10.6)
          ..lineTo(19.8, 17.8)
          ..close();
        canvas.drawPath(hills, fillPri);
        break;

      case LakeSymbolKind.camera:
        final body = RRect.fromRectAndRadius(
            const Rect.fromLTWH(3.4, 6.8, 17.2, 12.2), const Radius.circular(3.6));
        canvas.drawRRect(body, fillSec);
        final topBump = RRect.fromRectAndRadius(
            const Rect.fromLTWH(8.4, 4.4, 7.2, 3.2), const Radius.circular(1.6));
        canvas.drawRRect(topBump, fillPri);
        canvas.drawCircle(const Offset(12.0, 13.0), 3.4, fillPri);
        canvas.drawCircle(
          const Offset(12.0, 13.0),
          1.3,
          Paint()..color = Colors.white.withValues(alpha: 0.75),
        );
        break;

      case LakeSymbolKind.video:
        final frame = RRect.fromRectAndRadius(
            const Rect.fromLTWH(3.4, 5.2, 17.2, 13.6), const Radius.circular(3.8));
        canvas.drawRRect(frame, fillSec);
        final play = Path()
          ..moveTo(10.0, 8.6)
          ..lineTo(16.0, 12.0)
          ..lineTo(10.0, 15.4)
          ..close();
        canvas.drawPath(play, fillPri);
        break;

      case LakeSymbolKind.camcorder:
        final body = RRect.fromRectAndRadius(
            const Rect.fromLTWH(3.4, 7.0, 12.2, 10.0), const Radius.circular(3.2));
        canvas.drawRRect(body, fillPri);
        final lens = Path()
          ..moveTo(15.6, 10.4)
          ..lineTo(20.4, 7.8)
          ..lineTo(20.4, 16.2)
          ..lineTo(15.6, 13.6)
          ..close();
        canvas.drawPath(lens, fillSec);
        break;

      case LakeSymbolKind.voice:
        final capsule = RRect.fromRectAndRadius(
            const Rect.fromLTWH(8.8, 3.8, 6.4, 10.4), const Radius.circular(3.2));
        canvas.drawRRect(capsule, fillPri);
        canvas.drawArc(
          Rect.fromCenter(center: const Offset(12.0, 12.6), width: 12.2, height: 10.4),
          0.1,
          math.pi - 0.2,
          false,
          strokeThin,
        );
        canvas.drawLine(const Offset(12.0, 17.8), const Offset(12.0, 20.6), strokePri);
        canvas.drawLine(const Offset(9.0, 20.6), const Offset(15.0, 20.6), strokeThin);
        break;
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LakeSymbolPainter oldDelegate) =>
      oldDelegate.kind != kind ||
      oldDelegate.primary != primary ||
      oldDelegate.secondary != secondary;
}
