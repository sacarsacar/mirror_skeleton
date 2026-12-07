part of 'render_mirror_skeleton.dart';

/// A [SkeletonIgnore] subtree, with what its ancestors do to it.
class _IgnoredRegion {
  _IgnoredRegion(this.box, this.transform, this.clip, this.opacity);
  final RenderSkeletonIgnore box;
  final Matrix4 transform;
  final Rect? clip;
  final double opacity;
}

/// Controls that need their own silhouette. They are told apart by widget,
/// because several of them share one render object type, and class names
/// don't survive `--obfuscate` or web minification.
enum _WidgetKind {
  progress,
  icon,
  switchControl,
  radio,
  checkbox,
  slider,
  textField,
  button,
}

/// Flutter moved Material and Cupertino out of the SDK into `material_ui` and
/// `cupertino_ui`. The classes there are different types, and one app can
/// hold both, so both families are checked.
_WidgetKind? _kindOf(Widget w) => switch (w) {
  Icon() => _WidgetKind.icon,
  m.ProgressIndicator() ||
  mui.ProgressIndicator() ||
  c.CupertinoActivityIndicator() ||
  cui.CupertinoActivityIndicator() => _WidgetKind.progress,
  m.Switch() ||
  mui.Switch() ||
  c.CupertinoSwitch() ||
  cui.CupertinoSwitch() => _WidgetKind.switchControl,
  m.Radio() ||
  mui.Radio() ||
  c.CupertinoRadio() ||
  cui.CupertinoRadio() => _WidgetKind.radio,
  m.Checkbox() ||
  mui.Checkbox() ||
  c.CupertinoCheckbox() ||
  cui.CupertinoCheckbox() => _WidgetKind.checkbox,
  m.Slider() ||
  mui.Slider() ||
  m.RangeSlider() ||
  mui.RangeSlider() ||
  c.CupertinoSlider() ||
  cui.CupertinoSlider() => _WidgetKind.slider,
  m.TextField() ||
  mui.TextField() ||
  m.TextFormField() ||
  mui.TextFormField() ||
  c.CupertinoTextField() ||
  cui.CupertinoTextField() => _WidgetKind.textField,
  // RawMaterialButton covers FloatingActionButton and MaterialButton.
  m.ButtonStyleButton() ||
  mui.ButtonStyleButton() ||
  m.RawMaterialButton() ||
  mui.RawMaterialButton() ||
  m.RawChip() ||
  mui.RawChip() => _WidgetKind.button,
  _ => null,
};

/// What the ancestors of a node do to it. Rects are in the skeleton's
/// coordinates.
class _DetectContext {
  const _DetectContext({
    this.clip,
    this.shapeRect,
    this.shapeRadius = BorderRadius.zero,
    this.shapeIsOval = false,
    this.opacity = 1,
  });

  /// Nothing is visible outside this.
  final Rect? clip;

  /// The nearest rounded clip (`ClipRRect`, `ClipOval`, a clipping `Card`).
  final Rect? shapeRect;
  final BorderRadius shapeRadius;
  final bool shapeIsOval;

  final double opacity;

  bool get hidesEverything => clip != null && clip!.isEmpty;
}

/// How a filled surface is shaped. A null [radius] means the surface has no
/// corners of its own and takes them from the clip around it.
typedef _Surface = ({bool circle, BorderRadius? radius});

/// Surfaces with content on them are drawn at this strength, so the content
/// stands out while the surface stays visible.
const double _backdropOpacity = 0.4;

/// Visits the children [ro] would really paint: not the ones under an
/// `Offstage`, a zero `Opacity`, or a list's keep-alive bucket.
void _visitPainted(RenderObject ro, RenderObjectVisitor visitor) {
  ro.visitChildren((child) {
    if (child is RenderBox && !child.hasSize) return;
    if (ro.paintsChild(child)) visitor(child);
  });
}

extension _BoneDetection on RenderSkeletonMixin {
  void _detectAll() {
    _clearBones();
    final fill = _config.fill;
    final self = this;
    if (fill != null && self is RenderBox) {
      _addShape(self as RenderBox, const _DetectContext(), fill);
      return;
    }
    _identifyWidgets();
    _visitPainted(this, (child) => _detect(child, const _DetectContext()));
    _dimBackgrounds();
    _kinds.clear();
    _colors.clear();
    _hidden.clear();
    _scrollChrome.clear();
  }

  // ---- what the widgets know and the render objects don't ----

  void _identifyWidgets() {
    void visit(Element e) {
      final w = e.widget;
      if (w is ColoredBox) {
        _colors[e.renderObject!] = w.color;
      } else if ((w is Visibility && !w.visible && w.maintainState) ||
          (w is SliverVisibility && !w.visible && w.maintainState)) {
        final ro = e.renderObject;
        if (ro != null) _hidden.add(ro);
        return;
      } else if (e is StatefulElement && e.state is ScrollableState) {
        _addScrollable(e, e.state as ScrollableState);
      } else {
        final kind = _kindOf(w);
        final ro = kind == null ? null : e.renderObject;
        if (ro != null) {
          _kinds.putIfAbsent(ro, () => kind!);
          if (kind != _WidgetKind.button) return;
        }
      }
      e.visitChildren(visit);
    }

    ownerElement?.visitChildren(visit);
  }

  /// Bones have to follow the scroll position, and [SkeletonConfig]'s
  /// `allowScrolling` needs the render objects that listen for drags.
  void _addScrollable(Element scrollable, ScrollableState state) {
    _scrollPositions.add(state.position..addListener(_invalidate));
    void visit(Element e) {
      final w = e.widget;
      if (w is IgnorePointer) return; // The content starts here.
      if (w is Listener) _scrollListeners.add(e.renderObject! as RenderBox);
      if (w is CustomPaint) _scrollChrome.add(e.renderObject!);
      e.visitChildren(visit);
    }

    scrollable.visitChildren(visit);
  }

  // ---- the walk ----

  void _detect(RenderObject ro, _DetectContext ctx) {
    if (ctx.hidesEverything || _hidden.contains(ro)) return;

    switch (ro) {
      case RenderSkeletonOmit():
        return;
      case RenderSkeletonIgnore():
        final transform = _transformOf(ro);
        if (!ro.size.isEmpty && transform != null) {
          _ignored.add(_IgnoredRegion(ro, transform, ctx.clip, ctx.opacity));
        }
        return;
      case RenderSkeletonUnite(:final shape):
        _addShape(ro, ctx, shape);
        return;
      case RenderMirrorSkeleton(config: SkeletonConfig(:final fill?)):
        _addShape(ro, ctx, fill);
        return;
      case RenderParagraph():
        _addText(ro, ctx);
        return;
      case RenderImage():
        _addBone(ro, ctx, softness: 8);
        return;
      case RenderEditable():
        _addBone(ro, ctx, radius: BorderRadius.circular(4));
        return;
    }

    if (ro is RenderBox && _addControl(ro, ctx)) return;

    final surface = ro is RenderBox ? _surfaceOf(ro) : null;
    if (surface != null && surface.circle) {
      // Avatars and round buttons read best as one disc.
      _addBone(ro as RenderBox, ctx, circle: true);
      return;
    }

    final bonesBefore = _bones.length;
    final ignoredBefore = _ignored.length;
    if (surface != null) {
      _addBone(
        ro as RenderBox,
        ctx,
        radius: surface.radius,
        opacityScale: _backdropOpacity,
      );
    }
    final bonesWithSurface = _bones.length;

    _visitPainted(
      ro,
      (child) => _detect(child, _contextFor(ro, child, ctx, surface)),
    );

    final hasContent =
        _bones.length > bonesWithSurface || _ignored.length > ignoredBefore;
    if (hasContent) return;
    if (surface != null) {
      // Nothing is drawn on the surface, so it is the content.
      if (bonesWithSurface > bonesBefore) {
        _bones[bonesBefore] = _bones[bonesBefore].withOpacityScale(1);
      }
    } else if (ro is RenderCustomPaint && _drawsContent(ro)) {
      _addChart(ro, ctx);
    } else if (ro is RenderDecoratedBox) {
      _addBorder(ro, ctx);
    }
  }

  _DetectContext _contextFor(
    RenderObject ro,
    RenderObject child,
    _DetectContext ctx,
    _Surface? surface,
  ) {
    final opacity = switch (ro) {
      RenderOpacity(:final opacity) => opacity,
      RenderSliverOpacity(:final opacity) => opacity,
      RenderAnimatedOpacityMixin(:final opacity) => opacity.value,
      _ => 1.0,
    };
    var localClip = ro.describeApproximatePaintClip(child);
    if (localClip != null && ro is RenderClipRect) {
      // The approximation leaves out custom clippers.
      localClip = ro.clipper?.getClip(ro.size) ?? localClip;
    }
    final transform = localClip == null ? null : _transformOf(ro);
    if (transform == null && opacity == 1) return ctx;

    Rect? clip = ctx.clip;
    Rect? shapeRect = ctx.shapeRect;
    var shapeRadius = ctx.shapeRadius;
    var shapeIsOval = ctx.shapeIsOval;
    if (localClip != null && transform != null) {
      final rect = MatrixUtils.transformRect(transform, localClip);
      clip = clip == null ? rect : clip.intersect(rect);
      final rounded = switch (ro) {
        RenderClipRRect(:final borderRadius) => (
          circle: false,
          radius: borderRadius.resolve(_config.textDirection),
        ),
        RenderClipOval() => (circle: true, radius: null),
        RenderPhysicalModel() || RenderPhysicalShape() => surface,
        _ => null,
      };
      if (rounded != null) {
        shapeRect = rect;
        shapeRadius = rounded.radius ?? BorderRadius.zero;
        shapeIsOval = rounded.circle;
      }
    }
    return _DetectContext(
      clip: clip,
      shapeRect: shapeRect,
      shapeRadius: shapeRadius,
      shapeIsOval: shapeIsOval,
      opacity: ctx.opacity * opacity,
    );
  }

  /// `Material` always draws its border through a [CustomPaint], and scroll
  /// views use one for scrollbars and overscroll. Neither is content.
  bool _drawsContent(RenderCustomPaint ro) {
    if (ro.painter == null && ro.foregroundPainter == null) return false;
    if (_scrollChrome.contains(ro)) return false;
    final parent = ro.parent;
    return parent is! RenderPhysicalShape &&
        !(parent is RenderClipPath && parent.clipper is ShapeBorderClipper);
  }

  /// Null when a render object on the way can't say where its child is, which
  /// happens with cells a table keeps alive. A placeholder shouldn't crash
  /// the page over that.
  Matrix4? _transformOf(RenderObject ro) {
    try {
      return ro.getTransformTo(this);
    } catch (_) {
      return null;
    }
  }

  // ---- surfaces ----

  /// The shape of the fill [ro] paints, or null when it paints none.
  _Surface? _surfaceOf(RenderBox ro) {
    switch (ro) {
      case RenderDecoratedBox(decoration: final BoxDecoration d):
        if (!_isVisible(d.color) && d.gradient == null && d.image == null) {
          return null;
        }
        return (
          circle: d.shape == BoxShape.circle,
          radius: d.borderRadius?.resolve(_config.textDirection),
        );
      case RenderDecoratedBox(decoration: final ShapeDecoration d):
        if (!_isVisible(d.color) && d.gradient == null && d.image == null) {
          return null;
        }
        return _surfaceFromShape(d.shape, ro.size);
      case RenderPhysicalShape():
        return _isVisible(ro.color) ? _materialShape(ro) : null;
      case RenderPhysicalModel():
        return _isVisible(ro.color) ? _materialShape(ro) : null;
    }
    return _isVisible(_colors[ro]) ? (circle: false, radius: null) : null;
  }

  bool _isVisible(Color? color) => color != null && color.a > 0;

  _Surface _materialShape(RenderBox ro) {
    if (ro is RenderPhysicalModel) {
      final radius = ro.borderRadius;
      return (
        circle: ro.shape == BoxShape.circle,
        radius: radius == BorderRadius.zero ? null : radius,
      );
    }
    final clipper = (ro as RenderPhysicalShape).clipper;
    return _surfaceFromShape(
      clipper is ShapeBorderClipper ? clipper.shape : null,
      ro.size,
    );
  }

  _Surface _surfaceFromShape(ShapeBorder? shape, Size size) {
    if (shape is CircleBorder) return (circle: true, radius: null);
    if (shape is StadiumBorder) {
      return (
        circle: false,
        radius: BorderRadius.circular(size.shortestSide / 2),
      );
    }
    if (shape is BoxBorder) return (circle: false, radius: null);
    try {
      // Every rectangular border has a `borderRadius`, but no shared type
      // declares it. Unlike class names, member names survive obfuscation.
      final Object? radius = (shape as dynamic).borderRadius;
      if (radius is BorderRadiusGeometry) {
        return (circle: false, radius: radius.resolve(_config.textDirection));
      }
    } catch (_) {
      // A custom shape. Guess below.
    }
    final square = (size.width - size.height).abs() < 2;
    if (square && size.shortestSide <= 80) return (circle: true, radius: null);
    return (
      circle: false,
      radius: BorderRadius.circular(math.min(size.height / 2, 24)),
    );
  }

  /// Text on a cover image would vanish, because both bones have the same
  /// colour. A solid bone with a later bone on it becomes a backdrop, and a
  /// surface hidden behind another one goes away.
  ///
  /// A circle only gives way to text, so an online dot leaves an avatar alone.
  // ponytail: compares pairs, fine for the few hundred bones a screen holds.
  void _dimBackgrounds() {
    bool isFill(Bone b) => b.type != BoneType.text && b.strokeWidth == null;
    for (var i = _bones.length - 1; i >= 0; i--) {
      final under = _bones[i];
      if (!isFill(under)) continue;
      var dim = false;
      var covered = false;
      for (var j = i + 1; j < _bones.length && !covered; j++) {
        final over = _bones[j];
        if (!under.bounds.overlaps(over.bounds)) continue;
        final shared = under.bounds.intersect(over.bounds);
        covered =
            over.type == BoneType.roundedRect &&
            isFill(over) &&
            _covers(shared, under.bounds);
        dim |=
            (under.type != BoneType.circle || over.type == BoneType.text) &&
            _area(shared) >= _area(over.bounds) / 2;
      }
      if (covered) {
        _bones.removeAt(i);
      } else if (dim && under.opacityScale == 1) {
        _bones[i] = under.withOpacityScale(_backdropOpacity);
      }
    }
  }

  double _area(Rect r) => r.width * r.height;

  /// Whether [outer] reaches every edge of [inner], give or take rounding.
  bool _covers(Rect outer, Rect inner) =>
      outer.left <= inner.left + 0.5 &&
      outer.top <= inner.top + 0.5 &&
      outer.right >= inner.right - 0.5 &&
      outer.bottom >= inner.bottom - 0.5;

  // ---- bones ----

  /// Adds one bone for the part of [box] at [at] with [size] (all of it by
  /// default), unless an ancestor clips it away.
  ///
  /// Without a [radius] of its own the bone's corners are [softness], except
  /// where they sit in the corner of a rounded clip.
  void _addBone(
    RenderBox box,
    _DetectContext ctx, {
    Offset at = Offset.zero,
    Size? size,
    bool circle = false,
    BorderRadius? radius,
    double softness = 4,
    BoneType? type,
    List<Rect>? lineRects,
    double? strokeWidth,
    double opacityScale = 1,
  }) {
    final local = at & (size ?? box.size);
    if (local.isEmpty) return;
    final matrix = _transformOf(box);
    if (matrix == null) return;
    final translation = MatrixUtils.getAsTranslation(matrix);
    final bounds = MatrixUtils.transformRect(matrix, local);
    final clip = ctx.clip;
    if (clip != null && !clip.overlaps(bounds)) return;

    var isCircle = circle;
    if (radius == null && !circle) {
      final shape = ctx.shapeRect;
      if (shape != null && ctx.shapeIsOval) {
        isCircle = type == null && _covers(bounds, shape);
      }
      radius = shape == null || ctx.shapeIsOval
          ? BorderRadius.circular(softness)
          : _cornersInside(shape, ctx.shapeRadius, bounds, softness);
    }
    _bones.add(
      Bone(
        rect: translation == null ? local : local.shift(translation),
        bounds: bounds,
        type: type ?? (isCircle ? BoneType.circle : BoneType.roundedRect),
        borderRadius: radius ?? BorderRadius.zero,
        lineRects: lineRects,
        transform: translation == null ? matrix : null,
        clip: clip == null || _covers(clip, bounds) ? null : clip,
        strokeWidth: strokeWidth,
        opacityScale: opacityScale,
      ),
    );
  }

  BorderRadius _cornersInside(
    Rect clip,
    BorderRadius clipRadius,
    Rect bounds,
    double softness,
  ) {
    final left = bounds.left <= clip.left + 0.5;
    final top = bounds.top <= clip.top + 0.5;
    final right = bounds.right >= clip.right - 0.5;
    final bottom = bounds.bottom >= clip.bottom - 0.5;
    final soft = Radius.circular(softness);
    return BorderRadius.only(
      topLeft: left && top ? clipRadius.topLeft : soft,
      topRight: right && top ? clipRadius.topRight : soft,
      bottomLeft: left && bottom ? clipRadius.bottomLeft : soft,
      bottomRight: right && bottom ? clipRadius.bottomRight : soft,
    );
  }

  void _addShape(RenderBox box, _DetectContext ctx, SkeletonShape shape) {
    final radius = shape.radius.resolve(_config.textDirection);
    _addBone(
      box,
      ctx,
      circle: shape.circle,
      // Square corners still follow a ClipRRect around them.
      radius: radius == BorderRadius.zero ? null : radius,
      softness: 0,
    );
  }

  void _addText(RenderParagraph p, _DetectContext ctx) {
    List<Rect>? lines;
    final length = p.text.toPlainText().length;
    if (length > 0) {
      try {
        // One entry per visual line.
        final rects = <Rect>[];
        for (final box in p.getBoxesForSelection(
          TextSelection(baseOffset: 0, extentOffset: length),
          boxHeightStyle: ui.BoxHeightStyle.max,
        )) {
          final rect = box.toRect();
          final i = rects.indexWhere((r) => (r.top - rect.top).abs() < 2);
          if (i < 0) {
            rects.add(rect);
          } else {
            rects[i] = rects[i].expandToInclude(rect);
          }
        }
        if (rects.isNotEmpty) {
          lines = [
            for (final r in rects)
              Rect.fromCenter(
                center: r.center,
                width: r.width,
                height: r.height * _config.textHeightFactor,
              ),
          ];
        }
      } catch (_) {
        // Some paragraphs (with placeholders, for example) may throw.
      }
    }
    _addBone(
      p,
      ctx,
      type: BoneType.text,
      radius: BorderRadius.circular(4),
      lineRects: lines,
    );
  }

  /// Adds the bones of a known control. False means [r] isn't one.
  bool _addControl(RenderBox r, _DetectContext ctx) {
    final size = r.size;
    switch (_kinds[r]) {
      case null:
        return false;
      case _WidgetKind.progress:
        break; // A spinner is already a loading state.
      case _WidgetKind.icon:
        _addBone(r, ctx, softness: size.shortestSide / 4);
      case _WidgetKind.radio:
        final ring = _drawnPart(size, const Size(20, 20));
        _addBone(
          r,
          ctx,
          at: ring.topLeft,
          size: ring.size,
          circle: true,
          strokeWidth: 2,
        );
      case _WidgetKind.checkbox:
        final square = _drawnPart(size, const Size(18, 18));
        _addBone(
          r,
          ctx,
          at: square.topLeft,
          size: square.size,
          radius: BorderRadius.circular(3),
          strokeWidth: 2,
        );
      case _WidgetKind.textField:
        _addBone(r, ctx, radius: BorderRadius.circular(8));
      case _WidgetKind.switchControl:
        final track = _drawnPart(size, const Size(52, 32));
        final thumb = track.height * 0.75;
        final inset = (track.height - thumb) / 2;
        _addTrackAndThumb(
          r,
          ctx,
          track: track,
          thumb:
              Offset(track.right - inset - thumb, track.top + inset) &
              Size.square(thumb),
        );
      case _WidgetKind.slider:
        // The box is much taller than the track it draws.
        final center = size.center(Offset.zero);
        _addTrackAndThumb(
          r,
          ctx,
          track: Rect.fromCenter(center: center, width: size.width, height: 4),
          thumb: Rect.fromCircle(center: center, radius: 10),
        );
      case _WidgetKind.button:
        // The outer box includes the tap target's padding; the Material
        // inside is the part you see. Buttons without one are just text.
        final material = _firstMaterial(r);
        if (material == null) return false;
        final shape = _materialShape(material);
        _addBone(
          material,
          ctx,
          circle: shape.circle,
          radius: shape.radius ?? BorderRadius.circular(4),
        );
    }
    return true;
  }

  /// Small controls sit in the middle of a much larger tap target.
  Rect _drawnPart(Size box, Size drawn) => Rect.fromCenter(
    center: box.center(Offset.zero),
    width: math.min(box.width, drawn.width),
    height: math.min(box.height, drawn.height),
  );

  RenderBox? _firstMaterial(RenderObject ro) {
    if (ro is RenderPhysicalShape || ro is RenderPhysicalModel) {
      return ro as RenderBox;
    }
    RenderBox? found;
    _visitPainted(ro, (child) => found ??= _firstMaterial(child));
    return found;
  }

  void _addTrackAndThumb(
    RenderBox r,
    _DetectContext ctx, {
    required Rect track,
    required Rect thumb,
  }) {
    _addBone(
      r,
      ctx,
      at: track.topLeft,
      size: track.size,
      radius: BorderRadius.circular(track.height / 2),
      opacityScale: 0.55,
    );
    _addBone(r, ctx, at: thumb.topLeft, size: thumb.size, circle: true);
  }

  /// A [CustomPaint] with nothing inside is almost always a chart. Small
  /// squares become a circle (donut, gauge), wide panels a row of bars, and
  /// the rest a plain block.
  void _addChart(RenderBox r, _DetectContext ctx) {
    final size = r.size;
    if (size.isEmpty) return;
    final aspect = size.width / size.height;
    if ((aspect - 1).abs() < 0.15 && size.shortestSide <= 200) {
      _addBone(r, ctx, circle: true);
    } else if (aspect >= 1.4 && size.height >= 50) {
      const heights = [0.55, 0.85, 0.40, 0.70, 0.60, 0.90, 0.48];
      final width = size.width / (heights.length * 1.6);
      final gap = (size.width - heights.length * width) / (heights.length + 1);
      for (final (i, h) in heights.indexed) {
        _addBone(
          r,
          ctx,
          at: Offset(gap + (gap + width) * i, size.height * (1 - h)),
          size: Size(width, size.height * h),
          radius: BorderRadius.circular(4),
        );
      }
    } else {
      _addBone(r, ctx, radius: BorderRadius.circular(4));
    }
  }

  /// Border-only decorations such as `Divider` become a line where the border
  /// is, not a filled box.
  void _addBorder(RenderDecoratedBox r, _DetectContext ctx) {
    final decoration = r.decoration;
    if (decoration is! BoxDecoration) return;
    final border = decoration.border;
    if (border == null) return;
    var thickness = 1.0;
    var top = 0.0;
    if (border is Border) {
      final widest = [
        border.top.width,
        border.right.width,
        border.bottom.width,
        border.left.width,
      ].reduce(math.max);
      if (widest > 0) thickness = widest;
      if (border.bottom.width > 0 && border.top.width == 0) {
        top = r.size.height - thickness;
      } else if (border.top.width == 0 || border.bottom.width > 0) {
        top = (r.size.height - thickness) / 2;
      }
    }
    _addBone(
      r,
      ctx,
      at: Offset(0, top),
      size: Size(r.size.width, thickness),
      radius: BorderRadius.circular(thickness / 2),
    );
  }

  // ---- noticing changes ----

  /// A cheap summary of everything the bones are made from: which render
  /// objects are painted, where, how big, and with what text or decoration.
  // ponytail: misses changes that keep all of those, such as an animated
  // Transform or a colour turning transparent. Hash those too if it matters.
  int _fingerprintOf(RenderObject root) {
    var hash = root is RenderBox ? root.size.hashCode : 0;
    void visit(RenderObject ro) {
      final parentData = ro.parentData;
      hash = Object.hash(
        hash,
        identityHashCode(ro),
        ro is RenderBox ? ro.size : null,
        parentData is BoxParentData ? parentData.offset : null,
        switch (ro) {
          RenderParagraph() => identityHashCode(ro.text),
          RenderDecoratedBox() => identityHashCode(ro.decoration),
          _ => null,
        },
      );
      if (ro is! RenderSkeletonIgnore && ro is! RenderSkeletonOmit) {
        _visitPainted(ro, visit);
      }
    }

    _visitPainted(root, visit);
    return hash;
  }
}
