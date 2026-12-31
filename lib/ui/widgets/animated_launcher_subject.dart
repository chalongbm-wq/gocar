import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../models/launcher_config.dart';
import '../../models/thai_car_catalog.dart';

/// Normalized wheel rim ellipse coordinates `(cx, cy, rx, ry)` measured directly
/// on each photorealistic 3D car PNG so the car's own real rim spins in 3D perspective.
class WheelEllipse {
  const WheelEllipse({
    required this.cx,
    required this.cy,
    required this.rx,
    required this.ry,
  });

  final double cx;
  final double cy;
  final double rx;
  final double ry;
}

class CarWheelRig {
  const CarWheelRig({
    required this.rear,
    required this.front,
  });

  final WheelEllipse rear;
  final WheelEllipse front;

  static CarWheelRig forStyle(CarBodyStyle style) {
    switch (style) {
      case CarBodyStyle.cheryQ:
        return const CarWheelRig(
          rear: WheelEllipse(cx: 0.172, cy: 0.764, rx: 0.068, ry: 0.155),
          front: WheelEllipse(cx: 0.819, cy: 0.764, rx: 0.068, ry: 0.155),
        );
      case CarBodyStyle.sportSedan:
        return const CarWheelRig(
          rear: WheelEllipse(cx: 0.078, cy: 0.680, rx: 0.044, ry: 0.145),
          front: WheelEllipse(cx: 0.495, cy: 0.780, rx: 0.062, ry: 0.175),
        );
      case CarBodyStyle.pickup4x4:
        return const CarWheelRig(
          rear: WheelEllipse(cx: 0.108, cy: 0.660, rx: 0.042, ry: 0.130),
          front: WheelEllipse(cx: 0.515, cy: 0.745, rx: 0.058, ry: 0.155),
        );
      case CarBodyStyle.compactSuv:
        return const CarWheelRig(
          rear: WheelEllipse(cx: 0.075, cy: 0.660, rx: 0.044, ry: 0.138),
          front: WheelEllipse(cx: 0.512, cy: 0.765, rx: 0.064, ry: 0.168),
        );
      case CarBodyStyle.evHatchback:
        return const CarWheelRig(
          rear: WheelEllipse(cx: 0.060, cy: 0.675, rx: 0.044, ry: 0.140),
          front: WheelEllipse(cx: 0.525, cy: 0.775, rx: 0.065, ry: 0.168),
        );
      case CarBodyStyle.boxyOffroad:
        return const CarWheelRig(
          rear: WheelEllipse(cx: 0.072, cy: 0.685, rx: 0.036, ry: 0.105),
          front: WheelEllipse(cx: 0.470, cy: 0.755, rx: 0.056, ry: 0.132),
        );
      case CarBodyStyle.luxuryMpv:
        return const CarWheelRig(
          rear: WheelEllipse(cx: 0.105, cy: 0.735, rx: 0.042, ry: 0.125),
          front: WheelEllipse(cx: 0.538, cy: 0.800, rx: 0.060, ry: 0.152),
        );
      case CarBodyStyle.supercar:
        return const CarWheelRig(
          rear: WheelEllipse(cx: 0.072, cy: 0.625, rx: 0.042, ry: 0.152),
          front: WheelEllipse(cx: 0.515, cy: 0.745, rx: 0.065, ry: 0.185),
        );
    }
  }
}

/// Renders the Launcher's 3D studio centerpiece with real hardware-accelerated animation:
/// - **Cars**: Spins the vehicle's OWN photorealistic alloy wheels in true 3D perspective
///   directly over the car PNG, scaling speed smoothly with `speedKmh`.
/// - **3D Cute Animals**: Runs a 16x16 GPU triangle mesh (`Canvas.drawVertices`) that
///   alternates front & hind leg striding/lifting, wags the tail, and bounces ears
///   while keeping the 3D Pixar face 100% crisp and undistorted.
/// - **Custom User Photo**: Displays the user's chosen photo in a glowing framed card.
class AnimatedLauncherSubject extends StatefulWidget {
  const AnimatedLauncherSubject({
    super.key,
    required this.config,
    required this.speedKmh,
    required this.motionPhase,
    required this.ambientPhase,
  });

  final LauncherConfig config;
  final double speedKmh;
  final double motionPhase;
  final double ambientPhase;

  @override
  State<AnimatedLauncherSubject> createState() =>
      _AnimatedLauncherSubjectState();
}

class _AnimatedLauncherSubjectState extends State<AnimatedLauncherSubject> {
  static final Map<String, ui.Image> _decodedCache = <String, ui.Image>{};

  String? _activeAssetPath;
  ui.Image? _uiImage;
  ImageStream? _imageStream;
  ImageStreamListener? _streamListener;

  String? get _resolvedAssetPath {
    final LauncherConfig cfg = widget.config;
    if (cfg.character.isCustomPhoto) {
      return null;
    }
    if (cfg.character.isAnimal) {
      return cfg.character.petAssetPath;
    }
    return cfg.carModel.bodyStyle.assetPath;
  }

  @override
  void initState() {
    super.initState();
    _syncAssetImage();
  }

  @override
  void didUpdateWidget(covariant AnimatedLauncherSubject oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_resolvedAssetPath != _activeAssetPath) {
      _syncAssetImage();
    }
  }

  @override
  void dispose() {
    _detachStream();
    super.dispose();
  }

  void _detachStream() {
    if (_imageStream != null && _streamListener != null) {
      _imageStream!.removeListener(_streamListener!);
    }
    _imageStream = null;
    _streamListener = null;
  }

  void _syncAssetImage() {
    final String? path = _resolvedAssetPath;
    _activeAssetPath = path;
    _detachStream();

    if (path == null) {
      _uiImage = null;
      return;
    }

    final ui.Image? cached = _decodedCache[path];
    if (cached != null) {
      _uiImage = cached;
      return;
    }

    _uiImage = null;
    final ImageStream stream =
        AssetImage(path).resolve(ImageConfiguration.empty);
    final ImageStreamListener listener = ImageStreamListener(
      (ImageInfo info, bool _) {
        _decodedCache[path] = info.image;
        if (mounted && _activeAssetPath == path) {
          setState(() => _uiImage = info.image);
        }
      },
    );
    _imageStream = stream;
    _streamListener = listener;
    stream.addListener(listener);
  }

  @override
  Widget build(BuildContext context) {
    final LauncherConfig cfg = widget.config;

    // 1. Custom User Photo from device gallery
    if (cfg.character.isCustomPhoto &&
        cfg.customPhotoPath != null &&
        File(cfg.customPhotoPath!).existsSync()) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Container(
          decoration: BoxDecoration(
            border: Border.all(
              color: cfg.glowColor.withValues(alpha: 0.7),
              width: 2,
            ),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Image.file(
            File(cfg.customPhotoPath!),
            fit: BoxFit.cover,
          ),
        ),
      );
    }

    final String? assetPath = _resolvedAssetPath;
    final ui.Image? img = _uiImage;

    // First-frame fallback while ui.Image decodes (~16ms)
    if (img == null) {
      if (assetPath == null) {
        return const SizedBox.shrink();
      }
      return Image.asset(
        assetPath,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
      );
    }

    final double aspect = img.width / img.height;

    // 2. 3D Pixar Cute Animals with GPU Mesh Leg-Stride Animation!
    if (cfg.character.isAnimal) {
      return Center(
        child: AspectRatio(
          aspectRatio: aspect,
          child: CustomPaint(
            painter: RunningPetMeshPainter(
              image: img,
              speedKmh: widget.speedKmh,
              motionPhase: widget.motionPhase,
              ambientPhase: widget.ambientPhase,
            ),
          ),
        ),
      );
    }

    // 3. Photorealistic 3D Cars with Real 3D Perspective Spinning Alloy Wheels!
    final CarBodyStyle style = cfg.carModel.bodyStyle;
    final ColorFilter? paintFilter =
        cfg.carColorValue == style.naturalPaintColorValue
            ? null
            : ColorFilter.mode(
                Color.lerp(Colors.white, cfg.carColor, 0.56)!,
                BlendMode.modulate,
              );

    return Center(
      child: AspectRatio(
        aspectRatio: aspect,
        child: CustomPaint(
          painter: SpinningWheelsCarPainter(
            image: img,
            wheelRig: CarWheelRig.forStyle(style),
            wheelAngle: widget.motionPhase * 1.45,
            speedKmh: widget.speedKmh,
            paintColorFilter: paintFilter,
          ),
        ),
      ),
    );
  }
}

/// Paints the photorealistic 3D car PNG and rotates BOTH of the car's own real wheels
/// inside their exact 3D perspective ellipses (`srcWheelRect -> unit circle -> rotate -> perspective ellipse`).
class SpinningWheelsCarPainter extends CustomPainter {
  const SpinningWheelsCarPainter({
    required this.image,
    required this.wheelRig,
    required this.wheelAngle,
    required this.speedKmh,
    this.paintColorFilter,
  });

  final ui.Image image;
  final CarWheelRig wheelRig;
  final double wheelAngle;
  final double speedKmh;
  final ColorFilter? paintColorFilter;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect srcFull = Rect.fromLTWH(
      0,
      0,
      image.width.toDouble(),
      image.height.toDouble(),
    );
    final Rect dstFull = Offset.zero & size;

    final Paint carPaint = Paint()
      ..filterQuality = FilterQuality.high
      ..colorFilter = paintColorFilter;

    // 1. Draw the full photorealistic 3D car body
    canvas.drawImageRect(image, srcFull, dstFull, carPaint);

    // 2. Spin rear & front rims using the car's own real rim pixels!
    if (speedKmh >= 1.5 || wheelAngle.abs() > 0.001) {
      _paintSpinningWheel(canvas, size, wheelRig.rear, carPaint);
      _paintSpinningWheel(canvas, size, wheelRig.front, carPaint);
    }
  }

  void _paintSpinningWheel(
    Canvas canvas,
    Size size,
    WheelEllipse wheel,
    Paint basePaint,
  ) {
    final double imgW = image.width.toDouble();
    final double imgH = image.height.toDouble();

    final double dstCx = wheel.cx * size.width;
    final double dstCy = wheel.cy * size.height;
    final double dstRx = wheel.rx * size.width;
    final double dstRy = wheel.ry * size.height;

    final Rect dstOval = Rect.fromCenter(
      center: Offset(dstCx, dstCy),
      width: dstRx * 2,
      height: dstRy * 2,
    );

    final Rect srcWheel = Rect.fromCenter(
      center: Offset(wheel.cx * imgW, wheel.cy * imgH),
      width: wheel.rx * 2 * imgW,
      height: wheel.ry * 2 * imgH,
    );

    canvas.save();
    // Clip cleanly to the wheel rim ellipse
    canvas.clipPath(Path()..addOval(dstOval));

    // Map into unit-circle space -> rotate cleanly -> project back into 3D perspective ellipse!
    canvas.translate(dstCx, dstCy);
    canvas.scale(dstRx, dstRy);
    canvas.rotate(wheelAngle);

    canvas.drawImageRect(
      image,
      srcWheel,
      const Rect.fromLTRB(-1.0, -1.0, 1.0, 1.0),
      basePaint,
    );

    // Subtle high-speed metallic radial motion blur sheen when driving fast
    if (speedKmh >= 20.0) {
      final double blurAlpha = ((speedKmh - 20.0) / 100.0).clamp(0.06, 0.34);
      final Paint spinSheen = Paint()
        ..shader = SweepGradient(
          colors: <Color>[
            Colors.white.withValues(alpha: blurAlpha),
            Colors.transparent,
            Colors.white.withValues(alpha: blurAlpha * 0.7),
            Colors.transparent,
          ],
          stops: const <double>[0.0, 0.25, 0.5, 0.75],
        ).createShader(const Rect.fromLTRB(-1.0, -1.0, 1.0, 1.0));
      canvas.drawCircle(Offset.zero, 0.92, spinSheen);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant SpinningWheelsCarPainter oldDelegate) {
    return oldDelegate.image != image ||
        oldDelegate.wheelAngle != wheelAngle ||
        oldDelegate.paintColorFilter != paintColorFilter ||
        (oldDelegate.speedKmh - speedKmh).abs() > 0.5;
  }
}

/// Hardware-accelerated 16x16 GPU triangle mesh animator (`Canvas.drawVertices`)
/// for the 3D Pixar animals: smoothly swings & lifts front and hind legs in
/// opposite running phases, wags the tail, and bounces ears while keeping the
/// adorable face 100% crisp and undistorted!
class RunningPetMeshPainter extends CustomPainter {
  const RunningPetMeshPainter({
    required this.image,
    required this.speedKmh,
    required this.motionPhase,
    required this.ambientPhase,
  });

  final ui.Image image;
  final double speedKmh;
  final double motionPhase;
  final double ambientPhase;

  static const int _gridCols = 16;
  static const int _gridRows = 16;

  static double _smoothstep(double edge0, double edge1, double x) {
    final double t = ((x - edge0) / (edge1 - edge0)).clamp(0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
  }

  /// Pure unit-testable skeletal deformation offset in normalized UV units.
  ///
  /// - Front legs (`u > 0.45, v > 0.58`): stride & lift with `+sin(phase)`
  /// - Back legs (`u < 0.55, v > 0.56`): stride & lift in opposite `-sin(phase)`
  /// - Tail (`u < 0.30, v in 0.16..0.64`): lively wag
  /// - Ears (`v < 0.24`): gentle vertical bounce
  /// - Face & eyes (`u in 0.36..0.95, v in 0.24..0.56`): 0.0 (stays crisp!)
  static Offset computeVertexOffset({
    required double u,
    required double v,
    required double speedKmh,
    required double motionPhase,
    required double ambientPhase,
  }) {
    final bool isMoving = speedKmh >= 1.5;
    final double speedNorm =
        isMoving ? (0.45 + (speedKmh / 75.0).clamp(0.0, 0.85)) : 0.0;

    double dx = 0.0;
    double dy = 0.0;

    // 1. Front & Hind Leg Alternating Stride + Paw Lift (only when moving!)
    if (isMoving) {
      final double phase = motionPhase * 1.9;
      final double wFrontLeg =
          _smoothstep(0.58, 0.86, v) * _smoothstep(0.42, 0.62, u);
      final double wBackLeg =
          _smoothstep(0.56, 0.85, v) * _smoothstep(0.58, 0.36, u);

      final double strideAmp = 0.095 * speedNorm;
      final double liftAmp = 0.068 * speedNorm;

      // Front legs swing & lift
      dx += math.sin(phase) * strideAmp * wFrontLeg;
      dy -= math.max(0.0, math.cos(phase)) * liftAmp * wFrontLeg;

      // Hind legs swing & lift in opposite phase (real running/galloping gait!)
      dx += -math.sin(phase) * strideAmp * wBackLeg;
      dy -= math.max(0.0, -math.cos(phase)) * liftAmp * wBackLeg;
    }

    // 2. Cheerful Tail Wag (gentle idle wag when parked, brisk wag when running)
    final double wTail = _smoothstep(0.32, 0.12, u) *
        _smoothstep(0.66, 0.42, v) *
        _smoothstep(0.12, 0.26, v);
    if (wTail > 0.001) {
      final double wagWave = isMoving
          ? math.sin(motionPhase * 2.8)
          : math.sin(ambientPhase * math.pi * 4);
      final double wagAmp = isMoving ? 0.042 * speedNorm : 0.018;
      dy += wagWave * wagAmp * wTail;
      dx += wagWave * (wagAmp * 0.45) * wTail;
    }

    // 3. Cute Ear Bounce while running
    final double wEar = _smoothstep(0.24, 0.04, v);
    if (isMoving && wEar > 0.001) {
      dy += math.sin(motionPhase * 1.9) * (0.022 * speedNorm) * wEar;
    }

    return Offset(dx, dy);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final double imgW = image.width.toDouble();
    final double imgH = image.height.toDouble();
    final double w = size.width;
    final double h = size.height;

    final int vCols = _gridCols + 1;
    final int vRows = _gridRows + 1;
    final int totalVerts = vCols * vRows;

    final Float32List positions = Float32List(totalVerts * 2);
    final Float32List texCoords = Float32List(totalVerts * 2);

    int ptr = 0;
    for (int r = 0; r <= _gridRows; r++) {
      final double v = r / _gridRows;
      for (int c = 0; c <= _gridCols; c++) {
        final double u = c / _gridCols;
        final Offset delta = computeVertexOffset(
          u: u,
          v: v,
          speedKmh: speedKmh,
          motionPhase: motionPhase,
          ambientPhase: ambientPhase,
        );
        positions[ptr] = (u + delta.dx) * w;
        positions[ptr + 1] = (v + delta.dy) * h;
        texCoords[ptr] = u * imgW;
        texCoords[ptr + 1] = v * imgH;
        ptr += 2;
      }
    }

    final Uint16List indices = Uint16List(_gridCols * _gridRows * 6);
    int iPtr = 0;
    for (int r = 0; r < _gridRows; r++) {
      for (int c = 0; c < _gridCols; c++) {
        final int tl = r * vCols + c;
        final int tr = tl + 1;
        final int bl = (r + 1) * vCols + c;
        final int br = bl + 1;
        indices[iPtr++] = tl;
        indices[iPtr++] = tr;
        indices[iPtr++] = bl;
        indices[iPtr++] = tr;
        indices[iPtr++] = br;
        indices[iPtr++] = bl;
      }
    }

    final ui.Vertices vertices = ui.Vertices.raw(
      VertexMode.triangles,
      positions,
      textureCoordinates: texCoords,
      indices: indices,
    );

    final Paint meshPaint = Paint()
      ..filterQuality = FilterQuality.high
      ..shader = ImageShader(
        image,
        TileMode.clamp,
        TileMode.clamp,
        Float64List.fromList(Matrix4.identity().storage),
      );

    canvas.drawVertices(vertices, BlendMode.srcOver, meshPaint);
  }

  @override
  bool shouldRepaint(covariant RunningPetMeshPainter oldDelegate) {
    return oldDelegate.image != image ||
        oldDelegate.motionPhase != motionPhase ||
        oldDelegate.ambientPhase != ambientPhase ||
        (oldDelegate.speedKmh - speedKmh).abs() > 0.5;
  }
}
