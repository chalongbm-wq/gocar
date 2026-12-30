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
          Color(0xFFBAC8D8),
          Color(0xFFD6E0EB),
          Color(0xFFE7EDF4),
          Color(0xFFD4DDE8),
        ],
        stops: <double>[0.0, 0.42, 0.72, 1.0],
      ).createShader(full);
    canvas.drawRect(full, bg);

    // Subtle drifting horizon city skyline silhouette (like top reference screenshot)
    final double horizonY = size.height * 0.56;
    final Paint skylineFar = Paint()
      ..color = const Color(0xFF8FA2B8).withValues(alpha: 0.28);
    final Paint skylineNear = Paint()
      ..color = const Color(0xFF7B90A8).withValues(alpha: 0.22);

    const List<double> heights = <double>[
      0.14, 0.22, 0.11, 0.28, 0.19, 0.25, 0.12, 0.31, 0.18, 0.24, 0.15, 0.27,
      0.13, 0.21, 0.29, 0.16, 0.22, 0.12, 0.25, 0.17,
    ];
    final double colW = size.width / heights.length;
    for (int i = 0; i < heights.length; i++) {
      final double bH = size.height * heights[i];
      final Rect r = Rect.fromLTWH(
        i * colW - 2,
        horizonY - bH,
        colW + 3,
        bH + 12,
      );
      canvas.drawRect(r, i.isEven ? skylineFar : skylineNear);
    }

    // Soft bright mist band blending skyline into studio floor
    final Paint mist = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          const Color(0xFFE7EDF4).withValues(alpha: 0.0),
          const Color(0xFFE7EDF4).withValues(alpha: 0.92),
          const Color(0xFFD5DFEA),
        ],
      ).createShader(
        Rect.fromLTWH(0, horizonY - 36, size.width, size.height - horizonY + 36),
      );
    canvas.drawRect(
      Rect.fromLTWH(0, horizonY - 36, size.width, size.height - horizonY + 36),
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
          Color(0xFF05181C),
          Color(0xFF030B0E),
          Color(0xFF020508),
        ],
        stops: <double>[0.0, 0.36, 0.65, 1.0],
      ).createShader(full);
    canvas.drawRect(full, bg);

    // Animated Aurora Borealis ribbons
    final double wave = math.sin(ambientPhase * math.pi * 2);
    for (int i = 0; i < 3; i++) {
      final double offset = i * 0.28;
      final Path ribbon = Path();
      final double baseY = size.height * (0.16 + i * 0.09);
      ribbon.moveTo(0, baseY);
      for (double x = 0; x <= size.width; x += size.width / 12) {
        final double nx = x / size.width;
        final double y = baseY +
            math.sin((nx * 3.2 + ambientPhase * 2 + offset) * math.pi) * 26 +
            wave * 10;
        ribbon.lineTo(x, y);
      }
      ribbon.lineTo(size.width, 0);
      ribbon.lineTo(0, 0);
      ribbon.close();

      final Color auroraColor = i == 0
          ? glowColor.withValues(alpha: 0.24)
          : (i == 1
              ? const Color(0xFF14B8A6).withValues(alpha: 0.16)
              : const Color(0xFF38BDF8).withValues(alpha: 0.11));

      final Paint auroraPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            auroraColor.withValues(alpha: 0.0),
            auroraColor,
            auroraColor.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height * 0.52))
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18);
      canvas.drawPath(ribbon, auroraPaint);
    }

    // Glowing Moon
    final Offset moonCenter = Offset(size.width * 0.57, size.height * 0.16);
    final double moonR = math.min(size.width, size.height) * 0.036;
    canvas.drawCircle(
      moonCenter,
      moonR * 2.4,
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
    for (int i = 0; i < 26; i++) {
      final double sx = ((i * 73.13) % 100) / 100 * size.width;
      final double sy = ((i * 37.7) % 45) / 100 * size.height;
      final double twinkle =
          0.35 + 0.55 * (0.5 + 0.5 * math.sin(ambientPhase * math.pi * 2 + i));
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

    // Warm setting sun
    final Offset sunCenter = Offset(size.width * 0.5, size.height * 0.44);
    final double sunR = math.min(size.width, size.height) * 0.14;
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

    // Mountain ridge silhouette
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

    // Perspective neon grid lines below horizon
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
      final double t = ((r + scroll) / 6.0);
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

/// Paints the tilted 3D elliptical compass ring + underglow + dynamic speed streaks
/// directly matching the Car Launcher aesthetic!
class CompassRing3DPainter extends CustomPainter {
  const CompassRing3DPainter({
    required this.headingDegrees,
    required this.isDarkSurface,
    required this.glowColor,
    required this.speedKmh,
    required this.motionPhase,
  });

  final double headingDegrees;
  final bool isDarkSurface;
  final Color glowColor;
  final double speedKmh;
  final double motionPhase;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = Offset(size.width * 0.5, size.height * 0.58);
    final double rx = size.width * 0.43;
    final double ry = size.height * 0.29;
    final Rect oval = Rect.fromCenter(center: center, width: rx * 2, height: ry * 2);

    // 1. Floor spotlight / underglow
    final Paint floorGlow = Paint()
      ..shader = RadialGradient(
        colors: isDarkSurface
            ? <Color>[
                glowColor.withValues(alpha: 0.42),
                glowColor.withValues(alpha: 0.14),
                Colors.transparent,
              ]
            : <Color>[
                const Color(0xFF64748B).withValues(alpha: 0.22),
                const Color(0xFF94A3B8).withValues(alpha: 0.08),
                Colors.transparent,
              ],
        stops: const <double>[0.0, 0.55, 1.0],
      ).createShader(oval);
    canvas.drawOval(oval, floorGlow);

    // 2. Outer glowing ring
    if (isDarkSurface) {
      canvas.drawOval(
        oval,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..color = glowColor.withValues(alpha: 0.32)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      );
    }
    canvas.drawOval(
      oval,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = isDarkSurface ? 2.2 : 1.8
        ..color = isDarkSurface
            ? glowColor.withValues(alpha: 0.85)
            : const Color(0xFF475569).withValues(alpha: 0.7),
    );

    // Inner subtle ring
    final Rect innerOval = Rect.fromCenter(
      center: center,
      width: rx * 1.72,
      height: ry * 1.72,
    );
    canvas.drawOval(
      innerOval,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..color = isDarkSurface
            ? glowColor.withValues(alpha: 0.25)
            : const Color(0xFF64748B).withValues(alpha: 0.28),
    );

    // 3. 72 degree tick marks rotated by live GPS heading
    final double headingRad = -headingDegrees * math.pi / 180.0;
    final Paint tickPaint = Paint()..strokeCap = StrokeCap.round;

    for (int i = 0; i < 72; i++) {
      final double deg = i * 5.0;
      final double a = (deg * math.pi / 180.0) + headingRad;
      final bool major = i % 9 == 0;
      final bool mid = i % 3 == 0;
      final double innerFactor = major ? 0.88 : (mid ? 0.92 : 0.95);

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
                : Colors.white.withValues(alpha: 0.32))
            : (major
                ? const Color(0xFF1E293B).withValues(alpha: 0.85)
                : const Color(0xFF475569).withValues(alpha: 0.35));
      canvas.drawLine(inner, outer, tickPaint);
    }

    // 4. Cardinal / intercardinal labels (N, NE, E, SE, S, SW, W, NW)
    const List<String> labels = <String>[
      'N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW',
    ];
    for (int i = 0; i < labels.length; i++) {
      final double a = (i * 45.0 * math.pi / 180.0) + headingRad;
      final bool isCardinal = i % 2 == 0;
      final Offset pos = Offset(
        center.dx + rx * 0.78 * math.cos(a),
        center.dy + ry * 0.76 * math.sin(a),
      );
      final TextPainter tp = TextPainter(
        text: TextSpan(
          text: labels[i],
          style: TextStyle(
            fontSize: isCardinal ? 13 : 10,
            fontWeight: isCardinal ? FontWeight.w800 : FontWeight.w600,
            color: labels[i] == 'N'
                ? (isDarkSurface ? glowColor : const Color(0xFF0284C7))
                : (isDarkSurface
                    ? Colors.white.withValues(alpha: isCardinal ? 0.88 : 0.55)
                    : const Color(0xFF1E293B)
                        .withValues(alpha: isCardinal ? 0.85 : 0.55)),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, pos - Offset(tp.width / 2, tp.height / 2));
    }

    // 5. Dynamic wind / road motion streaks when moving
    if (speedKmh > 3.0) {
      final double intensity = (speedKmh / 90.0).clamp(0.2, 1.0);
      final Paint streakPaint = Paint()
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round;
      for (int i = 0; i < 6; i++) {
        final double progress = (motionPhase * (1.2 + intensity * 1.5) + i * 0.17) % 1.0;
        final double y = center.dy - ry * 0.45 + i * (ry * 0.22);
        final double startX = size.width * (1.0 - progress);
        final double len = 26 + intensity * 46;
        streakPaint.color = (isDarkSurface ? glowColor : const Color(0xFF0284C7))
            .withValues(alpha: (1.0 - (progress - 0.5).abs() * 2).clamp(0.0, 1.0) * 0.35);
        canvas.drawLine(
          Offset(startX, y),
          Offset(startX + len, y),
          streakPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant CompassRing3DPainter oldDelegate) {
    return (oldDelegate.headingDegrees - headingDegrees).abs() > 0.2 ||
        oldDelegate.isDarkSurface != isDarkSurface ||
        oldDelegate.glowColor != glowColor ||
        oldDelegate.motionPhase != motionPhase ||
        (oldDelegate.speedKmh - speedKmh).abs() > 0.5;
  }
}

/// Paints the customizable centerpiece: 4 detailed Cars (with spinning wheels,
/// headlights, suspension bounce, custom paint) OR 4 adorable Animated Animals
/// (Shiba Inu, Orange Cat, Panda, Bunny that blink, wag ears/tail, and run/hop
/// faster as driving speed increases!).
class LauncherCharacterPainter extends CustomPainter {
  const LauncherCharacterPainter({
    required this.character,
    required this.carColor,
    required this.glowColor,
    required this.isDarkSurface,
    required this.speedKmh,
    required this.wheelPhase,
    required this.ambientPhase,
    required this.tapBounce,
  });

  final LauncherCharacter character;
  final Color carColor;
  final Color glowColor;
  final bool isDarkSurface;
  final double speedKmh;
  final double wheelPhase;
  final double ambientPhase;
  final double tapBounce;

  bool get _isMoving => speedKmh >= 2.0;

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;

    // Ground contact shadow
    final double shadowStretch = 1.0 - tapBounce * 0.14;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.5, h * 0.80),
        width: w * 0.64 * shadowStretch,
        height: h * 0.11 * shadowStretch,
      ),
      Paint()
        ..color = Colors.black.withValues(alpha: isDarkSurface ? 0.58 : 0.24)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );

    canvas.save();
    if (character.isVehicle) {
      final double roadBounce = _isMoving
          ? math.sin(wheelPhase * 2.0) * (1.2 + (speedKmh / 60.0).clamp(0.0, 2.2))
          : math.sin(ambientPhase * math.pi * 2) * 0.9;
      canvas.translate(0, roadBounce - tapBounce * 14);
      _paintVehicle(canvas, size);
    } else {
      final double speedFactor = (speedKmh / 50.0).clamp(0.0, 1.4);
      final double hop = _isMoving
          ? -math.sin(wheelPhase * 2.0).abs() * (8.0 + speedFactor * 10.0)
          : math.sin(ambientPhase * math.pi * 2) * 2.0;
      final double tilt = _isMoving
          ? math.sin(wheelPhase * 2.0) * (0.04 + speedFactor * 0.03)
          : 0.0;
      canvas.translate(w * 0.5, h * 0.55 + hop - tapBounce * 18);
      canvas.rotate(tilt);
      canvas.translate(-w * 0.5, -h * 0.55);
      _paintCuteAnimal(canvas, size);
    }
    canvas.restore();
  }

  // ---------------------------------------------------------------------------
  // VEHICLES (4 models with metallic shading, headlights & spinning alloy wheels)
  // ---------------------------------------------------------------------------

  void _paintVehicle(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;

    final Color bodyTop = Color.lerp(carColor, Colors.white, 0.24)!;
    final Color bodyMid = carColor;
    final Color bodyLow = Color.lerp(carColor, const Color(0xFF0F172A), 0.28)!;
    final Paint bodyPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[bodyTop, bodyMid, bodyLow],
      ).createShader(Rect.fromLTWH(w * 0.1, h * 0.22, w * 0.8, h * 0.58));

    final Paint strokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = Colors.black.withValues(alpha: 0.22);

    final Paint glassPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[Color(0xFF334155), Color(0xFF0F172A), Color(0xFF1E293B)],
      ).createShader(Rect.fromLTWH(w * 0.2, h * 0.24, w * 0.6, h * 0.28));

    final double wheelY;
    final double wheelR;
    final double leftWheelX;
    final double rightWheelX;
    final Offset headlightPos;
    final Offset taillightPos;

    switch (character) {
      case LauncherCharacter.pickup4x4:
        // Rugged 4x4 Double-Cab Pickup Truck (inspired by dark reference screenshot!)
        wheelY = h * 0.72;
        wheelR = h * 0.135;
        leftWheelX = w * 0.28;
        rightWheelX = w * 0.74;
        headlightPos = Offset(w * 0.86, h * 0.57);
        taillightPos = Offset(w * 0.13, h * 0.56);

        // Truck bed + cabin silhouette
        final Path body = Path()
          ..moveTo(w * 0.12, h * 0.67)
          ..lineTo(w * 0.12, h * 0.49)
          ..lineTo(w * 0.41, h * 0.49)
          ..lineTo(w * 0.45, h * 0.30)
          ..lineTo(w * 0.64, h * 0.30)
          ..lineTo(w * 0.74, h * 0.47)
          ..lineTo(w * 0.86, h * 0.50)
          ..quadraticBezierTo(w * 0.90, h * 0.52, w * 0.89, h * 0.67)
          ..lineTo(w * 0.86, h * 0.72)
          ..lineTo(w * 0.15, h * 0.72)
          ..close();
        canvas.drawPath(body, bodyPaint);
        canvas.drawPath(body, strokePaint);

        // Black sports roll bar in truck bed
        canvas.drawLine(
          Offset(w * 0.43, h * 0.33),
          Offset(w * 0.30, h * 0.49),
          Paint()
            ..color = const Color(0xFF111827)
            ..strokeWidth = 6
            ..strokeCap = StrokeCap.round,
        );

        // Cabin windows
        final Path glass = Path()
          ..moveTo(w * 0.47, h * 0.34)
          ..lineTo(w * 0.62, h * 0.34)
          ..lineTo(w * 0.70, h * 0.47)
          ..lineTo(w * 0.45, h * 0.47)
          ..close();
        canvas.drawPath(glass, glassPaint);

        // B-pillar + dark front grille
        canvas.drawLine(
          Offset(w * 0.55, h * 0.34),
          Offset(w * 0.55, h * 0.47),
          Paint()
            ..color = const Color(0xFF0F172A)
            ..strokeWidth = 3.2,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.85, h * 0.54, w * 0.045, h * 0.12),
            const Radius.circular(4),
          ),
          Paint()..color = const Color(0xFF0F172A),
        );

        // Rugged matte-black off-road fender flares
        final Paint flarePaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7.5
          ..color = const Color(0xFF111827);
        canvas.drawArc(
          Rect.fromCircle(center: Offset(leftWheelX, wheelY), radius: wheelR + 4),
          math.pi,
          math.pi,
          false,
          flarePaint,
        );
        canvas.drawArc(
          Rect.fromCircle(center: Offset(rightWheelX, wheelY), radius: wheelR + 4),
          math.pi,
          math.pi,
          false,
          flarePaint,
        );

      case LauncherCharacter.suvEv:
        wheelY = h * 0.72;
        wheelR = h * 0.125;
        leftWheelX = w * 0.27;
        rightWheelX = w * 0.73;
        headlightPos = Offset(w * 0.86, h * 0.58);
        taillightPos = Offset(w * 0.14, h * 0.55);

        final Path body = Path()
          ..moveTo(w * 0.13, h * 0.69)
          ..lineTo(w * 0.14, h * 0.49)
          ..quadraticBezierTo(w * 0.19, h * 0.31, w * 0.31, h * 0.30)
          ..lineTo(w * 0.61, h * 0.30)
          ..quadraticBezierTo(w * 0.69, h * 0.32, w * 0.75, h * 0.47)
          ..lineTo(w * 0.86, h * 0.51)
          ..quadraticBezierTo(w * 0.90, h * 0.55, w * 0.88, h * 0.69)
          ..lineTo(w * 0.15, h * 0.71)
          ..close();
        canvas.drawPath(body, bodyPaint);
        canvas.drawPath(body, strokePaint);

        // Roof rail
        canvas.drawLine(
          Offset(w * 0.28, h * 0.29),
          Offset(w * 0.60, h * 0.29),
          Paint()
            ..color = const Color(0xFF334155)
            ..strokeWidth = 3.0
            ..strokeCap = StrokeCap.round,
        );

        final Path glass = Path()
          ..moveTo(w * 0.24, h * 0.47)
          ..quadraticBezierTo(w * 0.28, h * 0.34, w * 0.36, h * 0.34)
          ..lineTo(w * 0.59, h * 0.34)
          ..lineTo(w * 0.70, h * 0.47)
          ..close();
        canvas.drawPath(glass, glassPaint);

      case LauncherCharacter.supercar:
        wheelY = h * 0.72;
        wheelR = h * 0.118;
        leftWheelX = w * 0.26;
        rightWheelX = w * 0.74;
        headlightPos = Offset(w * 0.88, h * 0.61);
        taillightPos = Offset(w * 0.12, h * 0.57);

        // Rear spoiler wing
        final Path wing = Path()
          ..moveTo(w * 0.11, h * 0.46)
          ..lineTo(w * 0.22, h * 0.48)
          ..lineTo(w * 0.20, h * 0.54)
          ..lineTo(w * 0.13, h * 0.52)
          ..close();
        canvas.drawPath(wing, Paint()..color = const Color(0xFF0F172A));

        final Path body = Path()
          ..moveTo(w * 0.11, h * 0.69)
          ..lineTo(w * 0.12, h * 0.54)
          ..quadraticBezierTo(w * 0.30, h * 0.44, w * 0.46, h * 0.37)
          ..quadraticBezierTo(w * 0.62, h * 0.36, w * 0.75, h * 0.52)
          ..lineTo(w * 0.89, h * 0.58)
          ..quadraticBezierTo(w * 0.92, h * 0.64, w * 0.89, h * 0.71)
          ..lineTo(w * 0.13, h * 0.72)
          ..close();
        canvas.drawPath(body, bodyPaint);
        canvas.drawPath(body, strokePaint);

        final Path glass = Path()
          ..moveTo(w * 0.34, h * 0.51)
          ..quadraticBezierTo(w * 0.49, h * 0.39, w * 0.61, h * 0.41)
          ..lineTo(w * 0.71, h * 0.52)
          ..close();
        canvas.drawPath(glass, glassPaint);

      case LauncherCharacter.sportSedan:
      default:
        // Sleek Fastback Sport EV Sedan (inspired by top reference screenshot!)
        wheelY = h * 0.72;
        wheelR = h * 0.12;
        leftWheelX = w * 0.27;
        rightWheelX = w * 0.74;
        headlightPos = Offset(w * 0.87, h * 0.59);
        taillightPos = Offset(w * 0.13, h * 0.55);

        final Path body = Path()
          ..moveTo(w * 0.12, h * 0.68)
          ..lineTo(w * 0.13, h * 0.53)
          ..quadraticBezierTo(w * 0.24, h * 0.44, w * 0.38, h * 0.34)
          ..quadraticBezierTo(w * 0.54, h * 0.30, w * 0.69, h * 0.46)
          ..lineTo(w * 0.86, h * 0.52)
          ..quadraticBezierTo(w * 0.91, h * 0.58, w * 0.89, h * 0.69)
          ..lineTo(w * 0.14, h * 0.71)
          ..close();
        canvas.drawPath(body, bodyPaint);
        canvas.drawPath(body, strokePaint);

        final Path glass = Path()
          ..moveTo(w * 0.28, h * 0.49)
          ..quadraticBezierTo(w * 0.42, h * 0.35, w * 0.55, h * 0.35)
          ..lineTo(w * 0.67, h * 0.48)
          ..close();
        canvas.drawPath(glass, glassPaint);
    }

    // Subtle glossy body crease line
    canvas.drawLine(
      Offset(w * 0.20, h * 0.57),
      Offset(w * 0.80, h * 0.58),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.35)
        ..strokeWidth = 1.6,
    );

    // Glowing LED Headlight + Night Beam
    if (isDarkSurface || _isMoving) {
      final Path beam = Path()
        ..moveTo(headlightPos.dx, headlightPos.dy - 5)
        ..lineTo(w * 1.04, headlightPos.dy - 22)
        ..lineTo(w * 1.04, headlightPos.dy + 22)
        ..lineTo(headlightPos.dx, headlightPos.dy + 6)
        ..close();
      canvas.drawPath(
        beam,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: <Color>[
              const Color(0xFFE0F2FE).withValues(alpha: isDarkSurface ? 0.48 : 0.20),
              Colors.transparent,
            ],
          ).createShader(Rect.fromLTWH(headlightPos.dx, headlightPos.dy - 24, w * 0.2, 48)),
      );
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: headlightPos, width: 14, height: 6),
        const Radius.circular(3),
      ),
      Paint()..color = const Color(0xFFE0F2FE),
    );

    // Glowing Red LED Taillight
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: taillightPos, width: 11, height: 6),
        const Radius.circular(3),
      ),
      Paint()..color = const Color(0xFFEF4444),
    );

    // Independently Spinning Metallic Alloy Wheels!
    _drawSpinningWheel(canvas, Offset(leftWheelX, wheelY), wheelR);
    _drawSpinningWheel(canvas, Offset(rightWheelX, wheelY), wheelR);
  }

  void _drawSpinningWheel(Canvas canvas, Offset center, double radius) {
    // Wheel arch cutout
    canvas.drawCircle(
      center,
      radius + 2.5,
      Paint()..color = const Color(0xFF090D16),
    );
    // Rubber tire
    canvas.drawCircle(
      center,
      radius,
      Paint()..color = const Color(0xFF18202C),
    );
    // Alloy rim
    final double rimR = radius * 0.64;
    canvas.drawCircle(
      center,
      rimR,
      Paint()..color = const Color(0xFFCBD5E1),
    );
    canvas.drawCircle(
      center,
      rimR * 0.85,
      Paint()..color = const Color(0xFF334155),
    );

    // 5 rotating spokes
    final Paint spokePaint = Paint()
      ..color = const Color(0xFFE2E8F0)
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    for (int i = 0; i < 5; i++) {
      final double a = wheelPhase + i * (math.pi * 2 / 5);
      canvas.drawLine(
        center,
        Offset(
          center.dx + rimR * 0.85 * math.cos(a),
          center.dy + rimR * 0.85 * math.sin(a),
        ),
        spokePaint,
      );
    }
    // Center hub cap
    canvas.drawCircle(center, rimR * 0.28, Paint()..color = const Color(0xFF94A3B8));
  }

  // ---------------------------------------------------------------------------
  // CUTE ANIMATED ANIMALS (Shiba Inu, Orange Cat, Panda, Bunny)
  // Blinking eyes, wagging ears/tail, fluttering scarf & speed-reactive running!
  // ---------------------------------------------------------------------------

  void _paintCuteAnimal(Canvas canvas, Size size) {
    final double cx = size.width * 0.50;
    final double cy = size.height * 0.54;
    final double unit = math.min(size.width, size.height) * 0.34;

    final bool blinking = (ambientPhase % 1.0) > 0.93;
    final double wag = _isMoving
        ? math.sin(wheelPhase * 2.5)
        : math.sin(ambientPhase * math.pi * 2) * 0.55;
    final double legSwing = _isMoving ? math.sin(wheelPhase * 2.0) : 0.0;

    final Color furPrimary;
    final Color furSecondary;
    final Color earInner;
    switch (character) {
      case LauncherCharacter.shibaInu:
        furPrimary = const Color(0xFFE8A45B);
        furSecondary = const Color(0xFFFFF7ED);
        earInner = const Color(0xFFFCA5A5);
      case LauncherCharacter.orangeCat:
        furPrimary = const Color(0xFFFB923C);
        furSecondary = const Color(0xFFFFEDD5);
        earInner = const Color(0xFFFDA4AF);
      case LauncherCharacter.panda:
        furPrimary = const Color(0xFFFAFAFA);
        furSecondary = const Color(0xFF1E293B);
        earInner = const Color(0xFF1E293B);
      case LauncherCharacter.bunny:
      default:
        furPrimary = const Color(0xFFFFFBFD);
        furSecondary = const Color(0xFFFCE7F3);
        earInner = const Color(0xFFF9A8D4);
    }

    // 1. Cute wagging tail behind body
    canvas.save();
    canvas.translate(cx - unit * 0.72, cy + unit * 0.25);
    canvas.rotate(-0.35 + wag * 0.45);
    if (character == LauncherCharacter.bunny ||
        character == LauncherCharacter.panda) {
      canvas.drawCircle(
        Offset(-unit * 0.14, 0),
        unit * 0.22,
        Paint()
          ..color = character == LauncherCharacter.panda
              ? const Color(0xFF1E293B)
              : Colors.white,
      );
    } else {
      final Path tail = Path()
        ..moveTo(0, 0)
        ..quadraticBezierTo(
          -unit * 0.52,
          -unit * 0.38,
          -unit * 0.22,
          -unit * 0.65,
        );
      canvas.drawPath(
        tail,
        Paint()
          ..color = furPrimary
          ..style = PaintingStyle.stroke
          ..strokeWidth = unit * 0.24
          ..strokeCap = StrokeCap.round,
      );
    }
    canvas.restore();

    // 2. Back legs (running motion!)
    final Color pawColor = character == LauncherCharacter.panda
        ? const Color(0xFF1E293B)
        : furPrimary;
    _drawCutePaw(
      canvas,
      Offset(cx - unit * 0.34, cy + unit * 0.58),
      unit * 0.18,
      legSwing * 0.75,
      pawColor,
    );
    _drawCutePaw(
      canvas,
      Offset(cx + unit * 0.34, cy + unit * 0.58),
      unit * 0.18,
      -legSwing * 0.75,
      pawColor,
    );

    // 3. Chubby body
    final Rect bodyRect = Rect.fromCenter(
      center: Offset(cx - unit * 0.06, cy + unit * 0.34),
      width: unit * 1.38,
      height: unit * 0.92,
    );
    canvas.drawOval(bodyRect, Paint()..color = furPrimary);
    // Soft tummy patch
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx + unit * 0.05, cy + unit * 0.44),
        width: unit * 0.84,
        height: unit * 0.54,
      ),
      Paint()
        ..color = character == LauncherCharacter.panda
            ? const Color(0xFF1E293B)
            : furSecondary,
    );

    // 4. Front paws (opposite phase so it runs/hops!)
    _drawCutePaw(
      canvas,
      Offset(cx - unit * 0.12, cy + unit * 0.62),
      unit * 0.19,
      -legSwing * 0.85,
      pawColor,
    );
    _drawCutePaw(
      canvas,
      Offset(cx + unit * 0.52, cy + unit * 0.58),
      unit * 0.19,
      legSwing * 0.85,
      pawColor,
    );

    // 5. Fluttering cute driver scarf!
    final Path scarfTail = Path()
      ..moveTo(cx - unit * 0.10, cy + unit * 0.08)
      ..quadraticBezierTo(
        cx - unit * 0.65,
        cy + unit * (0.04 + wag * 0.16),
        cx - unit * (0.95 + (_isMoving ? 0.25 : 0.0)),
        cy - unit * (0.06 - wag * 0.22),
      );
    canvas.drawPath(
      scarfTail,
      Paint()
        ..color = glowColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = unit * 0.18
        ..strokeCap = StrokeCap.round,
    );

    // 6. Cute Head + Ears
    final Offset headCenter = Offset(cx + unit * 0.24, cy - unit * 0.20);
    final double headR = unit * 0.64;

    // Ears
    if (character == LauncherCharacter.bunny) {
      _drawBunnyEar(canvas, headCenter + Offset(-headR * 0.42, -headR * 0.72), unit, -0.22 + wag * 0.18, furPrimary, earInner);
      _drawBunnyEar(canvas, headCenter + Offset(headR * 0.26, -headR * 0.76), unit, 0.15 - wag * 0.18, furPrimary, earInner);
    } else if (character == LauncherCharacter.panda) {
      canvas.drawCircle(
        headCenter + Offset(-headR * 0.68, -headR * 0.66 + wag * 2),
        headR * 0.34,
        Paint()..color = const Color(0xFF1E293B),
      );
      canvas.drawCircle(
        headCenter + Offset(headR * 0.62, -headR * 0.68 - wag * 2),
        headR * 0.34,
        Paint()..color = const Color(0xFF1E293B),
      );
    } else {
      // Pointy ears for Shiba Inu & Orange Cat
      _drawPointyEar(canvas, headCenter + Offset(-headR * 0.56, -headR * 0.54), headR * 0.52, -0.35 + wag * 0.12, furPrimary, earInner);
      _drawPointyEar(canvas, headCenter + Offset(headR * 0.50, -headR * 0.56), headR * 0.52, 0.30 - wag * 0.12, furPrimary, earInner);
    }

    // Round head
    canvas.drawOval(
      Rect.fromCenter(center: headCenter, width: headR * 2.1, height: headR * 1.9),
      Paint()..color = furPrimary,
    );

    // Cream cheek mask for Shiba / Orange Cat stripes / Panda eye patches
    if (character == LauncherCharacter.shibaInu) {
      canvas.drawOval(
        Rect.fromCenter(
          center: headCenter + Offset(headR * 0.12, headR * 0.28),
          width: headR * 1.55,
          height: headR * 1.05,
        ),
        Paint()..color = furSecondary,
      );
    } else if (character == LauncherCharacter.orangeCat) {
      final Paint stripe = Paint()
        ..color = const Color(0xFFC2410C)
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round;
      for (int s = -1; s <= 1; s++) {
        canvas.drawLine(
          headCenter + Offset(s * 9.0, -headR * 0.80),
          headCenter + Offset(s * 7.0, -headR * 0.52),
          stripe,
        );
      }
    } else if (character == LauncherCharacter.panda) {
      final Paint patch = Paint()..color = const Color(0xFF1E293B);
      canvas.drawOval(
        Rect.fromCenter(
          center: headCenter + Offset(-headR * 0.34, 0),
          width: headR * 0.50,
          height: headR * 0.42,
        ),
        patch,
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: headCenter + Offset(headR * 0.42, 0),
          width: headR * 0.50,
          height: headR * 0.42,
        ),
        patch,
      );
    }

    // Cute glossy blinking eyes
    final Offset leftEye = headCenter + Offset(-headR * 0.30, -headR * 0.02);
    final Offset rightEye = headCenter + Offset(headR * 0.44, -headR * 0.02);
    if (blinking) {
      final Paint blinkPaint = Paint()
        ..color = character == LauncherCharacter.panda
            ? Colors.white
            : const Color(0xFF1E293B)
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      canvas.drawArc(
        Rect.fromCenter(center: leftEye, width: 12, height: 8),
        math.pi,
        math.pi,
        false,
        blinkPaint,
      );
      canvas.drawArc(
        Rect.fromCenter(center: rightEye, width: 12, height: 8),
        math.pi,
        math.pi,
        false,
        blinkPaint,
      );
    } else {
      for (final Offset eye in <Offset>[leftEye, rightEye]) {
        canvas.drawCircle(
          eye,
          headR * 0.14,
          Paint()..color = const Color(0xFF0F172A),
        );
        canvas.drawCircle(
          eye + Offset(-headR * 0.04, -headR * 0.04),
          headR * 0.05,
          Paint()..color = Colors.white,
        );
      }
    }

    // Rosy blushing cheeks
    final Paint blush = Paint()
      ..color = const Color(0xFFFB7185).withValues(alpha: 0.45);
    canvas.drawOval(
      Rect.fromCenter(
        center: headCenter + Offset(-headR * 0.54, headR * 0.24),
        width: headR * 0.32,
        height: headR * 0.18,
      ),
      blush,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: headCenter + Offset(headR * 0.64, headR * 0.24),
        width: headR * 0.32,
        height: headR * 0.18,
      ),
      blush,
    );

    // Cute nose & happy smile
    final Offset nosePos = headCenter + Offset(headR * 0.10, headR * 0.18);
    canvas.drawOval(
      Rect.fromCenter(center: nosePos, width: headR * 0.22, height: headR * 0.15),
      Paint()
        ..color = character == LauncherCharacter.bunny
            ? const Color(0xFFF472B6)
            : const Color(0xFF1E293B),
    );
    final Paint smilePaint = Paint()
      ..color = const Color(0xFF1E293B)
      ..strokeWidth = 2.2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCenter(
        center: nosePos + Offset(-headR * 0.10, headR * 0.10),
        width: headR * 0.22,
        height: headR * 0.16,
      ),
      0.1,
      math.pi - 0.3,
      false,
      smilePaint,
    );
    canvas.drawArc(
      Rect.fromCenter(
        center: nosePos + Offset(headR * 0.10, headR * 0.10),
        width: headR * 0.22,
        height: headR * 0.16,
      ),
      0.2,
      math.pi - 0.3,
      false,
      smilePaint,
    );

    // Scarf collar around neck
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(cx + unit * 0.12, cy + unit * 0.14),
          width: unit * 0.88,
          height: unit * 0.22,
        ),
        Radius.circular(unit * 0.11),
      ),
      Paint()..color = glowColor,
    );
  }

  void _drawCutePaw(
    Canvas canvas,
    Offset anchor,
    double radius,
    double angle,
    Color color,
  ) {
    canvas.save();
    canvas.translate(anchor.dx, anchor.dy);
    canvas.rotate(angle);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(0, radius * 0.55),
          width: radius * 1.15,
          height: radius * 1.65,
        ),
        Radius.circular(radius * 0.55),
      ),
      Paint()..color = color,
    );
    canvas.restore();
  }

  void _drawPointyEar(
    Canvas canvas,
    Offset base,
    double size,
    double angle,
    Color outer,
    Color inner,
  ) {
    canvas.save();
    canvas.translate(base.dx, base.dy);
    canvas.rotate(angle);
    final Path ear = Path()
      ..moveTo(-size * 0.5, size * 0.35)
      ..quadraticBezierTo(0, -size * 0.95, size * 0.5, size * 0.35)
      ..close();
    canvas.drawPath(ear, Paint()..color = outer);
    final Path innerEar = Path()
      ..moveTo(-size * 0.26, size * 0.22)
      ..quadraticBezierTo(0, -size * 0.55, size * 0.26, size * 0.22)
      ..close();
    canvas.drawPath(innerEar, Paint()..color = inner);
    canvas.restore();
  }

  void _drawBunnyEar(
    Canvas canvas,
    Offset base,
    double unit,
    double angle,
    Color outer,
    Color inner,
  ) {
    canvas.save();
    canvas.translate(base.dx, base.dy);
    canvas.rotate(angle);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(0, -unit * 0.36),
        width: unit * 0.32,
        height: unit * 0.92,
      ),
      Paint()..color = outer,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(0, -unit * 0.34),
        width: unit * 0.16,
        height: unit * 0.62,
      ),
      Paint()..color = inner,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant LauncherCharacterPainter oldDelegate) {
    return oldDelegate.character != character ||
        oldDelegate.carColor != carColor ||
        oldDelegate.glowColor != glowColor ||
        oldDelegate.isDarkSurface != isDarkSurface ||
        oldDelegate.wheelPhase != wheelPhase ||
        oldDelegate.ambientPhase != ambientPhase ||
        oldDelegate.tapBounce != tapBounce ||
        (oldDelegate.speedKmh - speedKmh).abs() > 0.5;
  }
}
