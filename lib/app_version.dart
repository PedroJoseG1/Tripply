import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'l10n/tripply_strings.dart';

abstract final class AppVersion {
  static final Future<String?> current = _read();

  static Future<String?> _read() async {
    const channel = MethodChannel('tripply/app_info');
    String? name;
    try {
      name = await channel.invokeMethod<String>('getVersion');
    } on MissingPluginException {
      // Widget tests and platforms without a native channel use the manifest.
    } on PlatformException {
      // The bundled manifest also works when reading package metadata fails.
    }
    if (name == null || name.trim().isEmpty) {
      try {
        final manifest = await rootBundle.loadString('pubspec.yaml');
        name = RegExp(
          r'^version:\s*([^\s+]+)',
          multiLine: true,
        ).firstMatch(manifest)?.group(1);
      } on FlutterError {
        return null;
      }
    }
    if (name == null) return null;
    final trimmed = name.trim();
    return RegExp(r'^(\d+\.\d+)\.0$').firstMatch(trimmed)?.group(1) ?? trimmed;
  }
}

class AppVersionLabel extends StatelessWidget {
  const AppVersionLabel({super.key, this.style, this.compact = false});

  final TextStyle? style;
  final bool compact;

  @override
  Widget build(BuildContext context) => FutureBuilder<String?>(
    future: AppVersion.current,
    builder: (context, snapshot) {
      final version = snapshot.data;
      if (version == null) return const SizedBox.shrink();
      final label = tr('Versión {0}', [version]);
      return Text(
        compact ? 'v$version' : label,
        semanticsLabel: label,
        style: style,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    },
  );
}
