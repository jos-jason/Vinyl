import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:just_audio/just_audio.dart';

/// The one audio player in the app.
///
/// Wraps a just_audio [AudioPlayer] and reports it to audio_service, which
/// shows it in the notification and on the lock screen and sends the
/// headphone and Bluetooth buttons back here. Which songs play, and in what
/// order, is decided by `PlayerController`; this only plays and reports.
class VinylAudioHandler extends BaseAudioHandler with SeekHandler {
  VinylAudioHandler._(this.player) {
    player.playbackEventStream.listen(_broadcast);
  }

  /// Sets up the audio session and the platform media controls. Call once,
  /// before `runApp`.
  static Future<VinylAudioHandler> init() async {
    final handler = await AudioService.init(
      builder: () => VinylAudioHandler._(AudioPlayer()),
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'babymechanical.vinyl.playback',
        androidNotificationChannelName: 'Playback',
        androidNotificationOngoing: true,
        androidStopForegroundOnPause: true,
      ),
    );
    await handler._configureSession();
    return handler;
  }

  final AudioPlayer player;

  /// What the notification and lock screen show.
  void showItem(MediaItem? item) => mediaItem.add(item);

  @override
  Future<void> play() async {
    final session = await AudioSession.instance;
    if (!await session.setActive(true)) return;
    // Not awaited: the player's play() finishes only when playback next stops.
    unawaited(player.play());
  }

  @override
  Future<void> pause() => player.pause();

  @override
  Future<void> stop() async {
    await player.stop();
    await super.stop();
  }

  @override
  Future<void> seek(Duration position) => player.seek(position);

  @override
  Future<void> skipToNext() => player.seekToNext();

  /// Like most players: within the first seconds it goes back a song, after
  /// that it restarts this one.
  @override
  Future<void> skipToPrevious() async {
    if (player.position > const Duration(seconds: 3) || !player.hasPrevious) {
      await player.seek(Duration.zero);
    } else {
      await player.seekToPrevious();
    }
  }

  Future<void> _configureSession() async {
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());

    var resumeAfterInterruption = false;
    session.interruptionEventStream.listen((event) {
      if (event.begin) {
        switch (event.type) {
          case AudioInterruptionType.duck:
            player.setVolume(0.4);
          case AudioInterruptionType.pause || AudioInterruptionType.unknown:
            resumeAfterInterruption = player.playing;
            if (player.playing) pause();
        }
      } else {
        switch (event.type) {
          case AudioInterruptionType.duck:
            player.setVolume(1);
          case AudioInterruptionType.pause:
            if (resumeAfterInterruption) play();
            resumeAfterInterruption = false;
          case AudioInterruptionType.unknown:
            resumeAfterInterruption = false;
        }
      }
    });
    // Headphones unplugged: pause.
    session.becomingNoisyEventStream.listen((_) => pause());
  }

  void _broadcast(PlaybackEvent event) {
    final playing = player.playing;
    playbackState.add(
      playbackState.value.copyWith(
        controls: [
          MediaControl.skipToPrevious,
          if (playing) MediaControl.pause else MediaControl.play,
          MediaControl.skipToNext,
        ],
        systemActions: const {MediaAction.seek},
        androidCompactActionIndices: const [0, 1, 2],
        processingState: switch (player.processingState) {
          ProcessingState.idle => AudioProcessingState.idle,
          ProcessingState.loading => AudioProcessingState.loading,
          ProcessingState.buffering => AudioProcessingState.buffering,
          ProcessingState.ready => AudioProcessingState.ready,
          ProcessingState.completed => AudioProcessingState.completed,
        },
        playing: playing,
        // The system extrapolates the position from this, so it is only sent on
        // real changes (play, pause, seek), not every tick.
        updatePosition: player.position,
        bufferedPosition: player.bufferedPosition,
        speed: player.speed,
        queueIndex: event.currentIndex,
      ),
    );
  }
}
