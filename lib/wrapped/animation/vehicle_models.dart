import 'dart:math' as math;
import 'dart:ui';

import '../../trips/trip.dart';

typedef Vertex3 = (double x, double y, double z);
typedef _Section = (double x, double halfWidth, double bottom, double top);
typedef _Wheel = ({double x, double width, double z, double radius});

const _glass = Color(0xFF306687);
const _ice = Color(0xFF9BDEF4);
const _white = Color(0xFFFFF8E8);
const _dark = Color(0xFF13213A);
const _light = Color(0xFFFFE997);
const _red = Color(0xFFFF5959);

/// Original low-poly models, built once and shared by every video frame.
final vehicleModels = {
  TripTransport.car: _car(),
  TripTransport.bus: _bus(),
  TripTransport.train: _train(),
  TripTransport.plane: _plane(),
  TripTransport.boat: _boat(),
};

class VehicleFace {
  VehicleFace(this.vertices, this.color, {this.isWheel = false})
    : light = _lighting(vertices);

  final List<Vertex3> vertices;
  final Color? color;
  final double light;
  final bool isWheel;

  // A light above and ahead of the model illuminates its roof and nose.
  static double _lighting(List<Vertex3> vertices) {
    final (x, y, z) = vertices[0];
    final (ax, ay, az) = vertices[1];
    final (bx, by, bz) = vertices[2];
    final nx = (ay - y) * (bz - z) - (az - z) * (by - y);
    final ny = (az - z) * (bx - x) - (ax - x) * (bz - z);
    final nz = (ax - x) * (by - y) - (ay - y) * (bx - x);
    final length = math.sqrt(nx * nx + ny * ny + nz * nz);
    if (length == 0) return .7;
    final diffuse = (.36 * nx - .24 * ny + .9 * nz) / length;
    return (.72 + .32 * diffuse).clamp(.48, 1.0);
  }
}

class VehicleModel {
  final faces = <VehicleFace>[];
  final wheels = <_Wheel>[];

  // Join successive cross sections with outward-facing panels. A missing
  // material uses the current Wrapped's accent color.
  void _body(List<_Section> sections, [Color? color]) {
    List<Vertex3> ring(_Section section) {
      final (x, w, low, high) = section;
      return [(x, -w, low), (x, w, low), (x, w, high), (x, -w, high)];
    }

    var previous = ring(sections.first);
    faces.add(VehicleFace(previous.reversed.toList(), color));
    for (final section in sections.skip(1)) {
      final next = ring(section);
      for (var i = 0; i < 4; i++) {
        final j = (i + 1) % 4;
        faces.add(
          VehicleFace([previous[i], previous[j], next[j], next[i]], color),
        );
      }
      previous = next;
    }
    faces.add(VehicleFace(previous, color));
  }

  void _box(
    double x1,
    double x2,
    double width,
    double low,
    double high, [
    Color? color,
  ]) {
    _body([(x1, width, low, high), (x2, width, low, high)], color);
  }

  void _sides(
    double left,
    double right,
    double width,
    double low,
    double high,
    Color color,
  ) {
    for (final y in [width, -width]) {
      final panel = <Vertex3>[
        (left, y, low),
        (left, y, high),
        (right, y, high),
        (right, y, low),
      ];
      faces.add(VehicleFace(y > 0 ? panel : panel.reversed.toList(), color));
    }
  }

  void _lights(double x, double width, double z, {bool rear = false}) {
    for (final y in [width, -width]) {
      final panel = <Vertex3>[
        (x, y - 3, z - 2),
        (x, y + 3, z - 2),
        (x, y + 3, z + 2),
        (x, y - 3, z + 2),
      ];
      faces.add(
        VehicleFace(
          rear ? panel.reversed.toList() : panel,
          rear ? _red : _light,
        ),
      );
    }
  }

  void _wheels(double width, double z, double radius, List<double> positions) {
    for (final x in positions) {
      wheels.add((x: x, width: width, z: z, radius: radius));
      // The tread is a cylinder with its axle across the vehicle.
      for (var i = 0; i < 12; i++) {
        final a = i * math.pi / 6;
        final b = (i + 1) * math.pi / 6;
        final x1 = x + radius * math.cos(a);
        final x2 = x + radius * math.cos(b);
        final z1 = z + radius * math.sin(a);
        final z2 = z + radius * math.sin(b);
        faces.add(
          VehicleFace(
            [
              (x1, -width, z1),
              (x1, width, z1),
              (x2, width, z2),
              (x2, -width, z2),
            ],
            _dark,
            isWheel: true,
          ),
        );
      }
    }
  }
}

VehicleModel _car() {
  final model = VehicleModel()
    .._body([
      (-48, 15, -12, -3),
      (-43, 19, -13, 5),
      (24, 19, -13, 5),
      (45, 17, -12, 1),
      (48, 15, -10, -5),
    ])
    .._body([
      (-31, 16, 5, 6),
      (-21, 16, 5, 20),
      (10, 16, 5, 20),
      (25, 16, 5, 6),
    ], _glass)
    .._box(-22, 11, 16.4, 20, 22)
    .._box(-7, -4, 16.4, 5, 20)
    .._sides(-18, -9, 16.6, 15, 17, _ice)
    .._sides(-2, 9, 16.6, 15, 17, _ice)
    .._sides(-13, -7, 19.2, 1, 3, _white)
    .._sides(10, 16, 19.2, 1, 3, _white)
    .._lights(48.2, 10, -7)
    .._lights(-48.2, 10, -7, rear: true)
    .._wheels(19.5, -12, 9, [-30, 30]);
  return model;
}

VehicleModel _bus() {
  final model = VehicleModel()
    .._box(-48, 48, 18, -15, 20)
    .._box(-44, 44, 17, 20, 23, _white)
    .._box(-31, -8, 11, 23, 25, _glass)
    .._box(47, 49, 16, 1, 17, _glass)
    .._sides(-48, 48, 18.2, -9, -5, _white)
    .._lights(48.2, 11, -11)
    .._lights(-48.2, 11, -11, rear: true)
    .._wheels(18.5, -15, 8, [-31, 31]);
  for (final x in const [-43.0, -26.0, -9.0, 8.0, 25.0]) {
    model
      .._sides(x, x + 14, 18.4, 1, 17, _glass)
      .._sides(x + 2, x + 12, 18.6, 13, 15, _ice);
  }
  return model;
}

VehicleModel _train() {
  const silver = Color(0xFFBAC6D4);
  const glazing = Color(0xFF18354C);
  final model = VehicleModel();
  // The ends taper into two driving cabs, with a passenger coach between them.
  for (final (left, right) in const [
    (-73.0, -31.0),
    (-28.0, 28.0),
    (31.0, 73.0),
  ]) {
    model
      .._box(left, right, 10, -8, 10, _white)
      .._box(left, right, 9, -11, -8, _dark)
      .._box(left, right, 8.6, 10, 12, silver)
      .._box(left + 1, right - 1, 6, 12, 13, _white)
      .._sides(left, right, 10.1, -6, -3, const Color(0xFF38485B))
      .._sides(left, right, 10.2, -2, 0, _red)
      .._sides(left, right, 10.2, 1, 8, glazing);

    final door = left < -30 ? right - 8 : left + 2;
    for (var x = left + 2; x + 5 < right; x += 7) {
      if (x + 5 > door && x < door + 6) continue;
      model
        .._sides(x, x + 5, 10.4, 2, 7, _glass)
        .._sides(x + .5, x + 4.5, 10.5, 5.5, 6.7, _ice);
    }
    model
      .._sides(door, door + 6, 10.5, -7, 9, silver)
      .._sides(door + 1, door + 5, 10.6, 1, 7, glazing)
      .._sides(door + 2.8, door + 3.2, 10.7, -7, 9, _dark);
    // Two bogies per coach, each with a pair of steel axles.
    for (final bogie in [left + 7, right - 7]) {
      model
        .._box(bogie - 6, bogie + 6, 8, -13, -9, _dark)
        .._wheels(8.5, -13, 2.8, [bogie - 3.2, bogie + 3.2]);
    }
  }
  for (final joint in const [-29.5, 29.5]) {
    model
      .._box(joint - 1.5, joint + 1.5, 7.5, -8, 9, _dark)
      .._box(joint - .5, joint + .5, 8, -8, 9.5, const Color(0xFF55677B));
  }
  model
    .._body([
      (73, 10, -8, 10),
      (79, 9.5, -8, 8),
      (86, 7, -7, 3),
      (92, 3, -5, -1),
    ], _white)
    .._body([
      (-92, 3, -5, -1),
      (-86, 7, -7, 3),
      (-79, 9.5, -8, 8),
      (-73, 10, -8, 10),
    ], _white)
    .._body([
      (72, 10.2, 1, 10.7),
      (79, 9.7, 1, 8.4),
      (84, 7.9, 1, 5.2),
    ], glazing)
    .._body([
      (-84, 7.9, 1, 5.2),
      (-79, 9.7, 1, 8.4),
      (-72, 10.2, 1, 10.7),
    ], glazing)
    .._body([(84, 8, -4, -2), (89, 5, -4, -2), (92.2, 3.1, -4, -2)], _red)
    .._body([(-92.2, 3.1, -4, -2), (-89, 5, -4, -2), (-84, 8, -4, -2)], _red)
    .._lights(92.4, 2.3, -3)
    .._lights(-92.4, 2.3, -3, rear: true)
    .._box(-22, -9, 5, 13, 14.5, silver)
    .._box(12, 21, 5, 13, 14.5, silver);

  // Raised diamond pantograph and its contact strip.
  for (final side in const [-1.0, 1.0]) {
    final arm = <Vertex3>[
      (0, side * 2, 13),
      (side * 7, side * 2, 18),
      (0, side * 2, 23),
      (0, side * 2, 21.5),
      (side * 5, side * 2, 18),
      (0, side * 2, 14.5),
    ];
    model.faces.add(VehicleFace(arm, _dark));
    model.faces.add(VehicleFace(arm.reversed.toList(), _dark));
  }
  model._box(-1, 1, 8, 22.5, 24, _dark);
  return model;
}

VehicleModel _plane() {
  final model = VehicleModel()
    .._body([(-24, 49, -3, 0), (-13, 49, -3, 0), (15, 8, -3, 0)])
    .._body([(-48, 22, 1, 4), (-40, 22, 1, 4), (-28, 4, 1, 4)])
    .._body([
      (-49, 3, -2, 4),
      (-30, 8, -7, 8),
      (31, 9, -8, 9),
      (45, 7, -6, 5),
      (53, 1, -1, 1),
    ], _white)
    .._body([(-49, 1, 4, 23), (-40, 1, 4, 23), (-25, 1, 4, 7)])
    .._body([(29, 9.2, 2, 9.4), (38, 8.3, 2, 7.6)], _glass)
    .._sides(-25, 25, 9.1, 0, 3, _glass);
  for (final y in const [-25.0, 25.0]) {
    final motor = <Vertex3>[
      (-14, y - 4, 1),
      (2, y - 4, 1),
      (2, y + 4, 1),
      (-14, y + 4, 1),
    ];
    model.faces.add(VehicleFace(motor, _white));
  }
  return model;
}

VehicleModel _boat() {
  final model = VehicleModel()
    .._body([
      (-48, 17, -15, 0),
      (22, 17, -15, 0),
      (43, 10, -11, 5),
      (52, 1, -4, 10),
    ])
    .._box(-42, 18, 16, 0, 2, _white)
    .._box(-32, 14, 13, 2, 15, _white)
    .._box(-34, 16, 14, 15, 18)
    .._box(-25, -14, 6, 18, 26, _dark)
    .._box(-25, -14, 6.2, 23, 25, _red)
    .._box(13, 15, 11, 6, 14, _glass)
    .._sides(-46, 22, 17.3, -10, -7, _white);
  for (final x in const [-27.0, -14.0, -1.0]) {
    model._sides(x, x + 10, 13.3, 6, 14, _glass);
  }
  return model;
}
