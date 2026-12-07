part of 'render_mirror_skeleton.dart';

class _TickerProvider implements TickerProvider {
  const _TickerProvider();
  @override
  Ticker createTicker(TickerCallback onTick) => Ticker(onTick);
}

/// Watches for dropped frames. Shared, so all skeletons slow down together.
class _FrameHealth {
  static const slowFactor = 1.6;
  static const _window = 30;

  final Queue<int> _samples = Queue();
  int _users = 0;
  bool slow = false;

  void addUser() {
    if (_users++ == 0) SchedulerBinding.instance.addTimingsCallback(_onTimings);
  }

  void removeUser() {
    if (--_users > 0) return;
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
    _samples.clear();
    slow = false;
  }

  void _onTimings(List<FrameTiming> timings) {
    for (final t in timings) {
      // Build and raster run in parallel, so the slower one decides whether a
      // frame is late. The total span covers both and the wait between them,
      // which is more than one frame even when nothing is wrong.
      _samples.add(
        math.max(
          t.buildDuration.inMicroseconds,
          t.rasterDuration.inMicroseconds,
        ),
      );
      if (_samples.length > _window) _samples.removeFirst();
    }
    if (_samples.length < 20) return;
    final average = _samples.reduce((a, b) => a + b) / _samples.length;
    // A 60 Hz frame is 16.7 ms.
    if (average > 17000) slow = true;
    if (average < 12000) slow = false;
  }
}

final _frameHealth = _FrameHealth();

/// Whether skeletons are currently slowed down.
@visibleForTesting
bool get debugSkeletonsSlowedDown => _frameHealth.slow;
