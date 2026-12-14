import 'package:flutter/material.dart';

import '../data/models/taxonomy.dart';

/// Rounded tile with a hand-drawn pictogram of the equipment type:
/// barbell, dumbbell, machine, cable and bodyweight (a stick figure).
class EquipmentIcon extends StatelessWidget {
  const EquipmentIcon(this.equipment, {super.key, this.size = 40});

  final Equipment equipment;
  final double size;

  static Color colorOf(Equipment e) => switch (e) {
    Equipment.barbell => const Color(0xFF0369A1),
    Equipment.dumbbell => const Color(0xFF0D9488),
    Equipment.machine => const Color(0xFF7C3AED),
    Equipment.cable => const Color(0xFFEA580C),
    Equipment.bodyweight => const Color(0xFF059669),
  };

  @override
  Widget build(BuildContext context) {
    final c = colorOf(equipment);
    return Container(
      key: Key('equip_icon_${equipment.id}'),
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      child: CustomPaint(painter: _EquipmentPainter(equipment, c)),
    );
  }
}

class _EquipmentPainter extends CustomPainter {
  _EquipmentPainter(this.equipment, this.color);
  final Equipment equipment;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = s * 0.06;
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    Offset o(double x, double y) => Offset(x * s, y * s);
    void block(double l, double t, double r, double b, [double rad = 0.03]) {
      canvas.drawRRect(
        RRect.fromLTRBR(l * s, t * s, r * s, b * s, Radius.circular(rad * s)),
        fill,
      );
    }

    switch (equipment) {
      case Equipment.barbell:
        // Long thin bar, big plates inside small plates, collars.
        canvas.drawLine(
          o(0.07, 0.5),
          o(0.93, 0.5),
          line..strokeWidth = s * 0.05,
        );
        for (final m in [false, true]) {
          double x(double v) => m ? 1 - v : v;
          double l(double a, double b) => m ? 1 - b : a;
          double r(double a, double b) => m ? 1 - a : b;
          block(l(0.17, 0.27), 0.18, r(0.17, 0.27), 0.82, 0.025); // big plate
          block(l(0.27, 0.35), 0.30, r(0.27, 0.35), 0.70, 0.025); // small plate
          block(l(0.35, 0.39), 0.43, r(0.35, 0.39), 0.57, 0.015); // collar
          assert(x(0) >= 0);
        }
      case Equipment.dumbbell:
        // Short fat handle with two chunky heads on each side.
        canvas.drawLine(o(0.3, 0.5), o(0.7, 0.5), line..strokeWidth = s * 0.08);
        block(0.14, 0.30, 0.26, 0.70, 0.03);
        block(0.26, 0.22, 0.36, 0.78, 0.03);
        block(0.74, 0.30, 0.86, 0.70, 0.03);
        block(0.64, 0.22, 0.74, 0.78, 0.03);
      case Equipment.machine:
        // Weight stack with a guide rod, a lever arm to a post and a seat.
        canvas.drawLine(o(0.14, 0.84), o(0.86, 0.84), line);
        for (var i = 0; i < 4; i++) {
          final top = 0.34 + i * 0.12;
          block(0.2, top, 0.44, top + 0.09, 0.02);
        }
        canvas.drawLine(
          o(0.32, 0.2),
          o(0.32, 0.82),
          line..strokeWidth = s * 0.035,
        );
        line.strokeWidth = s * 0.06;
        canvas.drawLine(o(0.32, 0.24), o(0.72, 0.24), line);
        canvas.drawLine(o(0.72, 0.24), o(0.72, 0.82), line);
        canvas.drawLine(o(0.56, 0.6), o(0.8, 0.6), line);
      case Equipment.cable:
        // Pulley on a ceiling mount; cable down to a handle and a weight.
        canvas.drawLine(o(0.3, 0.12), o(0.7, 0.12), line);
        canvas.drawLine(o(0.5, 0.12), o(0.5, 0.2), line);
        canvas.drawCircle(o(0.5, 0.3), s * 0.11, line..strokeWidth = s * 0.055);
        line.strokeWidth = s * 0.04;
        canvas.drawLine(o(0.39, 0.3), o(0.39, 0.7), line);
        canvas.drawLine(o(0.61, 0.3), o(0.61, 0.52), line);
        line.strokeWidth = s * 0.06;
        canvas.drawLine(o(0.29, 0.76), o(0.49, 0.76), line);
        canvas.drawLine(o(0.39, 0.7), o(0.39, 0.76), line);
        block(0.54, 0.52, 0.68, 0.7, 0.02);
      case Equipment.bodyweight:
        // Stick figure with arms raised.
        canvas.drawCircle(o(0.5, 0.2), s * 0.085, fill);
        canvas.drawLine(o(0.5, 0.32), o(0.5, 0.6), line);
        canvas.drawLine(o(0.5, 0.4), o(0.28, 0.24), line);
        canvas.drawLine(o(0.5, 0.4), o(0.72, 0.24), line);
        canvas.drawLine(o(0.5, 0.6), o(0.35, 0.84), line);
        canvas.drawLine(o(0.5, 0.6), o(0.65, 0.84), line);
    }
  }

  @override
  bool shouldRepaint(_EquipmentPainter old) =>
      old.equipment != equipment || old.color != color;
}
