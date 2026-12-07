import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart' as cui;
// Apps and packages that haven't moved to material_ui yet still use these.
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart' as c;
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as m;
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' as mui;

import 'bones.dart';

export 'bones.dart';

part 'bone_detection.dart';
part 'bone_painting.dart';
part 'frame_health.dart';

/// A bone whose shape is given instead of detected.
typedef SkeletonShape = ({bool circle, BorderRadiusGeometry radius});

/// Everything about a skeleton except whether it is loading, with the theme
/// and the defaults already applied.
@immutable
class SkeletonConfig {
  const SkeletonConfig({
    required this.color,
    required this.highlightColor,
    required this.highlightIntensity,
    required this.duration,
    required this.transitionDuration,
    required this.showAfter,
    required this.minimumVisible,
    required this.direction,
    required this.style,
    required this.adaptiveSpeed,
    required this.animationsEnabled,
    required this.allowScrolling,
    required this.textHeightFactor,
    required this.semanticsLabel,
    required this.textDirection,
    required this.screenSize,
    required this.fill,
  });

  final Color color;
  final Color highlightColor;
  final double highlightIntensity;
  final Duration duration;
  final Duration transitionDuration;
  final Duration showAfter;
  final Duration minimumVisible;
  final ShimmerDirection direction;
  final MirrorSkeletonStyle style;
  final bool adaptiveSpeed;
  final bool animationsEnabled;
  final bool allowScrolling;
  final double textHeightFactor;
  final String? semanticsLabel;
  final TextDirection textDirection;
  final Size screenSize;

  /// Set by `MirrorSkeleton.fill`: one bone of this shape, no child.
  final SkeletonShape? fill;

  Object get _props => (
    color,
    highlightColor,
    highlightIntensity,
    duration,
    transitionDuration,
    showAfter,
    minimumVisible,
    direction,
    style,
    adaptiveSpeed,
    animationsEnabled,
    allowScrolling,
    textHeightFactor,
    semanticsLabel,
    textDirection,
    screenSize,
    fill,
  );

  @override
  bool operator ==(Object other) =>
      other is SkeletonConfig && other._props == _props;

  @override
  int get hashCode => _props.hashCode;
}

/// Render object of `SkeletonIgnore`: painted for real while loading.
class RenderSkeletonIgnore extends RenderProxyBox {
  /// The skeleton paints the content itself during the crossfade. Without
  /// this, translucent content would be painted twice.
  bool _paintedBySkeleton = false;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!_paintedBySkeleton) super.paint(context, offset);
  }
}

/// Render object of `SkeletonOmit`: no bones in here.
class RenderSkeletonOmit extends RenderProxyBox {}

/// Render object of `SkeletonUnite`: one bone for the whole subtree.
class RenderSkeletonUnite extends RenderProxyBox {
  RenderSkeletonUnite(this._shape);

  SkeletonShape get shape => _shape;
  SkeletonShape _shape;
  set shape(SkeletonShape value) {
    if (_shape == value) return;
    _shape = value;
    // While loading this isn't painted, so only a layout reaches the skeleton.
    markNeedsLayout();
  }
}

/// Paints an auto-generated skeleton in place of a subtree while loading.
/// Shared by the box and the sliver version.
mixin RenderSkeletonMixin on RenderObject {
  /// How often to look for changes that didn't cause a layout up here.
  static const _checkInterval = Duration(milliseconds: 100);

  /// The widget's element, so detection can see widgets and not only render
  /// objects.
  Element? ownerElement;

  final List<Bone> _bones = [];
  final List<_IgnoredRegion> _ignored = [];
  final List<ScrollPosition> _scrollPositions = [];
  final List<RenderBox> _scrollListeners = [];

  // Only filled while detecting.
  final Map<RenderObject, _WidgetKind> _kinds = {};
  final Map<RenderObject, Color> _colors = {};
  final Set<RenderObject> _hidden = {};
  final Set<RenderObject> _scrollChrome = {};

  /// What the current bones were made from. Null means detect again.
  int? _fingerprint;

  /// The content may have changed: compare fingerprints at the next paint.
  bool _checkContent = true;
  bool _watching = false;
  Duration _lastCheck = Duration.zero;

  Ticker? _ticker;
  Duration _now = Duration.zero;
  bool _countsFrames = false;
  AnimationController? _fadeController;

  /// Whether the skeleton stands in for the child. Outlasts [isLoading] by up
  /// to [SkeletonConfig.minimumVisible].
  bool _active = false;

  /// Whether [SkeletonConfig.showAfter] has passed, so bones are painted.
  bool _revealed = false;
  Timer? _showTimer;
  Timer? _holdTimer;

  late SkeletonConfig _config;
  SkeletonConfig get config => _config;
  set config(SkeletonConfig value) {
    if (value == _config) return;
    final old = _config;
    _config = value;
    if (old.textHeightFactor != value.textHeightFactor ||
        old.textDirection != value.textDirection ||
        old.fill != value.fill) {
      _invalidate();
    }
    _syncTicker();
    markNeedsPaint();
    markNeedsSemanticsUpdate();
  }

  late bool _isLoading;
  bool get isLoading => _isLoading;
  set isLoading(bool value) {
    if (_isLoading == value) return;
    _isLoading = value;
    if (!attached) return;
    if (value) {
      if (!_active) _enter();
    } else if (_holdTimer == null) {
      _leave();
    }
  }

  /// Bones from the most recent paint.
  @visibleForTesting
  List<Bone> get bones => List.unmodifiable(_bones);

  /// Opacity of the skeleton: 1 while loading, 0 once the content has taken
  /// over.
  @visibleForTesting
  double get fadeValue => _fadeController?.value ?? (_active ? 1 : 0);

  /// Called when the widget was updated or laid out.
  void contentMayHaveChanged() {
    _checkContent = true;
    if (fadeValue > 0) markNeedsPaint();
  }

  // A shimmer tick must not repaint the neighbours, and the crossfade's
  // opacity layer has to stay inside the clips around it.
  @override
  bool get isRepaintBoundary => true;

  // ---- lifecycle ----

  @override
  void attach(covariant PipelineOwner owner) {
    super.attach(owner);
    _ticker = Ticker(_onTick);
    _fadeController = AnimationController(vsync: const _TickerProvider())
      ..addListener(markNeedsPaint)
      ..addStatusListener((status) {
        if (status.isDismissed && !_active) _finish();
      });
    if (_isLoading) {
      _enter();
    } else {
      _active = _revealed = false;
    }
  }

  @override
  void detach() {
    _showTimer?.cancel();
    _holdTimer?.cancel();
    _showTimer = _holdTimer = null;
    _setCountsFrames(false);
    _ticker?.dispose();
    _fadeController?.dispose();
    _ticker = null;
    _fadeController = null;
    _repaintIgnored();
    _clearBones();
    super.detach();
  }

  void _enter() {
    _active = true;
    _fadeController!.value = 1;
    _invalidate();
    _watch();
    if (_revealed || _config.showAfter == Duration.zero) {
      _reveal();
    } else {
      _showTimer = Timer(_config.showAfter, _reveal);
    }
    markNeedsSemanticsUpdate();
  }

  void _reveal() {
    _showTimer = null;
    _revealed = true;
    if (_config.minimumVisible > Duration.zero) {
      _holdTimer = Timer(_config.minimumVisible, () {
        _holdTimer = null;
        if (!_isLoading) _leave();
      });
    }
    _syncTicker();
    markNeedsPaint();
  }

  void _leave() {
    _showTimer?.cancel();
    _showTimer = null;
    _active = false;
    _invalidate();
    if (_revealed &&
        _config.animationsEnabled &&
        _config.transitionDuration > Duration.zero) {
      _repaintIgnored();
      _fadeController!.animateBack(0, duration: _config.transitionDuration);
    } else {
      _fadeController!.value = 0;
      _finish();
    }
    markNeedsSemanticsUpdate();
  }

  /// The content has taken over: stop ticking and let go of its render objects.
  void _finish() {
    _revealed = false;
    _syncTicker();
    _repaintIgnored();
    _clearBones();
    markNeedsPaint();
  }

  /// Parts of the content that repaint on their own may hold a picture from
  /// the crossfade, when the skeleton was painting the ignored regions.
  void _repaintIgnored() {
    for (final region in _ignored) {
      if (region.box.attached) region.box.markNeedsPaint();
    }
  }

  void _clearBones() {
    _bones.clear();
    _ignored.clear();
    for (final position in _scrollPositions) {
      position.removeListener(_invalidate);
    }
    _scrollPositions.clear();
    _scrollListeners.clear();
    _fingerprint = null;
    _checkContent = true;
  }

  // ---- animation ----

  void _syncTicker() {
    final ticker = _ticker;
    if (ticker == null) return;
    final run = _revealed && fadeValue > 0 && _config.animationsEnabled;
    if (run && !ticker.isActive) ticker.start();
    if (!run && ticker.isActive) ticker.stop();
    _setCountsFrames(run && _config.adaptiveSpeed);
  }

  void _setCountsFrames(bool value) {
    if (_countsFrames == value) return;
    _countsFrames = value;
    value ? _frameHealth.addUser() : _frameHealth.removeUser();
  }

  void _onTick(Duration _) {
    _now = SchedulerBinding.instance.currentFrameTimeStamp;
    markNeedsPaint();
  }

  /// Position in the current sweep, 0 to 1. Taken from the frame's timestamp,
  /// so every skeleton on the screen is at the same point.
  double get _phase {
    var period = _config.duration.inMicroseconds;
    if (_config.adaptiveSpeed && _frameHealth.slow) {
      period = (period * _FrameHealth.slowFactor).round();
    }
    return period <= 0 ? 0 : (_now.inMicroseconds % period) / period;
  }

  // ---- keeping the bones current ----

  void _invalidate() {
    _fingerprint = null;
    _checkContent = true;
    markNeedsPaint();
  }

  /// A descendant that changes on its own doesn't tell us: layout stops at
  /// the nearest relayout boundary, and paint isn't reported because the
  /// content isn't painted. So compare fingerprints after frames, at most
  /// every [_checkInterval] while the shimmer is producing frames anyway.
  ///
  /// A post-frame callback doesn't schedule frames, so a still skeleton costs
  /// nothing.
  void _watch() {
    if (_watching) return;
    _watching = true;
    SchedulerBinding.instance.addPostFrameCallback((now) {
      _watching = false;
      if (!attached || !_active) return;
      final due = (now - _lastCheck).abs() >= _checkInterval;
      if (_fingerprint != null && (due || !_ticker!.isActive)) {
        _lastCheck = now;
        if (_fingerprintOf(this) != _fingerprint) _invalidate();
      }
      _watch();
    });
  }

  // ---- paint ----

  @override
  void paint(PaintingContext context, Offset offset) {
    final fade = fadeValue;
    if (fade <= 0) {
      super.paint(context, offset);
      return;
    }

    if (_checkContent) {
      final fingerprint = _fingerprintOf(this);
      if (fingerprint != _fingerprint) _detectAll();
      _fingerprint = fingerprint;
      _checkContent = false;
    }

    if (fade < 1) {
      // Real content underneath, skeleton fading out on top.
      for (final region in _ignored) {
        region.box._paintedBySkeleton = true;
      }
      super.paint(context, offset);
      for (final region in _ignored) {
        region.box._paintedBySkeleton = false;
      }
      context.pushOpacity(
        offset,
        (255 * fade).round(),
        (context, offset) => _paintBones(context.canvas, offset),
      );
    } else if (_revealed) {
      _paintBones(context.canvas, offset);
    }
    _paintIgnored(context, offset);
  }

  // ---- interaction and semantics while loading ----

  /// Lets a tap at [position] through to a `SkeletonIgnore`, and a drag
  /// through to the scroll views. Everything else is blocked.
  bool _hitTestWhileLoading(BoxHitTestResult result, Offset position) {
    for (final region in _ignored.reversed) {
      if (!region.box.attached) continue;
      if (region.clip != null && !region.clip!.contains(position)) continue;
      final hit = result.addWithPaintTransform(
        transform: region.box.getTransformTo(this),
        position: position,
        hitTest: (result, position) =>
            region.box.hitTest(result, position: position),
      );
      if (hit) return true;
    }
    if (_config.allowScrolling) {
      // Innermost first, like a normal hit test.
      for (final box in _scrollListeners.reversed) {
        if (!box.attached) continue;
        result.addWithPaintTransform(
          transform: box.getTransformTo(this),
          position: position,
          hitTest: (result, position) {
            if (box.size.contains(position)) {
              result.add(BoxHitTestEntry(box, position));
            }
            return false;
          },
        );
      }
    }
    return false;
  }

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    // Placeholder data means nothing to a screen reader.
    if (!_active) super.visitChildrenForSemantics(visitor);
  }

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    final label = _config.semanticsLabel;
    if (_active && label != null) {
      config
        ..isSemanticBoundary = true
        ..label = label
        ..textDirection = _config.textDirection
        ..liveRegion = true;
    }
  }
}

/// Render object of `MirrorSkeleton`.
class RenderMirrorSkeleton extends RenderProxyBox with RenderSkeletonMixin {
  RenderMirrorSkeleton({
    required bool isLoading,
    required SkeletonConfig config,
  }) {
    _isLoading = isLoading;
    _config = config;
  }

  @override
  Size computeSizeForNoChild(BoxConstraints constraints) {
    if (_config.fill == null) return super.computeSizeForNoChild(constraints);
    return Size(
      constraints.hasBoundedWidth ? constraints.maxWidth : constraints.minWidth,
      constraints.hasBoundedHeight
          ? constraints.maxHeight
          : constraints.minHeight,
    );
  }

  @override
  void performLayout() {
    super.performLayout();
    _checkContent = true;
  }

  @override
  bool hitTestSelf(Offset position) => _active;

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (_active) return _hitTestWhileLoading(result, position);
    return super.hitTestChildren(result, position: position);
  }
}

/// Render object of `SliverMirrorSkeleton`.
class RenderSliverMirrorSkeleton extends RenderProxySliver
    with RenderSkeletonMixin {
  RenderSliverMirrorSkeleton({
    required bool isLoading,
    required SkeletonConfig config,
  }) {
    _isLoading = isLoading;
    _config = config;
  }

  @override
  void performLayout() {
    super.performLayout();
    // Bones move with the scroll offset, which the fingerprint doesn't hold.
    _fingerprint = null;
    _checkContent = true;
  }

  @override
  bool hitTestSelf({
    required double mainAxisPosition,
    required double crossAxisPosition,
  }) => _active;

  @override
  bool hitTestChildren(
    SliverHitTestResult result, {
    required double mainAxisPosition,
    required double crossAxisPosition,
  }) {
    if (!_active) {
      return super.hitTestChildren(
        result,
        mainAxisPosition: mainAxisPosition,
        crossAxisPosition: crossAxisPosition,
      );
    }
    final extent = geometry!.paintExtent;
    final position = switch (applyGrowthDirectionToAxisDirection(
      constraints.axisDirection,
      constraints.growthDirection,
    )) {
      AxisDirection.down => Offset(crossAxisPosition, mainAxisPosition),
      AxisDirection.up => Offset(crossAxisPosition, extent - mainAxisPosition),
      AxisDirection.right => Offset(mainAxisPosition, crossAxisPosition),
      AxisDirection.left => Offset(
        extent - mainAxisPosition,
        crossAxisPosition,
      ),
    };
    return _hitTestWhileLoading(BoxHitTestResult.wrap(result), position);
  }
}
