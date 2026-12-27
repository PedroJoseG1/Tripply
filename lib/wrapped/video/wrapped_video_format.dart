import '../../l10n/tripply_strings.dart';

/// Output formats supported by the Wrapped video exporter.
class WrappedVideoFormat {
  const WrappedVideoFormat({
    required this.id,
    required String name,
    required String description,
    required this.aspectLabel,
    required this.width,
    required this.height,
  }) : _name = name,
       _description = description;

  final String id;
  final String _name;
  String get name => tr(_name);
  final String _description;
  String get description => tr(_description);
  final String aspectLabel;
  final int width;
  final int height;

  double get aspectRatio => width / height;
}

const wrappedVideoFormats = <WrappedVideoFormat>[
  WrappedVideoFormat(
    id: 'vertical',
    name: 'Vertical',
    description: 'Ideal para Reels, TikTok e historias',
    aspectLabel: '9:16',
    width: 720,
    height: 1280,
  ),
  WrappedVideoFormat(
    id: 'square',
    name: 'Cuadrado',
    description: 'Para publicaciones y carruseles',
    aspectLabel: '1:1',
    width: 1080,
    height: 1080,
  ),
  WrappedVideoFormat(
    id: 'landscape',
    name: 'Horizontal',
    description: 'Para YouTube y pantallas grandes',
    aspectLabel: '16:9',
    width: 1280,
    height: 720,
  ),
];

const defaultVideoFormatId = 'vertical';

WrappedVideoFormat wrappedVideoFormatById(String? id) {
  for (final format in wrappedVideoFormats) {
    if (format.id == id) return format;
  }
  return wrappedVideoFormats.first;
}
