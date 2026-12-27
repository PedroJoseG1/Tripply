import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Prefer the installed app icon, including Android's adaptive layers.
/// The fallback assets point directly to the existing launcher files.
Future<ui.Image?> loadAppIcon() async {
  const channel = MethodChannel('tripply/app_icon');
  Uint8List? bytes;
  try {
    bytes = await channel.invokeMethod<Uint8List>('getAppIcon');
  } on MissingPluginException {
    // The native channel is unavailable in widget tests.
  } on PlatformException {
    // Fall back to the bundled launcher below.
  }
  try {
    if (bytes == null || bytes.isEmpty) {
      final asset = defaultTargetPlatform == TargetPlatform.iOS
          ? 'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-60x60@3x.png'
          : 'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png';
      bytes = Uint8List.sublistView(await rootBundle.load(asset));
    }
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  } catch (_) {
    // A missing icon must not prevent playback or video export.
    return null;
  }
}
