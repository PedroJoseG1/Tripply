import 'dart:async';

import 'package:just_audio/just_audio.dart';

/// Small abstraction over the preview player so the animation page can keep
/// working silently when audio playback is unavailable.
abstract interface class MusicPreviewPlayer {
  Future<void> loadAsset(String assetPath);

  Future<void> loadFile(String path);

  Future<void> playFrom(Duration position);

  Future<void> resume();

  Future<void> pause();

  Future<void> stop();

  Future<void> dispose();
}

/// Plays packaged tracks and local files through just_audio.
class JustAudioPreviewPlayer implements MusicPreviewPlayer {
  AudioPlayer? _player;

  AudioPlayer _ensurePlayer() {
    final existing = _player;
    if (existing != null) return existing;
    final player = AudioPlayer();
    _player = player;
    return player;
  }

  @override
  Future<void> loadAsset(String assetPath) async {
    final player = _ensurePlayer();
    await player.setLoopMode(LoopMode.one);
    await player.setAsset(assetPath);
  }

  @override
  Future<void> loadFile(String path) async {
    final player = _ensurePlayer();
    await player.setLoopMode(LoopMode.one);
    await player.setFilePath(path);
  }

  @override
  Future<void> playFrom(Duration position) async {
    final player = _ensurePlayer();
    final duration = player.duration;
    var target = position;
    if (duration != null && duration > Duration.zero && position >= duration) {
      target = Duration(
        microseconds: position.inMicroseconds % duration.inMicroseconds,
      );
    }
    await player.seek(target);
    await resume();
  }

  @override
  Future<void> resume() async {
    final player = _player;
    if (player == null) return;
    unawaited(player.play().catchError((_) {}));
  }

  @override
  Future<void> pause() async {
    await _player?.pause();
  }

  @override
  Future<void> stop() async {
    await _player?.stop();
  }

  @override
  Future<void> dispose() async {
    final player = _player;
    _player = null;
    if (player != null) {
      await player.dispose();
    }
  }
}
