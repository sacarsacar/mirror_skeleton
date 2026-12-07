import 'package:flutter/widgets.dart';

/// Visual category of a generated bone (skeleton placeholder).
enum BoneType { text, circle, roundedRect }

/// Direction the shimmer highlight sweeps across the skeleton.
enum ShimmerDirection { leftToRight, rightToLeft, topToBottom, bottomToTop }

/// Animation style used while the skeleton is visible.
///
/// - [MirrorSkeletonStyle.shimmer] sweeps a moving highlight across the bones.
/// - [MirrorSkeletonStyle.pulse] oscillates the bone opacity in place between
///   ~55% and 100%. A calm, in-place loading state.
/// - [MirrorSkeletonStyle.fade] like [pulse] but with a deeper dip (~20% to
///   100%) for a more pronounced blink.
/// - [MirrorSkeletonStyle.wave] each bone's opacity peaks as a moving wave
///   passes its position along the active [ShimmerDirection] axis. Reads
///   like [shimmer] but uses alpha instead of a gradient.
enum MirrorSkeletonStyle { shimmer, pulse, fade, wave }

/// A single skeleton placeholder shape derived from a real render object.
class Bone {
  const Bone({
    required this.rect,
    required this.bounds,
    required this.type,
    this.borderRadius = BorderRadius.zero,
    this.lineRects,
    this.transform,
    this.clip,
    this.strokeWidth,
    this.opacityScale = 1.0,
  });

  /// The shape's rectangle: in the skeleton's coordinates when [transform] is
  /// null, otherwise in the coordinates [transform] maps from.
  final Rect rect;

  /// Bounding box in the skeleton's coordinates.
  final Rect bounds;

  final BoneType type;
  final BorderRadius borderRadius;

  /// For text bones, per-line rectangles relative to [rect]'s top left.
  /// When null, the bone is painted as a single block.
  final List<Rect>? lineRects;

  /// Set when an ancestor rotates, scales or skews the bone.
  final Matrix4? transform;

  /// Set when the bone crosses the edge of an ancestor's clip (a list's
  /// viewport, a `ClipRect`). In the skeleton's coordinates.
  final Rect? clip;

  /// When non-null, the bone is an outline of this width (radio, checkbox).
  final double? strokeWidth;

  /// Share of the bone colour's strength. Surfaces behind other bones and
  /// secondary shapes (a switch's track) use less than 1.
  final double opacityScale;

  Offset get offset => rect.topLeft;
  Size get size => rect.size;
  double get cornerRadius => borderRadius.topLeft.x;

  Bone withOpacityScale(double value) => Bone(
    rect: rect,
    bounds: bounds,
    type: type,
    borderRadius: borderRadius,
    lineRects: lineRects,
    transform: transform,
    clip: clip,
    strokeWidth: strokeWidth,
    opacityScale: value,
  );
}
