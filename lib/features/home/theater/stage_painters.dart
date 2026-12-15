import 'package:flutter/material.dart';

class CinemaAuditoriumPainter extends CustomPainter {
  const CinemaAuditoriumPainter({required this.screen});

  final Rect screen;

  @override
  void paint(Canvas canvas, Size size) {
    final room = Offset.zero & size;
    canvas.save();
    canvas.clipRect(room);
    final paint = Paint();
    final horizon = screen.bottom - 6;
    final screenWall = Rect.fromLTRB(
      screen.left - 11,
      screen.top - 20,
      screen.right + 11,
      screen.bottom + 30,
    );

    canvas.drawRect(
      room,
      paint
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF180D18), Color(0xFF4A2029), Color(0xFF130D17)],
          stops: [0, .56, 1],
        ).createShader(room),
    );

    for (final right in [false, true]) {
      final edge = right ? room.right : room.left;
      final wallEdge = right ? screenWall.right : screenWall.left;
      final path = Path()
        ..moveTo(edge, 0)
        ..lineTo(wallEdge, screenWall.top)
        ..lineTo(wallEdge, horizon)
        ..lineTo(edge, size.height * .89)
        ..close();
      canvas.drawPath(
        path,
        paint
          ..shader = LinearGradient(
            begin: right ? Alignment.centerRight : Alignment.centerLeft,
            end: right ? Alignment.centerLeft : Alignment.centerRight,
            colors: const [Color(0xFF170D17), Color(0xFF633139)],
          ).createShader(path.getBounds()),
      );

      final sconce = Rect.fromCenter(
        center: Offset((edge + wallEdge) / 2, screen.center.dy),
        width: 2.5,
        height: 30,
      );
      canvas.drawOval(
        sconce.inflate(11),
        paint
          ..shader = RadialGradient(
            colors: [const Color(0xBEE3975E), Colors.transparent],
          ).createShader(sconce.inflate(11)),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(sconce, const Radius.circular(2)),
        paint
          ..shader = null
          ..color = const Color(0xFFF0BB83),
      );
    }

    final floor = Rect.fromLTRB(0, horizon + 17, size.width, size.height);
    canvas.drawRect(
      floor,
      paint
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF381C28), Color(0xFF160E19)],
        ).createShader(floor),
    );

    final spill = Rect.fromCenter(
      center: Offset(screen.center.dx, screen.bottom + 19),
      width: screen.width * 1.08,
      height: 86,
    );
    canvas.drawOval(
      spill,
      paint
        ..shader = const RadialGradient(
          colors: [Color(0x8FEBB786), Color(0x00EBB786)],
        ).createShader(spill),
    );

    _seats(canvas, paint, size, size.height - 62, 31, 23, .5);
    _seats(canvas, paint, size, size.height - 43, 43, 34, 0);
    _seats(canvas, paint, size, size.height - 22, 56, 42, .5);
    canvas.restore();
  }

  void _seats(
    Canvas canvas,
    Paint paint,
    Size size,
    double top,
    double width,
    double height,
    double stagger,
  ) {
    final step = width + 5;
    final aisle = size.width / 2;
    for (var column = 0; column * step < aisle; column++) {
      final offset = 18 + (column + stagger) * step;
      for (final x in [aisle - offset - width, aisle + offset]) {
        final seat = Rect.fromLTWH(x, top, width, height);
        final outline = RRect.fromRectAndCorners(
          seat,
          topLeft: const Radius.circular(9),
          topRight: const Radius.circular(9),
        );
        canvas.drawRRect(
          outline,
          paint
            ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF713641), Color(0xFF321525), Color(0xFF160D18)],
            ).createShader(seat),
        );
        canvas.drawRRect(
          outline.deflate(.5),
          paint
            ..shader = null
            ..color = const Color(0x80662C3A)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1,
        );
        paint.style = PaintingStyle.fill;
      }
    }
  }

  @override
  bool shouldRepaint(CinemaAuditoriumPainter oldDelegate) =>
      oldDelegate.screen != screen;
}
