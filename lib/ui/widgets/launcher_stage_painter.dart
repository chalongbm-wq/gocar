import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/launcher_config.dart';

/// Paints the atmospheric Launcher sky backdrop:
/// - City Day (soft blue skyline silhouette matching the light reference dashboard)
/// - Aurora Night (emerald Northern Lights + glowing Moon + stars matching the dark reference)
/// - Sunset Drive (warm twilight + setting sun + mountains)
/// - Cyber Neon (synthwave glow horizon)
class LauncherBackdropPainter extends CustomPainter {
  const LauncherBackdropPainter({
    required this.backdrop,
    required this.isDarkTheme,
    required this.ambientPhase,
    required this.glowColor,
    required this.speedKmh,
  });

  final LauncherBackdrop backdrop;
  final bool isDarkTheme;
  final double ambientPhase;
  final Color glowColor;
  final double speedKmh;

  LauncherBackdrop get _effectiveBackdrop {
    if (backdrop != LauncherBackdrop.autoDayNight) {
      return backdrop;
    }
    return isDarkTheme ? LauncherBackdrop.auroraNight : LauncherBackdrop.cityDay;
  }

  @override
  void paint(Canvas canvas, Size size) {
    switch (_effectiveBackdrop) {
      case LauncherBackdrop.cityDay:
        _paintCityDay(canvas, size);
      case LauncherBackdrop.auroraNight:
        _paintAuroraNight(canvas, size);
      case LauncherBackdrop.sunsetDrive:
        _paintSunsetDrive(canvas, size);
      case LauncherBackdrop.cyberNeon:
        _paintCyberNeon(canvas, size);
      case LauncherBackdrop.autoDayNight:
        _paintCityDay(canvas, size);
    }
  }

  void _paintCityDay(Canvas canvas, Size size) {
    final Rect full = Offset.zero & size;
    final Paint bg = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          Color(0xFFB8C7D9),
          Color(0xFFD5DFEB),
          Color(0xFFE7EDF4),
          Color(0xFFD2DCE7),
        ],
        stops: <double>[0.0, 0.40, 0.72, 1.0],
      ).createShader(full);
    canvas.drawRect(full, bg);

    // Architectural city skyline silhouette
    final double horizonY = size.height * 0.56;
    final Paint skylineFar = Paint()
      ..color = const Color(0xFF8EA1B7).withValues(alpha: 0.28);
    final Paint skylineNear = Paint()
      ..color = const Color(0xFF7A8FA7).withValues(alpha: 0.20);

    const List<double> heights = <double>[
      0.13, 0.21, 0.11, 0.27, 0.18, 0.24, 0.12, 0.29, 0.17, 0.23, 0.15, 0.26,
      0.13, 0.20, 0.28, 0.16, 0.21, 0.12, 0.24, 0.16,
    ];
    final double colW = size.width / heights.length;
    for (int i = 0; i < heights.length; i++) {
      final double bH = size.height * heights[i];
      canvas.drawRect(
        Rect.fromLTWH(i * colW - 2, horizonY - bH, colW + 3, bH + 12),
        i.isEven ? skylineFar : skylineNear,
      );
    }

    // Soft studio mist horizon blend
    final Paint mist = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          const Color(0xFFE7EDF4).withValues(alpha: 0.0),
          const Color(0xFFE7EDF4).withValues(alpha: 0.94),
          const Color(0xFFD4DEE9),
        ],
      ).createShader(
        Rect.fromLTWH(0, horizonY - 38, size.width, size.height - horizonY + 38),
      );
    canvas.drawRect(
      Rect.fromLTWH(0, horizonY - 38, size.width, size.height - horizonY + 38),
      mist,
    );
  }

  void _paintAuroraNight(Canvas canvas, Size size) {
    final Rect full = Offset.zero & size;
    final Paint bg = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          Color(0xFF030B0F),
          Color(0xFF051A1E),
          Color(0xFF030B0E),
          Color(0xFF020508),
        ],
        stops: <double>[0.0, 0.35, 0.65, 1.0],
      ).createShader(full);
    canvas.drawRect(full, bg);

    // Animated Northern Lights Aurora ribbons
    final double wave = math.sin(ambientPhase * math.pi * 2);
    for (int i = 0; i < 3; i++) {
      final double offset = i * 0.28;
      final Path ribbon = Path();
      final double baseY = size.height * (0.16 + i * 0.085);
      ribbon.moveTo(0, baseY);
      for (double x = 0; x <= size.width; x += size.width / 12) {
        final double nx = x / size.width;
        final double y = baseY +
            math.sin((nx * 3.2 + ambientPhase * 2 + offset) * math.pi) * 24 +
            wave * 9;
        ribbon.lineTo(x, y);
      }
      ribbon.lineTo(size.width, 0);
      ribbon.lineTo(0, 0);
      ribbon.close();

      final Color auroraColor = i == 0
          ? glowColor.withValues(alpha: 0.24)
          : (i == 1
              ? const Color(0xFF14B8A6).withValues(alpha: 0.16)
              : const Color(0xFF38BDF8).withValues(alpha: 0.10));

      final Paint auroraPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            auroraColor.withValues(alpha: 0.0),
            auroraColor,
            auroraColor.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height * 0.50))
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18);
      canvas.drawPath(ribbon, auroraPaint);
    }

    // Glowing Full Moon
    final Offset moonCenter = Offset(size.width * 0.56, size.height * 0.17);
    final double moonR = math.min(size.width, size.height) * 0.032;
    canvas.drawCircle(
      moonCenter,
      moonR * 2.5,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.14)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16),
    );
    canvas.drawCircle(
      moonCenter,
      moonR,
      Paint()..color = const Color(0xFFE2E8F0),
    );

    // Subtle twinkling stars
    final Paint starPaint = Paint()..color = Colors.white;
    for (int i = 0; i < 24; i++) {
      final double sx = ((i * 73.13) % 100) / 100 * size.width;
      final double sy = ((i * 37.7) % 44) / 100 * size.height;
      final double twinkle =
          0.32 + 0.55 * (0.5 + 0.5 * math.sin(ambientPhase * math.pi * 2 + i));
      starPaint.color = Colors.white.withValues(alpha: twinkle);
      canvas.drawCircle(Offset(sx, sy), (i % 3 == 0) ? 1.5 : 1.0, starPaint);
    }
  }

  void _paintSunsetDrive(Canvas canvas, Size size) {
    final Rect full = Offset.zero & size;
    final Paint bg = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          Color(0xFF1E1B4B),
          Color(0xFF6D28D9),
          Color(0xFFEA580C),
          Color(0xFF180C1F),
        ],
        stops: <double>[0.0, 0.34, 0.58, 1.0],
      ).createShader(full);
    canvas.drawRect(full, bg);

    final Offset sunCenter = Offset(size.width * 0.5, size.height * 0.44);
    final double sunR = math.min(size.width, size.height) * 0.13;
    canvas.drawCircle(
      sunCenter,
      sunR * 1.9,
      Paint()
        ..color = const Color(0xFFFDBA74).withValues(alpha: 0.25)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 26),
    );
    canvas.drawCircle(
      sunCenter,
      sunR,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[Color(0xFFFEF08A), Color(0xFFFB923C)],
        ).createShader(Rect.fromCircle(center: sunCenter, radius: sunR)),
    );

    final Path mtn = Path()
      ..moveTo(0, size.height * 0.58)
      ..lineTo(size.width * 0.16, size.height * 0.46)
      ..lineTo(size.width * 0.34, size.height * 0.55)
      ..lineTo(size.width * 0.56, size.height * 0.47)
      ..lineTo(size.width * 0.78, size.height * 0.54)
      ..lineTo(size.width * 0.92, size.height * 0.45)
      ..lineTo(size.width, size.height * 0.56)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(mtn, Paint()..color = const Color(0xFF13091B));
  }

  void _paintCyberNeon(Canvas canvas, Size size) {
    final Rect full = Offset.zero & size;
    final Paint bg = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          Color(0xFF050514),
          Color(0xFF0F1035),
          Color(0xFF08071A),
        ],
      ).createShader(full);
    canvas.drawRect(full, bg);

    final double horizonY = size.height * 0.52;
    final Paint gridPaint = Paint()
      ..color = glowColor.withValues(alpha: 0.16)
      ..strokeWidth = 1.0;

    for (int i = -6; i <= 6; i++) {
      final double topX = size.width * 0.5 + i * (size.width * 0.06);
      final double botX = size.width * 0.5 + i * (size.width * 0.22);
      canvas.drawLine(
        Offset(topX, horizonY),
        Offset(botX, size.height),
        gridPaint,
      );
    }
    final double scroll = (ambientPhase * (1 + speedKmh / 20)) % 1.0;
    for (int r = 0; r < 6; r++) {
      final double t = (r + scroll) / 6.0;
      final double y = horizonY + (size.height - horizonY) * (t * t);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
  }

  @override
  bool shouldRepaint(covariant LauncherBackdropPainter oldDelegate) {
    return oldDelegate.backdrop != backdrop ||
        oldDelegate.isDarkTheme != isDarkTheme ||
        oldDelegate.ambientPhase != ambientPhase ||
        oldDelegate.glowColor != glowColor ||
        (oldDelegate.speedKmh - speedKmh).abs() > 1.0;
  }
}

/// Paints a TRUE 3D perspective-tilted showroom compass turntable (`ry = rx * 0.34`)
/// that keeps exact 3D floor proportions on EVERY screen size (Portrait iPhone,
/// Landscape CarPlay/Android Auto, iPad) — never flattening into a wall circle!
class CompassRing3DPainter extends CustomPainter {
  const CompassRing3DPainter({
    required this.headingDegrees,
    required this.isDarkSurface,
    required this.glowColor,
    required this.speedKmh,
    required this.motionPhase,
    required this.showHeadlightBeam,
  });

  final double headingDegrees;
  final bool isDarkSurface;
  final Color glowColor;
  final double speedKmh;
  final double motionPhase;
  final bool showHeadlightBeam;

  @override
  void paint(Canvas canvas, Size size) {
    // Strictly lock 3D perspective ratio (rx : ry ≈ 2.9 : 1) so it ALWAYS looks
    // like a sleek tilted 3D floor turntable under the vehicle's tires!
    final double rx = math.min(size.width * 0.46, size.height * 1.18);
    final double ry = rx * 0.34;
    final Offset center = Offset(size.width * 0.5, size.height * 0.72);
    final Rect oval = Rect.fromCenter(
      center: center,
      width: rx * 2,
      height: ry * 2,
    );

    // 1. Turntable ambient floor glow / spotlight
    final double speedPulse =
        speedKmh > 2.0 ? (0.08 * math.sin(motionPhase * math.pi * 6)) : 0.0;
    final Paint floorGlow = Paint()
      ..shader = RadialGradient(
        colors: isDarkSurface
            ? <Color>[
                glowColor.withValues(alpha: (0.48 + speedPulse).clamp(0.2, 0.7)),
                glowColor.withValues(alpha: 0.16),
                Colors.transparent,
              ]
            : <Color>[
                const Color(0xFF64748B).withValues(alpha: 0.20),
                const Color(0xFF94A3B8).withValues(alpha: 0.08),
                Colors.transparent,
              ],
        stops: const <double>[0.0, 0.58, 1.0],
      ).createShader(oval);
    canvas.drawOval(oval, floorGlow);

    // 2. Soft grounded contact shadow right beneath tires/paws
    canvas.drawOval(
      Rect.fromCenter(
        center: center.translate(0, -ry * 0.04),
        width: rx * 1.32,
        height: ry * 0.72,
      ),
      Paint()
        ..color = Colors.black.withValues(alpha: isDarkSurface ? 0.62 : 0.24)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
    );

    // 3. Outer glowing 3D turntable ring
    if (isDarkSurface) {
      canvas.drawOval(
        oval,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6.5
          ..color = glowColor.withValues(alpha: 0.34)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
      );
    }
    canvas.drawOval(
      oval,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = isDarkSurface ? 2.2 : 1.7
        ..color = isDarkSurface
            ? glowColor.withValues(alpha: 0.88)
            : const Color(0xFF334155).withValues(alpha: 0.72),
    );

    // Inner bevel ring
    canvas.drawOval(
      Rect.fromCenter(center: center, width: rx * 1.76, height: ry * 1.76),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..color = isDarkSurface
            ? glowColor.withValues(alpha: 0.24)
            : const Color(0xFF475569).withValues(alpha: 0.26),
    );

    // 4. 72 compass ticks rotated smoothly by live GPS heading
    final double headingRad = -headingDegrees * math.pi / 180.0;
    final Paint tickPaint = Paint()..strokeCap = StrokeCap.round;

    for (int i = 0; i < 72; i++) {
      final double a = (i * 5.0 * math.pi / 180.0) + headingRad;
      final bool major = i % 9 == 0;
      final bool mid = i % 3 == 0;
      final double innerFactor = major ? 0.86 : (mid ? 0.91 : 0.95);

      final Offset outer = Offset(
        center.dx + rx * math.cos(a),
        center.dy + ry * math.sin(a),
      );
      final Offset inner = Offset(
        center.dx + rx * innerFactor * math.cos(a),
        center.dy + ry * innerFactor * math.sin(a),
      );
      tickPaint
        ..strokeWidth = major ? 2.0 : 1.0
        ..color = isDarkSurface
            ? (major
                ? glowColor.withValues(alpha: 0.95)
                : Colors.white.withValues(alpha: 0.30))
            : (major
                ? const Color(0xFF1E293B).withValues(alpha: 0.82)
                : const Color(0xFF475569).withValues(alpha: 0.34));
      canvas.drawLine(inner, outer, tickPaint);
    }

    // 5. Cardinal labels around the tilted 3D perimeter
    const List<String> labels = <String>[
      'N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW',
    ];
    for (int i = 0; i < labels.length; i++) {
      final double a = (i * 45.0 * math.pi / 180.0) + headingRad;
      final bool isCardinal = i % 2 == 0;
      final Offset pos = Offset(
        center.dx + rx * 0.78 * math.cos(a),
        center.dy + ry * 0.74 * math.sin(a),
      );
      // Fade rear-edge labels gently for real 3D depth perception!
      final double depthAlpha = (0.48 + 0.52 * ((math.sin(a) + 1) / 2)).clamp(0.35, 1.0);
      final TextPainter tp = TextPainter(
        text: TextSpan(
          text: labels[i],
          style: TextStyle(
            fontSize: isCardinal ? 12 : 9.5,
            fontWeight: isCardinal ? FontWeight.w800 : FontWeight.w600,
            color: labels[i] == 'N'
                ? (isDarkSurface ? glowColor : const Color(0xFF0284C7))
                    .withValues(alpha: depthAlpha)
                : (isDarkSurface
                    ? Colors.white.withValues(alpha: depthAlpha * (isCardinal ? 0.9 : 0.6))
                    : const Color(0xFF1E293B)
                        .withValues(alpha: depthAlpha * (isCardinal ? 0.88 : 0.58))),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, pos - Offset(tp.width / 2, tp.height / 2));
    }

    // 6. Soft LED headlight glow beam in night/driving mode for vehicles
    if (showHeadlightBeam && (isDarkSurface || speedKmh > 3.0)) {
      final Offset beamOrigin = Offset(center.dx + rx * 0.55, center.dy - ry * 0.45);
      final Path cone = Path()
        ..moveTo(beamOrigin.dx, beamOrigin.dy - 8)
        ..lineTo(size.width * 1.02, beamOrigin.dy - 36)
        ..lineTo(size.width * 1.02, beamOrigin.dy + 34)
        ..lineTo(beamOrigin.dx, beamOrigin.dy + 10)
        ..close();
      canvas.drawPath(
        cone,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: <Color>[
              const Color(0xFFE0F2FE).withValues(alpha: isDarkSurface ? 0.30 : 0.14),
              Colors.transparent,
            ],
          ).createShader(Rect.fromLTWH(beamOrigin.dx, beamOrigin.dy - 38, size.width * 0.32, 76)),
      );
    }

    // 7. Dynamic road speed streaks sweeping beneath turntable while driving
    if (speedKmh > 2.5) {
      final double intensity = (speedKmh / 85.0).clamp(0.25, 1.0);
      final Paint streakPaint = Paint()
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round;
      for (int i = 0; i < 6; i++) {
        final double p =
            (motionPhase * (1.4 + intensity * 1.8) + i * 0.17) % 1.0;
        final double y = center.dy - ry * 0.65 + i * (ry * 0.34);
        final double startX = size.width * (1.0 - p);
        final double len = 26 + intensity * 52;
        final double fade = (1.0 - (p - 0.5).abs() * 2).clamp(0.0, 1.0);
        streakPaint.color = (isDarkSurface ? glowColor : const Color(0xFF0284C7))
            .withValues(alpha: fade * 0.38);
        canvas.drawLine(Offset(startX, y), Offset(startX + len, y), streakPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CompassRing3DPainter oldDelegate) {
    return (oldDelegate.headingDegrees - headingDegrees).abs() > 0.2 ||
        oldDelegate.isDarkSurface != isDarkSurface ||
        oldDelegate.glowColor != glowColor ||
        oldDelegate.motionPhase != motionPhase ||
        oldDelegate.showHeadlightBeam != showHeadlightBeam ||
        (oldDelegate.speedKmh - speedKmh).abs() > 0.5;
  }
}
