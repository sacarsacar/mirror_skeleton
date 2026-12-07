/// Render-tree aware shimmer skeletons for Flutter.
///
/// Wrap any widget tree in [MirrorSkeleton]. While loading, the same tree is
/// laid out as usual and painted as bones that match its text, images,
/// containers, buttons and form controls. There is no second placeholder
/// tree to maintain.
///
/// - [MirrorSkeletonTheme] sets the look for the whole app.
/// - [SliverMirrorSkeleton] goes directly into a [CustomScrollView].
/// - [SkeletonIgnore], [SkeletonOmit], [SkeletonUnite] and [SkeletonBox]
///   change how a part of the tree is shown.
library;

import 'package:flutter/foundation.dart';
// Apps that haven't moved to material_ui yet get their colours from here.
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as m show Theme;
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' as mui show Theme;

import 'src/render_mirror_skeleton.dart';

export 'src/markers.dart';
export 'src/render_mirror_skeleton.dart'
    show ShimmerDirection, MirrorSkeletonStyle;

const _defaultLabel = 'Loading';

/// Replaces [child] with an auto-generated skeleton while [isLoading] is true.
///
/// ```dart
/// MirrorSkeleton(isLoading: loading, child: YourPage());
/// ```
///
/// The bones come from the laid-out [child], so sizes, shapes and line breaks
/// match and nothing moves when the data arrives. Give the child placeholder
/// data while loading, so that it has something to lay out.
///
/// Every option left out here comes from the nearest [MirrorSkeletonTheme],
/// then from the default.
class MirrorSkeleton extends SingleChildRenderObjectWidget {
  /// Creates a skeleton for [child].
  const MirrorSkeleton({
    super.key,
    required this.isLoading,
    this.shimmerColor,
    this.shimmerHighlightColor,
    this.shimmerHighlightIntensity,
    this.shimmerDuration,
    this.shimmerDirection,
    this.style,
    this.adaptiveSpeed,
    this.transitionDuration,
    this.showAfter,
    this.minimumVisible,
    this.allowScrolling,
    this.textHeightFactor,
    this.semanticsLabel = _defaultLabel,
    super.child,
  }) : _fillRadius = null,
       _fillShape = BoxShape.rectangle;

  /// One solid bone that takes the space it is given, for image placeholders.
  /// Screen readers don't hear about it.
  ///
  /// ```dart
  /// Image.network(
  ///   url,
  ///   loadingBuilder: (_, child, progress) =>
  ///       progress == null ? child : const MirrorSkeleton.fill(),
  /// )
  /// ```
  const MirrorSkeleton.fill({
    super.key,
    BorderRadiusGeometry borderRadius = BorderRadius.zero,
    BoxShape shape = BoxShape.rectangle,
    this.shimmerColor,
  }) : _fillRadius = borderRadius,
       _fillShape = shape,
       isLoading = true,
       shimmerHighlightColor = null,
       shimmerHighlightIntensity = null,
       shimmerDuration = null,
       shimmerDirection = null,
       style = null,
       adaptiveSpeed = null,
       transitionDuration = null,
       showAfter = Duration.zero,
       minimumVisible = null,
       allowScrolling = null,
       textHeightFactor = null,
       semanticsLabel = null;

  /// Whether to show the skeleton instead of the real [child].
  final bool isLoading;

  /// Colour of the bones. Defaults to a grey with a hint of the Material
  /// theme's primary colour, for light or dark.
  final Color? shimmerColor;

  /// Colour of the moving highlight. Defaults to white.
  final Color? shimmerHighlightColor;

  /// Strength of the highlight, 0 to 1. Defaults to 0.35, or 0.15 on dark
  /// bones.
  final double? shimmerHighlightIntensity;

  /// Time for one sweep or pulse. Defaults to 1500 ms.
  final Duration? shimmerDuration;

  /// Direction of the sweep. Defaults to the reading direction.
  final ShimmerDirection? shimmerDirection;

  /// How the bones are animated. Defaults to [MirrorSkeletonStyle.shimmer].
  final MirrorSkeletonStyle? style;

  /// Slows the animation down while the app is dropping frames. Defaults to
  /// true.
  final bool? adaptiveSpeed;

  /// Crossfade to the real content. Defaults to 250 ms. [Duration.zero] and
  /// reduced motion both switch without a fade.
  final Duration? transitionDuration;

  /// How long to wait before showing bones, so that a fast load never flashes
  /// a skeleton. The space stays empty meanwhile. Defaults to
  /// [Duration.zero]; 200 ms works well.
  final Duration? showAfter;

  /// Once bones are showing, keep them at least this long, so that they don't
  /// blink. Defaults to [Duration.zero].
  final Duration? minimumVisible;

  /// Lets scroll views inside [child] scroll while loading, including pull to
  /// refresh. Taps stay blocked. Defaults to false.
  final bool? allowScrolling;

  /// Height of a text bone as a share of the line height, so that lines don't
  /// merge into a block. Defaults to 0.7.
  final double? textHeightFactor;

  /// What screen readers announce while loading. Null keeps the skeleton
  /// silent, which is best for all but one of the tiles in a grid.
  ///
  /// Left at the default, the label of the [MirrorSkeletonTheme] is used if
  /// there is one.
  final String? semanticsLabel;

  final BorderRadiusGeometry? _fillRadius;
  final BoxShape _fillShape;

  SkeletonConfig _resolve(BuildContext context) {
    final theme = MirrorSkeletonTheme.maybeOf(context);
    final textDirection = Directionality.maybeOf(context) ?? TextDirection.ltr;
    final fillRadius = _fillRadius;
    final color =
        shimmerColor ?? theme?.shimmerColor ?? _colorFromTheme(context);
    return SkeletonConfig(
      color: color,
      highlightColor:
          shimmerHighlightColor ??
          theme?.shimmerHighlightColor ??
          const Color(0xFFFFFFFF),
      highlightIntensity:
          shimmerHighlightIntensity ??
          theme?.shimmerHighlightIntensity ??
          // The same white that is subtle on light bones glares on dark ones.
          (color.computeLuminance() < 0.2 ? 0.15 : 0.35),
      duration:
          shimmerDuration ??
          theme?.shimmerDuration ??
          const Duration(milliseconds: 1500),
      transitionDuration:
          transitionDuration ??
          theme?.transitionDuration ??
          const Duration(milliseconds: 250),
      showAfter: showAfter ?? theme?.showAfter ?? Duration.zero,
      minimumVisible: minimumVisible ?? theme?.minimumVisible ?? Duration.zero,
      direction:
          shimmerDirection ??
          theme?.shimmerDirection ??
          (textDirection == TextDirection.rtl
              ? ShimmerDirection.rightToLeft
              : ShimmerDirection.leftToRight),
      style: style ?? theme?.style ?? MirrorSkeletonStyle.shimmer,
      adaptiveSpeed: adaptiveSpeed ?? theme?.adaptiveSpeed ?? true,
      animationsEnabled:
          !(MediaQuery.maybeDisableAnimationsOf(context) ?? false) &&
          TickerMode.valuesOf(context).enabled,
      allowScrolling: allowScrolling ?? theme?.allowScrolling ?? false,
      textHeightFactor: textHeightFactor ?? theme?.textHeightFactor ?? 0.7,
      semanticsLabel: theme != null && semanticsLabel == _defaultLabel
          ? theme.semanticsLabel
          : semanticsLabel,
      textDirection: textDirection,
      screenSize: MediaQuery.maybeSizeOf(context) ?? Size.zero,
      fill: fillRadius == null
          ? null
          : (circle: _fillShape == BoxShape.circle, radius: fillRadius),
    );
  }

  @override
  RenderMirrorSkeleton createRenderObject(BuildContext context) =>
      RenderMirrorSkeleton(isLoading: isLoading, config: _resolve(context))
        ..ownerElement = context as Element;

  @override
  void updateRenderObject(
    BuildContext context,
    RenderMirrorSkeleton renderObject,
  ) => renderObject
    ..config = _resolve(context)
    ..isLoading = isLoading
    ..contentMayHaveChanged();
}

/// Colours from whichever Material library the nearest theme belongs to:
/// `material_ui`, or the older `package:flutter/material.dart`.
Color _colorFromTheme(BuildContext context) {
  var usesMaterialUi = false;
  context.visitAncestorElements((element) {
    usesMaterialUi = element.widget is mui.Theme;
    return !usesMaterialUi && element.widget is! m.Theme;
  });
  final Color primary;
  final Brightness brightness;
  if (usesMaterialUi) {
    final theme = mui.Theme.of(context);
    (primary, brightness) = (theme.colorScheme.primary, theme.brightness);
  } else {
    final theme = m.Theme.of(context);
    (primary, brightness) = (theme.colorScheme.primary, theme.brightness);
  }
  return Color.alphaBlend(
    primary.withValues(alpha: 0.10),
    brightness == Brightness.dark
        ? const Color(0xFF2A2A2A)
        : const Color(0xFFE6E6E6),
  );
}

/// A [MirrorSkeleton] for slivers, to put directly into a [CustomScrollView].
/// The page keeps scrolling while it loads.
///
/// ```dart
/// CustomScrollView(
///   slivers: [
///     const SliverAppBar(title: Text('Feed')),
///     SliverMirrorSkeleton(
///       isLoading: loading,
///       sliver: SliverList.builder(...),
///     ),
///   ],
/// )
/// ```
///
/// The look comes from the nearest [MirrorSkeletonTheme]. To skeletonise
/// several slivers at once, group them in a [SliverMainAxisGroup].
class SliverMirrorSkeleton extends SingleChildRenderObjectWidget {
  /// Creates a skeleton for [sliver].
  const SliverMirrorSkeleton({
    super.key,
    required this.isLoading,
    this.semanticsLabel = _defaultLabel,
    required Widget sliver,
  }) : super(child: sliver);

  /// Whether to show the skeleton instead of the real sliver.
  final bool isLoading;

  /// See [MirrorSkeleton.semanticsLabel].
  final String? semanticsLabel;

  SkeletonConfig _resolve(BuildContext context) => MirrorSkeleton(
    isLoading: isLoading,
    semanticsLabel: semanticsLabel,
  )._resolve(context);

  @override
  RenderSliverMirrorSkeleton createRenderObject(BuildContext context) =>
      RenderSliverMirrorSkeleton(
        isLoading: isLoading,
        config: _resolve(context),
      )..ownerElement = context as Element;

  @override
  void updateRenderObject(
    BuildContext context,
    RenderSliverMirrorSkeleton renderObject,
  ) => renderObject
    ..config = _resolve(context)
    ..isLoading = isLoading
    ..contentMayHaveChanged();
}

/// Defaults for every skeleton below it. Put it above your app:
///
/// ```dart
/// MirrorSkeletonTheme(
///   style: MirrorSkeletonStyle.pulse,
///   showAfter: const Duration(milliseconds: 200),
///   child: MaterialApp(...),
/// )
/// ```
///
/// The options are those of [MirrorSkeleton], which can still override each
/// one. The nearest theme applies as a whole; it isn't merged with the ones
/// above it.
class MirrorSkeletonTheme extends InheritedWidget {
  /// Creates defaults for the skeletons in [child].
  const MirrorSkeletonTheme({
    super.key,
    this.shimmerColor,
    this.shimmerHighlightColor,
    this.shimmerHighlightIntensity,
    this.shimmerDuration,
    this.shimmerDirection,
    this.style,
    this.adaptiveSpeed,
    this.transitionDuration,
    this.showAfter,
    this.minimumVisible,
    this.allowScrolling,
    this.textHeightFactor,
    this.semanticsLabel = _defaultLabel,
    required super.child,
  });

  /// See [MirrorSkeleton.shimmerColor].
  final Color? shimmerColor;

  /// See [MirrorSkeleton.shimmerHighlightColor].
  final Color? shimmerHighlightColor;

  /// See [MirrorSkeleton.shimmerHighlightIntensity].
  final double? shimmerHighlightIntensity;

  /// See [MirrorSkeleton.shimmerDuration].
  final Duration? shimmerDuration;

  /// See [MirrorSkeleton.shimmerDirection].
  final ShimmerDirection? shimmerDirection;

  /// See [MirrorSkeleton.style].
  final MirrorSkeletonStyle? style;

  /// See [MirrorSkeleton.adaptiveSpeed].
  final bool? adaptiveSpeed;

  /// See [MirrorSkeleton.transitionDuration].
  final Duration? transitionDuration;

  /// See [MirrorSkeleton.showAfter].
  final Duration? showAfter;

  /// See [MirrorSkeleton.minimumVisible].
  final Duration? minimumVisible;

  /// See [MirrorSkeleton.allowScrolling].
  final bool? allowScrolling;

  /// See [MirrorSkeleton.textHeightFactor].
  final double? textHeightFactor;

  /// What screen readers announce while loading, in the app's language. Null
  /// keeps every skeleton silent that doesn't set a label of its own.
  final String? semanticsLabel;

  /// The nearest theme above [context], if there is one.
  static MirrorSkeletonTheme? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MirrorSkeletonTheme>();

  List<Object?> get _props => [
    shimmerColor,
    shimmerHighlightColor,
    shimmerHighlightIntensity,
    shimmerDuration,
    shimmerDirection,
    style,
    adaptiveSpeed,
    transitionDuration,
    showAfter,
    minimumVisible,
    allowScrolling,
    textHeightFactor,
    semanticsLabel,
  ];

  @override
  bool updateShouldNotify(MirrorSkeletonTheme oldWidget) =>
      !listEquals(_props, oldWidget._props);
}
