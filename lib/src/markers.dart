import 'package:flutter/widgets.dart';

import 'render_mirror_skeleton.dart';

/// Keeps a subtree visible and tappable while the [MirrorSkeleton] around it
/// is loading. For logos, brand banners and backgrounds.
///
/// ```dart
/// MirrorSkeleton(
///   isLoading: loading,
///   child: Column(children: [
///     SkeletonIgnore(child: Image.asset('logo.png')),
///     ProfileBody(),
///   ]),
/// );
/// ```
class SkeletonIgnore extends SingleChildRenderObjectWidget {
  /// Shows [child] as it is while loading.
  const SkeletonIgnore({super.key, super.child});

  @override
  RenderSkeletonIgnore createRenderObject(BuildContext context) =>
      RenderSkeletonIgnore();
}

/// Draws nothing for a subtree while loading. It keeps its space.
///
/// For things a skeleton shouldn't show: a decorative [CustomPaint] that
/// would be taken for a chart, a third-party spinner, a badge.
class SkeletonOmit extends SingleChildRenderObjectWidget {
  /// Leaves [child] out of the skeleton.
  const SkeletonOmit({super.key, super.child});

  @override
  RenderSkeletonOmit createRenderObject(BuildContext context) =>
      RenderSkeletonOmit();
}

/// Draws a subtree as one bone while loading, whatever is inside it.
///
/// ```dart
/// SkeletonUnite(
///   borderRadius: BorderRadius.circular(12),
///   child: MapPreview(),
/// )
/// ```
class SkeletonUnite extends SingleChildRenderObjectWidget {
  /// Draws [child] as one bone.
  const SkeletonUnite({
    super.key,
    this.borderRadius = const BorderRadius.all(Radius.circular(8)),
    this.shape = BoxShape.rectangle,
    super.child,
  });

  /// Corners of the bone. Not used for a circle.
  final BorderRadiusGeometry borderRadius;

  /// Whether the bone is a rectangle or a circle.
  final BoxShape shape;

  SkeletonShape get _shape =>
      (circle: shape == BoxShape.circle, radius: borderRadius);

  @override
  RenderSkeletonUnite createRenderObject(BuildContext context) =>
      RenderSkeletonUnite(_shape);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderSkeletonUnite renderObject,
  ) => renderObject.shape = _shape;
}

/// A plain shape to put inside a [MirrorSkeleton], for content that can't be
/// built with placeholder data because it fetches something or counts views.
///
/// ```dart
/// MirrorSkeleton(
///   isLoading: post == null,
///   child: post == null
///       ? const SkeletonBox(height: 240)
///       : PostTile(post: post),
/// )
/// ```
///
/// Without a [width] or [height] it takes the space it is given, and none
/// where that is unlimited. Outside a loading skeleton it is invisible.
class SkeletonBox extends StatelessWidget {
  /// A rectangle with rounded corners.
  const SkeletonBox({
    super.key,
    this.width,
    this.height,
    this.borderRadius = const BorderRadius.all(Radius.circular(8)),
  }) : _shape = BoxShape.rectangle;

  /// A circle with the diameter [size].
  const SkeletonBox.circle({super.key, required double size})
    : width = size,
      height = size,
      borderRadius = BorderRadius.zero,
      _shape = BoxShape.circle;

  /// Width, or null to take what is available.
  final double? width;

  /// Height, or null to take what is available.
  final double? height;

  /// Corners of the bone. Not used for a circle.
  final BorderRadiusGeometry borderRadius;

  final BoxShape _shape;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: height,
    child: LimitedBox(
      maxWidth: 0,
      maxHeight: 0,
      child: SkeletonUnite(
        borderRadius: borderRadius,
        shape: _shape,
        child: const SizedBox.expand(),
      ),
    ),
  );
}

/// Placeholder text of a realistic length, for building widgets before their
/// data is there.
///
/// ```dart
/// UserTile(name: BoneMock.name, bio: BoneMock.words(12))
/// ```
abstract final class BoneMock {
  /// A first and last name.
  static const name = 'Jordan Placeholder';

  /// An email address.
  static const email = 'jordan@example.com';

  /// A short date.
  static const date = '12 Jan 2025';

  /// [count] words of filler text.
  static String words(int count) =>
      List.generate(count, (i) => _words[i % _words.length]).join(' ');

  static const _words = [
    'lorem',
    'ipsum',
    'dolor',
    'sit',
    'amet',
    'consectetur',
    'adipiscing',
    'elit',
    'sed',
    'do',
    'eiusmod',
    'tempor',
  ];
}
