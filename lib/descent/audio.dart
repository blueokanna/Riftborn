import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum ShaftSound {
  gate,
  echo,
  impact,
  turn,
  reward;

  String get asset => 'descent/audio/$name.wav';
}

class DescentAudio extends ChangeNotifier {
  DescentAudio(this.store);
  final SharedPreferencesAsync store;
  static const _key = 'riftborn.descent.muted';
  AudioPlayer? _music, _activeEffect;
  final _effects = <ShaftSound, AudioPlayer>{};
  bool _muted = false;
  bool _closed = false;
  bool _suspended = false;
  Future<void> _pending = Future.value();

  bool get muted => _muted;

  Future<void> load() => _enqueue(() async {
    _muted = await store.getBool(_key) ?? false;
    if (_closed) return;
    notifyListeners();
    await _updateMusic();
  });

  void toggle() {
    _muted = !_muted;
    notifyListeners();
    final value = _muted;
    unawaited(
      _enqueue(() async {
        await _updateMusic();
        await store.setBool(_key, value);
      }),
    );
  }

  void suspend(bool value) {
    if (_suspended == value) return;
    _suspended = value;
    unawaited(_enqueue(_updateMusic));
  }

  Future<void> _updateMusic() async {
    if (_muted || _suspended) {
      await _music?.pause();
      await _activeEffect?.stop();
      _activeEffect = null;
    } else if (_music case final player?) {
      await player.resume();
    } else {
      final player = AudioPlayer()..positionUpdater = null;
      _music = player;
      try {
        await player.setReleaseMode(ReleaseMode.loop);
        await player.play(
          AssetSource('descent/audio/shaft-loop.wav'),
          volume: .68,
        );
      } catch (_) {
        _music = null;
        await player.dispose();
        rethrow;
      }
      await AudioCache.instance.loadAll([
        for (final sound in ShaftSound.values) sound.asset,
      ]);
    }
  }

  void play(ShaftSound sound) {
    if (_muted || _suspended) return;
    unawaited(
      _enqueue(() async {
        if (_muted || _suspended) return;
        await _activeEffect?.stop();
        _activeEffect = null;
        var player = _effects[sound];
        if (player == null) {
          player = AudioPlayer()..positionUpdater = null;
          try {
            await player.setReleaseMode(ReleaseMode.stop);
            await player.setVolume(.82);
            await player.setSource(AssetSource(sound.asset));
          } catch (_) {
            await player.dispose();
            rethrow;
          }
          _effects[sound] = player;
        }
        if (_muted || _suspended || _closed) return;
        _activeEffect = player;
        await player.resume();
      }),
    );
  }

  Future<void> _enqueue(Future<void> Function() action) {
    _pending = _pending
        .then((_) async {
          if (!_closed) await action();
        })
        .catchError((Object error) => debugPrint('Descent audio: $error'));
    return _pending;
  }

  @override
  void dispose() {
    _closed = true;
    unawaited(
      _pending
          .whenComplete(() async {
            await Future.wait([
              for (final player in _effects.values) player.dispose(),
              if (_music case final player?) player.dispose(),
            ]);
          })
          .catchError(
            (Object error) => debugPrint('Descent audio shutdown: $error'),
          ),
    );
    super.dispose();
  }
}

class AudioControl extends StatelessWidget {
  const AudioControl(this.audio, {super.key});
  final DescentAudio audio;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: audio,
    builder: (context, _) => IconButton(
      tooltip: audio.muted ? '打开声音' : '静音',
      onPressed: audio.toggle,
      icon: Icon(
        audio.muted ? Icons.volume_off_outlined : Icons.volume_up_outlined,
        size: 20,
      ),
    ),
  );
}
