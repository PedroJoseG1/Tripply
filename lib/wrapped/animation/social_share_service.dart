import 'package:flutter/services.dart';

enum SocialTarget { instagram, tiktok }

extension SocialTargetLabel on SocialTarget {
  String get label => switch (this) {
    SocialTarget.instagram => 'Instagram',
    SocialTarget.tiktok => 'TikTok',
  };
}

/// Opens Instagram/TikTok directly with the exported video when the platform
/// allows it. Callers always keep the generic system share sheet as fallback.
abstract interface class SocialShareService {
  Future<Map<SocialTarget, bool>> availableTargets();

  Future<bool> shareTo(SocialTarget target, String videoPath);
}

class MethodChannelSocialShareService implements SocialShareService {
  const MethodChannelSocialShareService({
    MethodChannel channel = const MethodChannel('tripply/social_share'),
  }) : _channel = channel;

  final MethodChannel _channel;

  @override
  Future<Map<SocialTarget, bool>> availableTargets() async {
    try {
      final raw = await _channel.invokeMethod<Object?>('availableTargets');
      if (raw is! Map) {
        return const {
          SocialTarget.instagram: false,
          SocialTarget.tiktok: false,
        };
      }
      return {
        SocialTarget.instagram: raw['instagram'] == true,
        SocialTarget.tiktok: raw['tiktok'] == true,
      };
    } catch (_) {
      return const {SocialTarget.instagram: false, SocialTarget.tiktok: false};
    }
  }

  @override
  Future<bool> shareTo(SocialTarget target, String videoPath) async {
    try {
      final result = await _channel.invokeMethod<bool>('shareTo', {
        'target': target.name,
        'path': videoPath,
      });
      return result == true;
    } catch (_) {
      return false;
    }
  }
}
