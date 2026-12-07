part of 'render_mirror_skeleton.dart';

/// The lowest opacity in each of the styles that change opacity.
const double _pulseMin = 0.55;
const double _fadeMin = 0.2;
const double _waveMin = 0.45;

extension _BonePainting on RenderSkeletonMixin {
  bool get _isMoving => _ticker?.isActive ?? false;

  bool get _isHorizontal =>
      _config.direction == ShimmerDirection.leftToRight ||
      _config.direction == ShimmerDirection.rightToLeft;

  /// Where the sweep is along its axis, in the skeleton's coordinates.
  ///
  /// It crosses the whole screen, from just outside one edge to just outside
  /// the other, so skeletons side by side share one sweep.
  double _sweepCenter(double length, double band) {
    final reversed =
        _config.direction == ShimmerDirection.rightToLeft ||
        _config.direction == ShimmerDirection.bottomToTop;
    final t = reversed ? 1 - _phase : _phase;
    final origin = MatrixUtils.transformPoint(
      getTransformTo(null),
      Offset.zero,
    );
    return t * (length + band) -
        band / 2 -
        (_isHorizontal ? origin.dx : origin.dy);
  }

  double get _axisLength {
    final screen = _config.screenSize.isEmpty
        ? paintBounds.size
        : _config.screenSize;
    return _isHorizontal ? screen.width : screen.height;
  }

  void _paintBones(Canvas canvas, Offset offset) {
    if (_bones.isEmpty) return;
    final color = _config.color.withValues(
      alpha: _config.color.a * _pulseOpacity,
    );
    final shader = _shimmerShader(color, offset);
    final opacityOf = _waveOpacity();

    // Translucent bones would add up where they overlap, showing a card's
    // edge through the avatar on it. So draw them opaque as a mask, then
    // colour the mask once.
    final layered = color.a < 1;
    var area = Rect.zero;
    if (layered) {
      area = _bones
          .map((b) => b.bounds)
          .reduce((a, b) => a.expandToInclude(b))
          .shift(offset)
          .inflate(1);
      canvas.saveLayer(area, Paint());
    }
    final paint = Paint();
    if (!layered) paint.shader = shader;
    final base = layered ? const Color(0xFF000000) : color;
    for (final bone in _bones) {
      paint
        ..color = base.withValues(alpha: bone.opacityScale * opacityOf(bone))
        ..style = bone.strokeWidth == null
            ? PaintingStyle.fill
            : PaintingStyle.stroke
        ..strokeWidth = bone.strokeWidth ?? 0;
      _paintBone(canvas, offset, bone, paint);
    }
    if (layered) {
      canvas
        ..drawRect(
          area,
          Paint()
            ..blendMode = BlendMode.srcIn
            ..color = shader == null ? color : const Color(0xFF000000)
            ..shader = shader,
        )
        ..restore();
    }
  }

  double get _pulseOpacity {
    final min = switch (_config.style) {
      MirrorSkeletonStyle.pulse => _pulseMin,
      MirrorSkeletonStyle.fade => _fadeMin,
      _ => 1.0,
    };
    if (min == 1 || !_isMoving) return 1;
    final triangle = 1 - (_phase * 2 - 1).abs(); // 0 → 1 → 0
    return min + (1 - min) * triangle;
  }

  /// Bones near the wave are at full strength, the rest dimmed.
  double Function(Bone) _waveOpacity() {
    if (_config.style != MirrorSkeletonStyle.wave || !_isMoving) {
      return (_) => 1;
    }
    final length = _axisLength;
    final band = (length * 0.5).clamp(120.0, 400.0);
    final center = _sweepCenter(length, band);
    return (bone) {
      final at = _isHorizontal ? bone.bounds.center.dx : bone.bounds.center.dy;
      final near = math.max(0.0, 1 - (at - center).abs() / band);
      return _waveMin + (1 - _waveMin) * near;
    };
  }

  /// The bone colour with the highlight in it. One gradient serves all bones.
  ui.Shader? _shimmerShader(Color color, Offset offset) {
    if (_config.style != MirrorSkeletonStyle.shimmer || !_isMoving) return null;
    final length = _axisLength;
    final band = (length * 0.3).clamp(80.0, 240.0);
    final center =
        _sweepCenter(length, band) + (_isHorizontal ? offset.dx : offset.dy);
    Offset at(double v) => _isHorizontal ? Offset(v, 0) : Offset(0, v);
    final highlight = Color.alphaBlend(
      _config.highlightColor.withValues(alpha: _config.highlightIntensity),
      color,
    );
    return ui.Gradient.linear(
      at(center - band / 2),
      at(center + band / 2),
      [color, highlight, color],
      const [0, 0.5, 1],
    );
  }

  void _paintBone(Canvas canvas, Offset offset, Bone bone, Paint paint) {
    final clip = bone.clip;
    if (clip != null) {
      canvas
        ..save()
        ..clipRect(clip.shift(offset));
    }
    final transform = bone.transform;
    if (transform == null) {
      for (final shape in _shapesOf(bone)) {
        canvas.drawRRect(shape.shift(offset), paint);
      }
    } else {
      // Transform the shape and not the canvas, which would also move the
      // gradient.
      final path = Path();
      _shapesOf(bone).forEach(path.addRRect);
      canvas.drawPath(path.transform(transform.storage).shift(offset), paint);
    }
    if (clip != null) canvas.restore();
  }

  Iterable<RRect> _shapesOf(Bone bone) {
    // Keeps outlines inside the bone.
    final rect = bone.rect.deflate((bone.strokeWidth ?? 0) / 2);
    switch (bone.type) {
      case BoneType.circle:
        final radius = rect.shortestSide / 2;
        return [
          RRect.fromRectAndRadius(
            Rect.fromCircle(center: rect.center, radius: radius),
            Radius.circular(radius),
          ),
        ];
      case BoneType.text:
        return [
          for (final line in bone.lineRects ?? [Offset.zero & rect.size])
            bone.borderRadius.toRRect(line.shift(rect.topLeft)),
        ];
      case BoneType.roundedRect:
        return [bone.borderRadius.toRRect(rect)];
    }
  }

  /// Paints each `SkeletonIgnore` with the clip, opacity and transform its
  /// ancestors would have given it.
  void _paintIgnored(PaintingContext context, Offset offset) {
    for (final region in _ignored) {
      final child = region.box.child;
      if (!region.box.attached || child == null) continue;

      void paintContent(PaintingContext context, Offset offset) {
        final translation = MatrixUtils.getAsTranslation(region.transform);
        if (translation != null) {
          context.paintChild(child, offset + translation);
        } else {
          context.pushTransform(
            true,
            offset,
            region.transform,
            (context, offset) => context.paintChild(child, offset),
          );
        }
      }

      void paintFaded(PaintingContext context, Offset offset) {
        if (region.opacity >= 1) {
          paintContent(context, offset);
        } else {
          context.pushOpacity(
            offset,
            (255 * region.opacity).round(),
            paintContent,
          );
        }
      }

      final clip = region.clip;
      if (clip == null) {
        paintFaded(context, offset);
      } else {
        context.pushClipRect(true, offset, clip, paintFaded);
      }
    }
  }
}
