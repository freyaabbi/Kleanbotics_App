import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'bluetooth_page.dart';
import 'data/session.dart';
import 'main.dart' show LandingPage;
import 'robot_control_page.dart';
import 'solar_farm_setup_page.dart';

class SplashPage extends StatefulWidget {
  const SplashPage({super.key});

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage>
    with SingleTickerProviderStateMixin {
  static const double _total = 5.0; // seconds
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 5000),
    )..forward();
    // A returning, still-logged-in user is carried straight back to where they
    // were once the splash finishes — no need to tap through the landing page.
    _c.addStatusListener((status) {
      if (status == AnimationStatus.completed &&
          mounted &&
          Session.instance.isLoggedIn) {
        _enter();
      }
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  double _seg(double t, double start, double end) =>
      ((t - start) / (end - start)).clamp(0.0, 1.0);

  void _getStarted() => _enter();

  /// Routes out of the splash: restore the saved screen for a logged-in user,
  /// otherwise start the landing → login flow.
  void _enter() {
    final session = Session.instance;
    final nav = Navigator.of(context);
    if (!session.isLoggedIn) {
      nav.pushReplacement(
        MaterialPageRoute(builder: (_) => const LandingPage()),
      );
      return;
    }

    // Base authed screen, then re-push any deeper screen the user had open.
    nav.pushReplacement(
      MaterialPageRoute(builder: (_) => const BluetoothPage()),
    );
    final name = session.robotName;
    final addr = session.robotAddress;
    switch (session.route) {
      case AppRoute.setup:
        if (name != null) {
          nav.push(MaterialPageRoute(
            builder: (_) => SolarFarmSetupPage(
              robotName: name,
              deviceAddress: addr,
            ),
          ));
        }
      case AppRoute.control:
        if (name != null) {
          nav.push(MaterialPageRoute(
            builder: (_) => RobotControlPage(
              robotName: name,
              deviceAddress: addr,
            ),
          ));
        }
      case AppRoute.home:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.of(context).size.width;
    final boxW = math.min(screenW * 0.84, 340.0);
    final boxH = boxW * 460.0 / 824.0;

    return Scaffold(
      backgroundColor: const Color(0xFFF8F6F1),
      body: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value * _total;
          return Stack(
            children: [
              // Infinity animation + logo crossfade.
              Align(
                alignment: const Alignment(0, -0.28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: boxW,
                      height: boxH,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          CustomPaint(
                            size: Size(boxW, boxH),
                            painter: _SplashPainter(t),
                          ),
                          _buildLogo(t, boxW, boxH),
                        ],
                      ),
                    ),
                    const SizedBox(height: 30),
                    _buildWordmark(t),
                    const SizedBox(height: 10),
                    _buildTagline(t),
                  ],
                ),
              ),
              // Loading bar + Get started button.
              Positioned(
                left: 0,
                right: 0,
                bottom: 56,
                child: Column(
                  children: [
                    _buildLoadingBar(t),
                    const SizedBox(height: 28),
                    _buildButton(t),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildLogo(double t, double boxW, double boxH) {
    final appear = _seg(t, 1.65, 2.55);
    if (appear <= 0) return const SizedBox.shrink();
    final scaleBase = ui.lerpDouble(0.9, 1.0, appear)!;
    double breathe = 1.0;
    if (t > 2.6) {
      breathe = 1 + 0.035 * math.sin(2 * math.pi * (t - 2.6) / 2.4);
    }
    final blur = ui.lerpDouble(6.0, 0.0, appear)!;

    Widget logo = Image.asset(
      'assets/images/logo.png',
      width: boxW,
      height: boxH,
      fit: BoxFit.contain,
    );
    if (blur > 0.1) {
      logo = ImageFiltered(
        imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: logo,
      );
    }
    return Opacity(
      opacity: appear,
      child: Transform.scale(scale: scaleBase * breathe, child: logo),
    );
  }

  Widget _buildWordmark(double t) {
    final p = _seg(t, 2.4, 2.95);
    if (p <= 0) return const SizedBox.shrink();
    return Opacity(
      opacity: p,
      child: Transform.translate(
        offset: Offset(0, (1 - p) * 18),
        child: Text.rich(
          TextSpan(
            style: const TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
            children: const [
              TextSpan(
                text: 'Klean',
                style: TextStyle(color: AppColors.navy),
              ),
              TextSpan(
                text: 'botics',
                style: TextStyle(color: Color(0xFF2E8B57)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTagline(double t) {
    final p = _seg(t, 2.7, 3.2);
    if (p <= 0) return const SizedBox(height: 16);
    return Opacity(
      opacity: p,
      child: Transform.translate(
        offset: Offset(0, (1 - p) * 14),
        child: const Text(
          'CLEANER PANELS. BRIGHTER TOMORROW.',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.4,
            color: Color(0xFF2E8B57),
          ),
        ),
      ),
    );
  }

  Widget _buildLoadingBar(double t) {
    final appear = _seg(t, 3.0, 3.2);
    final fill = _seg(t, 3.0, 4.6);
    final fade = 1.0 - _seg(t, 4.6, 4.95);
    final opacity = (appear * fade).clamp(0.0, 1.0);
    if (opacity <= 0) return const SizedBox(height: 4, width: 200);
    return Opacity(
      opacity: opacity,
      child: Container(
        width: 200,
        height: 4,
        decoration: BoxDecoration(
          color: const Color(0xFFE4E1D8),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Align(
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: fill,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(4),
                gradient: const LinearGradient(
                  colors: [Color(0xFF2A47A8), Color(0xFF2FA7A0)],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildButton(double t) {
    final p = _seg(t, 4.7, 5.0);
    return IgnorePointer(
      ignoring: p < 1,
      child: Opacity(
        opacity: p,
        child: Transform.translate(
          offset: Offset(0, (1 - p) * 20),
          child: SizedBox(
            width: 220,
            height: 56,
            child: ElevatedButton(
              onPressed: _getStarted,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.darkGreen,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: const Text(
                'Get started  →',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SplashPainter extends CustomPainter {
  _SplashPainter(this.t);

  final double t; // seconds

  static final Path _infinity = _buildInfinity();

  static Path _buildInfinity() {
    final p = Path();
    p.moveTo(412, 232);
    p.cubicTo(500, 110, 600, 52, 690, 72);
    p.cubicTo(770, 92, 790, 190, 770, 262);
    p.cubicTo(748, 340, 660, 372, 590, 352);
    p.cubicTo(520, 332, 470, 300, 412, 232);
    p.cubicTo(354, 164, 300, 112, 220, 104);
    p.cubicTo(130, 96, 66, 160, 64, 236);
    p.cubicTo(62, 316, 128, 372, 214, 366);
    p.cubicTo(300, 360, 360, 300, 412, 232);
    p.close();
    return p;
  }

  double _seg(double start, double end) =>
      ((t - start) / (end - start)).clamp(0.0, 1.0);

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width / 824.0, size.height / 460.0);
    canvas.save();
    canvas.translate((size.width - 824 * s) / 2, (size.height - 460 * s) / 2);
    canvas.scale(s);

    final metric = _infinity.computeMetrics().first;
    final len = metric.length;

    // The hand-drawn group crossfades out as the real logo fades in.
    final groupAlpha = (1.0 - _seg(1.9, 2.6)).clamp(0.0, 1.0);
    if (groupAlpha > 0) {
      canvas.saveLayer(
        const Rect.fromLTWH(-120, -120, 1064, 700),
        Paint()..color = Color.fromRGBO(0, 0, 0, groupAlpha),
      );
      _drawThin(canvas, metric, len);
      _drawThick(canvas, metric, len);
      _drawCircuits(canvas);
      _drawEllipses(canvas);
      canvas.restore();
    }

    _drawComet(canvas, metric, len);

    canvas.restore();
  }

  void _drawThin(Canvas canvas, ui.PathMetric metric, double len) {
    final p = _seg(0.1, 1.2);
    if (p <= 0) return;
    final seg = metric.extractPath(0, len * p);
    canvas.drawPath(
      seg,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFF2A47A8).withValues(alpha: 0.35),
    );
  }

  void _drawThick(Canvas canvas, ui.PathMetric metric, double len) {
    final raw = _seg(0.35, 1.95);
    final p = Curves.easeInOut.transform(raw);
    if (p <= 0) return;
    final seg = metric.extractPath(0, len * p);
    final shader = const LinearGradient(
      colors: [Color(0xFF2A47A8), Color(0xFF2FA7A0)],
    ).createShader(_infinity.getBounds());
    canvas.drawPath(
      seg,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 52
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..shader = shader,
    );
  }

  void _drawCircuits(Canvas canvas) {
    const lines = [
      [95.0, 200.0, 185.0, 200.0],
      [90.0, 238.0, 165.0, 238.0],
      [100.0, 276.0, 188.0, 276.0],
      [132.0, 172.0, 132.0, 300.0],
      [160.0, 192.0, 160.0, 288.0],
      [112.0, 214.0, 112.0, 258.0],
    ];
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFF2A47A8);

    for (var i = 0; i < lines.length; i++) {
      final start = 0.9 + i * 0.1;
      final p = _seg(start, start + 0.25);
      if (p <= 0) continue;
      final l = lines[i];
      final a = Offset(l[0], l[1]);
      final b = Offset(l[2], l[3]);
      canvas.drawLine(a, Offset.lerp(a, b, p)!, paint);
    }

    const nodes = [
      [185.0, 200.0, 1.2],
      [90.0, 238.0, 1.3],
      [132.0, 300.0, 1.4],
    ];
    final nodePaint = Paint()..color = const Color(0xFF2A47A8);
    for (final n in nodes) {
      final p = _seg(n[2], n[2] + 0.2);
      if (p <= 0) continue;
      canvas.drawCircle(Offset(n[0], n[1]), 8 * p, nodePaint);
    }
  }

  void _drawEllipses(Canvas canvas) {
    const center = Offset(620, 220);
    final appear = _seg(0.9, 1.4);
    if (appear <= 0) return;
    final configs = [
      [30.0, 2.2, 1.0],
      [-30.0, 2.8, -1.0],
      [90.0, 3.4, 1.0],
    ];
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..color = const Color(0xFF2FA7A0).withValues(alpha: 0.9 * appear);

    for (final cfg in configs) {
      final baseRot = cfg[0] * math.pi / 180;
      final spin = 2 * math.pi * (t / cfg[1]) * cfg[2];
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(baseRot + spin);
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: 200, height: 76),
        paint,
      );
      canvas.restore();
    }
    // Central hub.
    canvas.drawCircle(
      center,
      12,
      Paint()..color = const Color(0xFF2FA7A0).withValues(alpha: appear),
    );
  }

  void _drawComet(Canvas canvas, ui.PathMetric metric, double len) {
    if (t < 0.35) return;
    final fade = 1.0 - _seg(4.7, 5.0);
    if (fade <= 0) return;
    _dot(canvas, metric, len, (t - 0.35) % 1.6 / 1.6, 26, fade);
    if (t - 0.35 > 0.12) {
      _dot(canvas, metric, len, (t - 0.47) % 1.6 / 1.6, 16, 0.6 * fade);
    }
    if (t - 0.35 > 0.24) {
      _dot(canvas, metric, len, (t - 0.59) % 1.6 / 1.6, 10, 0.35 * fade);
    }
  }

  void _dot(
    Canvas canvas,
    ui.PathMetric metric,
    double len,
    double frac,
    double radius,
    double opacity,
  ) {
    final tangent = metric.getTangentForOffset(len * frac.clamp(0.0, 1.0));
    if (tangent == null) return;
    final pos = tangent.position;
    final shader = ui.Gradient.radial(
      pos,
      radius,
      [
        Colors.white.withValues(alpha: opacity),
        const Color(0xFF7FF0C8).withValues(alpha: opacity),
        const Color(0x007FF0C8),
      ],
      [0.0, 0.45, 1.0],
    );
    canvas.drawCircle(pos, radius, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(covariant _SplashPainter oldDelegate) =>
      oldDelegate.t != t;
}
