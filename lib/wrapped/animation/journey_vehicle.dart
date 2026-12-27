import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/rendering.dart' show Matrix4;

import '../../trips/trip.dart';
import 'vehicle_models.dart';

/// Hold briefly at both ends so the departure and arrival are visible.
double vehicleProgress(double progress) {
  final t = _movingFraction(progress);
  return t * t * (3 - 2 * t);
}

double _movingFraction(double progress) =>
    ((progress - .2) / .68).clamp(0.0, 1.0);

/// Model-space motion is evaluated from the video clock, so a seek, a replay
/// and an export all produce the same pose. The camera stays on the route.
class VehicleMotion {
  const VehicleMotion._({
    this.lift = 0,
    this.pitch = 0,
    this.roll = 0,
    this.speed = 0,
    this.phase = 0,
  });

  static const still = VehicleMotion._();
  final double lift;
  final double pitch;
  final double roll;
  final double speed;
  final double phase;

  factory VehicleMotion.forLeg(
    TripTransport transport,
    double progress,
    Duration duration, {
    double turn = 0,
  }) {
    final t = _movingFraction(progress);
    if (t == 0 || t == 1) return still;
    final speed = 4 * t * (1 - t);
    final acceleration = (1 - 2 * t) * speed;
    final seconds =
        duration.inMicroseconds * progress / Duration.microsecondsPerSecond;
    final phase = seconds * 2 * math.pi;
    final bend = turn.clamp(-1.0, 1.0) * speed;
    switch (transport) {
      case TripTransport.car:
      case TripTransport.bus:
        final bus = transport == TripTransport.bus;
        final bounce = phase * (bus ? 1.65 : 2.8);
        return VehicleMotion._(
          lift:
              speed *
              (bus ? 1.6 : 1.1) *
              (math.sin(bounce) + .25 * math.sin(bounce * 1.6)),
          pitch:
              acceleration * (bus ? .055 : .075) +
              .012 * speed * math.sin(bounce - .8),
          roll:
              bend * (bus ? .085 : .055) + .012 * speed * math.sin(bounce * .6),
          speed: speed,
        );
      case TripTransport.boat:
        final wave = phase * .72;
        return VehicleMotion._(
          lift: speed * 3.2 * math.sin(wave),
          pitch: speed * .065 * math.sin(wave - .7),
          roll: speed * .105 * math.sin(wave * .8 + .5),
          speed: speed,
          phase: wave,
        );
      case TripTransport.train:
        return VehicleMotion._(
          lift: .45 * speed * math.sin(phase * 2.2),
          roll: .035 * bend,
          speed: speed,
        );
      case TripTransport.plane:
        return VehicleMotion._(
          pitch: .12 * acceleration,
          roll: .045 * speed * math.sin(phase * .6),
          speed: speed,
        );
    }
  }
}

/// Projects the model into the same canvas used by the preview and MP4 encoder.
void drawJourneyVehicle(
  Canvas canvas, {
  required TripTransport transport,
  required Tangent tangent,
  required double distance,
  required Color accent,
  VehicleMotion motion = VehicleMotion.still,
}) {
  final model = vehicleModels[transport]!;
  final angle = math.atan2(tangent.vector.dy / .62, tangent.vector.dx);
  final view = _VehicleView(math.cos(angle), math.sin(angle));
  final body = _BodyPose(motion);
  canvas.save();
  canvas.translate(tangent.position.dx, tangent.position.dy);
  canvas.scale(1.35);
  if (transport == TripTransport.boat && motion.speed > 0) {
    _drawWake(canvas, view, motion);
  }
  if (transport == TripTransport.train) {
    _drawRails(canvas, view, distance / 1.35);
  } else {
    canvas.drawOval(
      const Rect.fromLTWH(-48, 9, 96, 25),
      Paint()
        ..color = const Color(0x99061120)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
  }

  final visible = <({Path path, Color color, double depth})>[];
  for (final face in model.faces) {
    final vertices = [
      for (final vertex in face.vertices)
        view.project(face.isWheel ? vertex : body.transform(vertex)),
    ];
    final a = vertices[1].point - vertices[0].point;
    final b = vertices[2].point - vertices[0].point;
    if (a.dx * b.dy - a.dy * b.dx <= 0) continue;
    final path = Path()
      ..addPolygon([for (final vertex in vertices) vertex.point], true);
    final depth =
        vertices.fold<double>(0, (total, vertex) => total + vertex.depth) /
        vertices.length;
    final base = face.color ?? accent;
    final color = Color.lerp(const Color(0xFF091728), base, face.light)!;
    visible.add((path: path, color: color, depth: depth));
  }
  visible.sort((a, b) => a.depth.compareTo(b.depth));
  final paint = Paint()..strokeJoin = StrokeJoin.round;
  for (final face in visible) {
    canvas.drawPath(
      face.path,
      paint
        ..color = face.color
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      face.path,
      paint
        ..color = face.color.withValues(alpha: .8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = .65,
    );
  }
  for (final wheel in model.wheels) {
    if (view.cosine.abs() < .04) break;
    // The near wheel is visible through the wheel arch. The hub rotates with
    // distance travelled, so seeking and exporting give the same frame.
    final side = view.cosine < 0 ? -1.0 : 1.0;
    final center = view.project((wheel.x, side * wheel.width, wheel.z)).point;
    final horizontal = view.project((wheel.radius, 0, 0)).point;
    final vertical = view.project((0, 0, wheel.radius)).point;
    canvas.save();
    canvas.translate(center.dx, center.dy);
    final wheelPlane = Matrix4.identity()
      ..setEntry(0, 0, horizontal.dx)
      ..setEntry(1, 0, horizontal.dy)
      ..setEntry(0, 1, vertical.dx)
      ..setEntry(1, 1, vertical.dy);
    canvas.transform(wheelPlane.storage);
    canvas.rotate(-distance / (wheel.radius * 1.35));
    paint.style = PaintingStyle.fill;
    canvas.drawCircle(Offset.zero, 1, paint..color = const Color(0xFF101A29));
    canvas.drawCircle(Offset.zero, .58, paint..color = const Color(0xFFE2E9F1));
    for (var i = 0; i < 3; i++) {
      canvas.rotate(math.pi / 3);
      canvas.drawRect(
        const Rect.fromLTWH(-.5, -.07, 1, .14),
        paint..color = const Color(0xFF263849),
      );
    }
    canvas.restore();
  }
  canvas.restore();
}

/// Draw the short section of track underneath the train in its local plane.
/// The sleepers move backwards by exactly the distance covered by the wheels.
void _drawRails(Canvas canvas, _VehicleView view, double distance) {
  const halfLength = 112.0;
  const spacing = 9.0;
  final paint = Paint()..strokeCap = StrokeCap.round;
  Offset point(double x, double y) => view.project((x, y, -16)).point;

  canvas.drawLine(
    point(-halfLength, 0),
    point(halfLength, 0),
    paint
      ..strokeWidth = 22
      ..color = const Color(0x6607182C)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
  );
  paint.maskFilter = null;
  for (
    var x = -halfLength - distance % spacing;
    x <= halfLength;
    x += spacing
  ) {
    if (x < -halfLength) continue;
    final opacity = ((halfLength - x.abs()) / 12).clamp(0.0, 1.0);
    canvas.drawLine(
      point(x, -12),
      point(x, 12),
      paint
        ..strokeWidth = 3.2
        ..color = const Color(0xFF57473F).withValues(alpha: opacity),
    );
  }
  for (final side in const [-8.0, 8.0]) {
    final start = point(-halfLength, side);
    final end = point(halfLength, side);
    canvas.drawLine(
      start,
      end,
      paint
        ..strokeWidth = 3
        ..color = const Color(0xFF172638),
    );
    canvas.drawLine(
      start,
      end,
      paint
        ..strokeWidth = 1.5
        ..color = const Color(0xFFBDCADA),
    );
  }
}

/// Let the hull rock independently of the waterline and keep the wheel
/// axles on the road while the chassis responds to acceleration and turns.
class _BodyPose {
  _BodyPose(VehicleMotion motion)
    : lift = motion.lift,
      pitchCos = math.cos(motion.pitch),
      pitchSin = math.sin(motion.pitch),
      rollCos = math.cos(motion.roll),
      rollSin = math.sin(motion.roll);

  final double lift;
  final double pitchCos;
  final double pitchSin;
  final double rollCos;
  final double rollSin;

  Vertex3 transform(Vertex3 vertex) {
    final (x, y, z) = vertex;
    final raised = y * rollSin + z * rollCos;
    return (
      x * pitchCos - raised * pitchSin,
      y * rollCos - z * rollSin,
      x * pitchSin + raised * pitchCos + lift,
    );
  }
}

void _drawWake(Canvas canvas, _VehicleView view, VehicleMotion motion) {
  final paint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  for (final side in const [-1.0, 1.0]) {
    for (var i = 0; i < 3; i++) {
      final length = (30 + i * 10) * motion.speed;
      final width = 8.0 + i * 4;
      final ripple = math.sin(motion.phase - i * .8);
      final start = view.project((-44, side * width, -12)).point;
      final control = view.project((
        -46 - length * .5,
        side * (width + 4 + ripple),
        -12,
      )).point;
      final end = view.project((
        -46 - length,
        side * (width + length * .38),
        -12,
      )).point;
      canvas.drawPath(
        Path()
          ..moveTo(start.dx, start.dy)
          ..quadraticBezierTo(control.dx, control.dy, end.dx, end.dy),
        paint
          ..strokeWidth = 2.5 - i * .5
          ..color = const Color(
            0xFFE5FAFF,
          ).withValues(alpha: motion.speed * (.7 - i * .16)),
      );
    }
  }
}

/// Orthographic camera looking down on a vehicle with its nose along +X.
/// Y is lateral, Z is height. Depth is used to paint the visible faces back to front.
class _VehicleView {
  const _VehicleView(this.cosine, this.sine);
  final double cosine;
  final double sine;

  ({Offset point, double depth}) project(Vertex3 vertex) {
    final (x, y, z) = vertex;
    final forward = x * sine + y * cosine;
    return (
      point: Offset(x * cosine - y * sine, forward * .62 - z * .785),
      depth: forward * .785 + z * .62,
    );
  }
}
