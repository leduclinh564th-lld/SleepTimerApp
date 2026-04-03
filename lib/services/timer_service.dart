import 'dart:async';
import 'package:flutter/services.dart';

class TimerStateSnapshot {
  const TimerStateSnapshot({
    required this.isRunning,
    required this.remainingSeconds,
    required this.fadeSeconds,
  });

  final bool isRunning;
  final int remainingSeconds;
  final int fadeSeconds;
}

class TimerService {
  static const _channel      = MethodChannel('sleep_timer');
  static const _eventChannel = EventChannel('sleep_timer_events');

  static StreamSubscription? _subscription;

  static void attach({
    required void Function(int remaining) onTick,
    required void Function() onFinish,
  }) {
    _subscription?.cancel();

    _subscription = _eventChannel.receiveBroadcastStream().listen((event) {
      if (event is Map) {
        if (event.containsKey('remaining')) {
          onTick((event['remaining'] as num).toInt());
        } else if (event['finished'] == true) {
          _subscription?.cancel();
          _subscription = null;
          onFinish();
        }
      }
    });
  }

  /// Starts the native foreground service timer.
  /// [fadeSeconds] = 0 means stop music instantly (no fade).
  static void start({
    required int totalSeconds,
    required int fadeSeconds,
    required void Function(int remaining) onTick,
    required void Function() onFinish,
  }) {
    attach(onTick: onTick, onFinish: onFinish);

    _channel.invokeMethod('startTimer', {
      'totalSeconds': totalSeconds,
      'fadeSeconds': fadeSeconds,
    });
  }

  static Future<TimerStateSnapshot> getState() async {
    final state =
        await _channel.invokeMapMethod<String, dynamic>('getTimerState') ??
        const <String, dynamic>{};

    return TimerStateSnapshot(
      isRunning: state['isRunning'] == true,
      remainingSeconds: (state['remaining'] as num?)?.toInt() ?? 0,
      fadeSeconds: (state['fadeSeconds'] as num?)?.toInt() ?? 30,
    );
  }

  static void stop() {
    _subscription?.cancel();
    _subscription = null;
    _channel.invokeMethod('stopTimer');
  }
}