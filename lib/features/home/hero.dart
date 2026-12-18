import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';

class RenewalBanner extends StatelessWidget {
  final VoidCallback onTap;
  const RenewalBanner({super.key, required this.onTap});
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final small = box.maxWidth < 590;
      final inset = small ? 20.0 : 32.0;
      return DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(
            colors: [Color(0xff412484), Color(0xff6343ba), Color(0xff8862db)],
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(painter: CertificateArt(small)),
              ),
              Padding(
                padding: EdgeInsets.all(inset),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(
                          Icons.autorenew_rounded,
                          size: 17,
                          color: Color(0xffe9ddff),
                        ),
                        SizedBox(width: 7),
                        Flexible(
                          child: Text(
                            'E.FIRMA VIGENTE',
                            style: TextStyle(
                              fontSize: 11,
                              letterSpacing: 1.6,
                              fontWeight: FontWeight.w700,
                              color: Color(0xffefe8ff),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Renueva tu e.firma',
                      style: context.type.headlineMedium!.copyWith(
                        fontSize: small ? 23 : 32,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      width: small
                          ? box.maxWidth - 2 * inset
                          : box.maxWidth * .52,
                      child: const Text(
                        'Genera tu archivo .ren y una nueva llave privada para continuar en CertiSAT.',
                        style: TextStyle(color: Color(0xfff4efff), height: 1.5),
                      ),
                    ),
                    const SizedBox(height: 22),
                    FilledButton.icon(
                      onPressed: onTap,
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: const Color(0xff4a2899),
                      ),
                      label: const Text('Renovar e.firma'),
                      iconAlignment: IconAlignment.end,
                      icon: const Icon(Icons.arrow_forward_rounded, size: 19),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class CertificateArt extends CustomPainter {
  final bool small;
  CertificateArt(this.small);
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = Colors.white.withValues(alpha: .12);
    for (int i = 0; i < 14; i++) {
      final y = size.height - i * 6;
      canvas.drawPath(
        Path()
          ..moveTo(size.width * .28, size.height + 24)
          ..cubicTo(
            size.width * .64,
            y + 60,
            size.width * .7,
            -i * 8,
            size.width + 24,
            76 - i * 8,
          ),
        paint,
      );
    }
    if (small) return;
    canvas.translate(size.width * .79, size.height * .5);
    final scale = math.min(size.width / 850, size.height / 242);
    canvas.scale(scale);
    void tile(Rect rect, Color color, double radius) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(radius)),
        Paint()..color = color,
      );
    }

    canvas.drawCircle(
      Offset.zero,
      118,
      Paint()..color = Colors.white.withValues(alpha: .07),
    );
    canvas.drawCircle(Offset.zero, 144, paint);
    canvas.save();
    canvas.rotate(-.20);
    tile(const Rect.fromLTWH(-85, -68, 127, 150), const Color(0xffb89dfb), 14);
    canvas.restore();
    canvas.save();
    canvas.rotate(.13);
    final sheet = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-58, -83, 127, 158),
      const Radius.circular(14),
    );
    canvas.drawShadow(
      Path()..addRRect(sheet),
      const Color(0xff301368),
      14,
      false,
    );
    canvas.drawRRect(
      sheet,
      Paint()
        ..shader = const LinearGradient(
          colors: [Colors.white, Color(0xffe5ddff)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ).createShader(sheet.outerRect),
    );
    tile(const Rect.fromLTWH(-39, -59, 50, 8), const Color(0xff7958cf), 4);
    for (int i = 0; i < 3; i++) {
      tile(
        Rect.fromLTWH(-39, -34 + i * 15, i == 2 ? 58 : 87, 6),
        const Color(0xffc9b9f6),
        3,
      );
    }
    canvas.drawPath(
      Path()
        ..moveTo(-40, 45)
        ..cubicTo(-8, 16, -35, 22, -30, 44)
        ..cubicTo(-26, 57, -15, 22, -12, 40)
        ..quadraticBezierTo(-10, 48, 4, 34),
      Paint()
        ..color = const Color(0xff7958cf)
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
    const center = Offset(57, 47);
    canvas.drawCircle(center, 39, Paint()..color = const Color(0xff392078));
    canvas.drawCircle(center, 33, Paint()..color = const Color(0xff94f2d0));
    canvas.drawPath(
      Path()
        ..moveTo(43, 47)
        ..lineTo(53, 57)
        ..lineTo(72, 36),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 6
        ..color = const Color(0xff195b52),
    );
    for (final p in [
      const Offset(108, -54),
      const Offset(-125, 22),
      const Offset(130, 58),
    ]) {
      canvas.drawPath(
        Path()
          ..moveTo(p.dx, p.dy - 11)
          ..relativeQuadraticBezierTo(1, 10, 10, 11)
          ..relativeQuadraticBezierTo(-9, 1, -10, 11)
          ..relativeQuadraticBezierTo(-1, -10, -10, -11)
          ..relativeQuadraticBezierTo(9, -1, 10, -11),
        Paint()..color = Colors.white,
      );
    }
  }

  @override
  bool shouldRepaint(CertificateArt oldDelegate) => oldDelegate.small != small;
}
