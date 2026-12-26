import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'trip.dart';

class DetectionSettings {
  const DetectionSettings({
    this.homePoint,
    this.homeLabel,
    this.homeRadiusKm = defaultHomeRadiusKm,
    this.rejectedSignatures = const [],
  });

  static const double defaultHomeRadiusKm = 50;
  static const double minHomeRadiusKm = 10;
  static const double maxHomeRadiusKm = 200;

  /// Manual home. When null the app infers it from the gallery.
  final GeoPoint? homePoint;
  final String? homeLabel;
  final double homeRadiusKm;

  /// Normalised fingerprints of trips the user rejected.
  final List<String> rejectedSignatures;

  bool get hasManualHome => homePoint != null && homePoint!.isValid;

  DetectionSettings withHome(GeoPoint? point, String? label) =>
      DetectionSettings(
        homePoint: point,
        homeLabel: point == null ? null : label,
        homeRadiusKm: homeRadiusKm,
        rejectedSignatures: rejectedSignatures,
      );

  DetectionSettings withRadius(double radius) => DetectionSettings(
    homePoint: homePoint,
    homeLabel: homeLabel,
    homeRadiusKm: radius.clamp(minHomeRadiusKm, maxHomeRadiusKm),
    rejectedSignatures: rejectedSignatures,
  );

  DetectionSettings reject(Trip trip) {
    final signature = signatureForTrip(trip);
    if (rejectedSignatures.contains(signature)) return this;
    return DetectionSettings(
      homePoint: homePoint,
      homeLabel: homeLabel,
      homeRadiusKm: homeRadiusKm,
      rejectedSignatures: List.unmodifiable([...rejectedSignatures, signature]),
    );
  }

  DetectionSettings accept(Trip trip) {
    final signature = signatureForTrip(trip);
    if (!rejectedSignatures.contains(signature)) return this;
    return DetectionSettings(
      homePoint: homePoint,
      homeLabel: homeLabel,
      homeRadiusKm: homeRadiusKm,
      rejectedSignatures: List.unmodifiable(
        rejectedSignatures.where((item) => item != signature),
      ),
    );
  }

  bool isRejected(Trip trip) =>
      rejectedSignatures.contains(signatureForTrip(trip));

  Map<String, dynamic> toJson() => {
    'homePoint': homePoint?.toJson(),
    'homeLabel': homeLabel,
    'homeRadiusKm': homeRadiusKm,
    'rejectedSignatures': rejectedSignatures,
  };

  factory DetectionSettings.fromJson(Map<String, dynamic> json) {
    GeoPoint? home;
    final rawHome = json['homePoint'];
    if (rawHome is Map) {
      final point = GeoPoint.fromJson(rawHome.cast<String, dynamic>());
      if (point.isValid) home = point;
    }
    final radius = (json['homeRadiusKm'] as num?)?.toDouble();
    return DetectionSettings(
      homePoint: home,
      homeLabel: home == null ? null : json['homeLabel'] as String?,
      homeRadiusKm: (radius ?? defaultHomeRadiusKm).clamp(
        minHomeRadiusKm,
        maxHomeRadiusKm,
      ),
      rejectedSignatures: [
        for (final item in json['rejectedSignatures'] as List? ?? const [])
          if (item is String && item.isNotEmpty) item,
      ],
    );
  }

  @override
  bool operator ==(Object other) =>
      other is DetectionSettings &&
      other.homePoint?.latitude == homePoint?.latitude &&
      other.homePoint?.longitude == homePoint?.longitude &&
      other.homeLabel == homeLabel &&
      other.homeRadiusKm == homeRadiusKm &&
      _listEquals(other.rejectedSignatures, rejectedSignatures);

  @override
  int get hashCode => Object.hash(
    homePoint?.latitude,
    homePoint?.longitude,
    homeLabel,
    homeRadiusKm,
    Object.hashAll(rejectedSignatures),
  );
}

bool _listEquals(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Stable fingerprint used to avoid proposing the same rejected trip again.
String signatureForTrip(Trip trip) {
  String day(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}${date.month.toString().padLeft(2, '0')}${date.day.toString().padLeft(2, '0')}';
  final stopKey = trip.stops.isEmpty
      ? (trip.albumName ?? '').trim().toLowerCase()
      : '${trip.stops.first.latitude.toStringAsFixed(2)},${trip.stops.first.longitude.toStringAsFixed(2)}';
  final destination = trip.destination.trim().toLowerCase();
  return '$destination|$stopKey|${day(trip.startDate)}|${day(trip.endDate)}';
}

/// Local sidecar JSON for home settings and rejected-trip learning.
/// Does not use the database or shared_preferences.
class DetectionSettingsStore {
  DetectionSettingsStore({Future<Directory> Function()? directoryProvider})
    : _directoryProvider = directoryProvider ?? getApplicationSupportDirectory;

  static const fileName = 'tripply_detection_settings_v1.json';

  final Future<Directory> Function() _directoryProvider;

  Future<File> _file() async {
    final root = await _directoryProvider();
    return File('${root.path}/$fileName');
  }

  Future<DetectionSettings> load() async {
    try {
      final file = await _file();
      if (!await file.exists()) return const DetectionSettings();
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) return const DetectionSettings();
      return DetectionSettings.fromJson(decoded.cast<String, dynamic>());
    } catch (_) {
      return const DetectionSettings();
    }
  }

  Future<void> save(DetectionSettings settings) async {
    try {
      final file = await _file();
      await file.parent.create(recursive: true);
      final staging = File(
        '${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
      );
      await staging.writeAsString(jsonEncode(settings.toJson()), flush: true);
      try {
        await staging.rename(file.path);
      } catch (_) {
        if (await file.exists()) await file.delete();
        await staging.rename(file.path);
      }
    } catch (_) {
      // Settings persistence is best-effort.
    }
  }
}
