import 'dart:io';
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart' as old;
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoSlider;
import 'package:material_ui/material_ui.dart';
import 'package:mirror_skeleton/mirror_skeleton.dart';
import 'package:mirror_skeleton/src/render_mirror_skeleton.dart';

const _tick = Duration(milliseconds: 16);
const _box = SizedBox(
  width: 50,
  height: 50,
  child: ColoredBox(color: Colors.white),
);

RenderMirrorSkeleton _render(WidgetTester tester) => tester
    .renderObject<RenderMirrorSkeleton>(find.byType(MirrorSkeleton).first);

/// A `material_ui` app, unlike the other two test files.
Widget _app(Widget child) => MaterialApp(
  home: Align(
    alignment: Alignment.topLeft,
    child: Material(type: MaterialType.transparency, child: child),
  ),
);

Future<List<Bone>> _bonesOf(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(_app(MirrorSkeleton(isLoading: true, child: child)));
  await tester.pump(_tick);
  return _render(tester).bones;
}

Future<List<Color>> _pixels(
  WidgetTester tester,
  GlobalKey key,
  List<(int, int)> points,
) async {
  late List<Color> colors;
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage();
    final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    colors = [
      for (final (x, y) in points)
        Color.fromARGB(
          data.getUint8((y * image.width + x) * 4 + 3),
          data.getUint8((y * image.width + x) * 4),
          data.getUint8((y * image.width + x) * 4 + 1),
          data.getUint8((y * image.width + x) * 4 + 2),
        ),
    ];
    image.dispose();
  });
  return colors;
}

void main() {
  group('detection', () {
    test('B0 nothing in lib depends on class names', () {
      final offenders = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.readAsStringSync().contains('runtimeType'));
      expect(offenders, isEmpty);
    });

    testWidgets('B15 material_ui controls are recognised', (tester) async {
      expect(
        await _bonesOf(
          tester,
          const TextField(
            decoration: InputDecoration(
              labelText: 'Email',
              prefixIcon: Icon(Icons.email),
            ),
          ),
        ),
        hasLength(1),
      );
      expect(
        await _bonesOf(tester, Switch(value: true, onChanged: (_) {})),
        hasLength(2),
      );
      expect(
        await _bonesOf(tester, const CircularProgressIndicator()),
        isEmpty,
      );
      expect(
        await _bonesOf(
          tester,
          FilledButton(onPressed: () {}, child: const Text('Go')),
        ),
        hasLength(1),
      );
      expect(
        await _bonesOf(tester, const Chip(label: Text('Chip'))),
        hasLength(1),
      );
      expect(
        await _bonesOf(
          tester,
          FloatingActionButton(onPressed: () {}, child: const Icon(Icons.add)),
        ),
        hasLength(1),
      );
    });

    testWidgets('B15 colours follow a theme from either library', (
      tester,
    ) async {
      Future<Color> colorIn(Widget Function(Widget) app) async {
        await tester.pumpWidget(
          app(const MirrorSkeleton(isLoading: true, child: _box)),
        );
        return _render(tester).config.color;
      }

      final dark = await colorIn(
        (home) => MaterialApp(theme: ThemeData.dark(), home: home),
      );
      await tester.pumpWidget(const SizedBox());
      final oldDark = await colorIn(
        (home) => old.MaterialApp(theme: old.ThemeData.dark(), home: home),
      );
      expect(dark.computeLuminance(), lessThan(0.1));
      expect(oldDark.computeLuminance(), lessThan(0.1));
    });

    testWidgets('sliders that were only matched by name still have bones', (
      tester,
    ) async {
      expect(
        await _bonesOf(
          tester,
          RangeSlider(values: const RangeValues(0.2, 0.8), onChanged: (_) {}),
        ),
        hasLength(2),
      );
      expect(
        await _bonesOf(tester, CupertinoSlider(value: 0.5, onChanged: (_) {})),
        hasLength(2),
      );
    });

    testWidgets('small controls are drawn at their own size', (tester) async {
      final bones = await _bonesOf(
        tester,
        Row(
          children: [
            Checkbox(value: false, onChanged: (_) {}),
            Switch(value: true, onChanged: (_) {}),
          ],
        ),
      );
      expect(bones.map((b) => b.size), [
        const Size(18, 18),
        const Size(52, 32),
        const Size(24, 24),
      ]);
      expect(bones.first.rect.center, const Offset(24, 24));
    });

    testWidgets('controls keep their shape when scaled', (tester) async {
      final bones = await _bonesOf(
        tester,
        Transform.scale(
          scale: 2,
          alignment: Alignment.topLeft,
          child: Switch(value: true, onChanged: (_) {}),
        ),
      );
      final [track, thumb] = bones;
      expect(track.bounds.size, const Size(104, 64));
      expect(thumb.bounds.center.dy, track.bounds.center.dy);
      expect(thumb.bounds.right, track.bounds.right - 8);
    });

    testWidgets('content that cannot be located is skipped', (tester) async {
      final bones = await _bonesOf(
        tester,
        const Column(
          children: [
            _Unlocatable(child: ClipRect(child: _box)),
            _box,
          ],
        ),
      );
      expect(bones, hasLength(1));
    });

    testWidgets('B2 drops hidden rows and clips the one at the edge', (
      tester,
    ) async {
      final bones = await _bonesOf(
        tester,
        SizedBox(
          width: 100,
          height: 120,
          child: ListView(
            padding: EdgeInsets.zero,
            children: List.filled(10, _box),
          ),
        ),
      );
      expect(bones, hasLength(3));
      expect(bones.first.clip, isNull);
      expect(bones.last.clip, const Rect.fromLTWH(0, 0, 100, 120));
    });

    testWidgets('B2 keeps content that overflows on purpose', (tester) async {
      final bones = await _bonesOf(
        tester,
        const SizedBox(
          width: 100,
          height: 100,
          child: Stack(
            clipBehavior: Clip.none,
            children: [Positioned(left: 80, top: 80, child: _box)],
          ),
        ),
      );
      expect(bones.single.clip, isNull);
      expect(bones.single.bounds.right, 130);
    });

    testWidgets('B5 an online dot does not dim the avatar', (tester) async {
      final bones = await _bonesOf(
        tester,
        const Stack(
          children: [
            CircleAvatar(radius: 24),
            Positioned(right: 0, bottom: 0, child: CircleAvatar(radius: 6)),
          ],
        ),
      );
      expect(bones.map((b) => b.opacityScale), everyElement(1));
    });

    testWidgets('B5 an image under a scrim counts once', (tester) async {
      final bones = await _bonesOf(
        tester,
        const SizedBox(
          width: 200,
          height: 100,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(color: Colors.blue),
              ColoredBox(color: Colors.black38),
              Align(child: Text('Title')),
            ],
          ),
        ),
      );
      expect(bones, hasLength(2));
      expect(bones.first.opacityScale, lessThan(1));
    });

    testWidgets('B8 Visibility, IndexedStack and AnimatedOpacity', (
      tester,
    ) async {
      expect(
        await _bonesOf(
          tester,
          const Visibility.maintain(visible: false, child: _box),
        ),
        isEmpty,
      );
      expect(
        await _bonesOf(
          tester,
          const AnimatedOpacity(
            opacity: 0,
            duration: Duration(seconds: 1),
            child: _box,
          ),
        ),
        isEmpty,
      );
      expect(
        await _bonesOf(tester, const IndexedStack(children: [_box, _box])),
        hasLength(1),
      );
      expect(
        await _bonesOf(
          tester,
          const Visibility(visible: false, replacement: _box, child: Text('a')),
        ),
        hasLength(1),
        reason: 'the replacement is visible',
      );
    });

    testWidgets('a transparent Material has no bone, an empty Card has one', (
      tester,
    ) async {
      expect(
        await _bonesOf(
          tester,
          const Material(
            color: Colors.transparent,
            child: SizedBox(width: 80, height: 40),
          ),
        ),
        isEmpty,
      );
      expect(
        await _bonesOf(
          tester,
          const Card(child: SizedBox(width: 300, height: 120)),
        ),
        hasLength(1),
        reason: "the Material's border painter is not a chart",
      );
    });

    testWidgets('B11 a card only rounds the corners it shares', (tester) async {
      final bones = await _bonesOf(
        tester,
        const Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(20)),
          ),
          child: SizedBox(
            width: 200,
            height: 200,
            child: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: 200,
                height: 80,
                child: ColoredBox(color: Colors.red),
              ),
            ),
          ),
        ),
      );
      expect(bones.last.borderRadius.topLeft.x, 20);
      expect(bones.last.borderRadius.topRight.x, 20);
      expect(bones.last.borderRadius.bottomLeft.x, 4);
    });

    testWidgets('mixed and directional corners are kept', (tester) async {
      final bones = await _bonesOf(
        tester,
        Directionality(
          textDirection: TextDirection.ltr,
          child: Container(
            width: 100,
            height: 50,
            decoration: const BoxDecoration(
              color: Colors.green,
              borderRadius: BorderRadiusDirectional.only(
                topStart: Radius.circular(15),
                bottomEnd: Radius.circular(9),
              ),
            ),
          ),
        ),
      );
      expect(
        bones.single.borderRadius,
        const BorderRadius.only(
          topLeft: Radius.circular(15),
          bottomRight: Radius.circular(9),
        ),
      );
    });
  });

  group('B6 content that changes on its own', () {
    testWidgets('is picked up below a relayout boundary', (tester) async {
      final text = ValueNotifier('One');
      addTearDown(text.dispose);
      for (final still in [false, true]) {
        text.value = 'One';
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(disableAnimations: still),
            child: _app(
              MirrorSkeleton(
                isLoading: true,
                child: SizedBox(
                  width: 300,
                  height: 100,
                  child: Center(
                    child: ValueListenableBuilder(
                      valueListenable: text,
                      builder: (_, value, _) => Text(value),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump(_tick);
        final before = _render(tester).bones.single.size.width;
        text.value = 'One two three';
        await tester.pump(const Duration(milliseconds: 120));
        await tester.pump(_tick);
        expect(
          _render(tester).bones.single.size.width,
          greaterThan(before),
          reason: 'reduced motion: $still',
        );
      }
    });

    testWidgets('unrelated frames keep the same bones', (tester) async {
      await _bonesOf(tester, const SizedBox(width: 200, child: Text('One')));
      final before = _render(tester).bones.single;
      for (var i = 0; i < 20; i++) {
        await tester.pump(_tick);
      }
      expect(_render(tester).bones.single, same(before));
    });

    testWidgets('bones follow a programmatic scroll', (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await _bonesOf(
        tester,
        SizedBox(
          width: 100,
          height: 100,
          child: ListView(
            controller: controller,
            padding: EdgeInsets.zero,
            children: List.filled(10, _box),
          ),
        ),
      );
      controller.jumpTo(20);
      await tester.pump(_tick);
      expect(_render(tester).bones.first.offset.dy, -20);
    });
  });

  group('SkeletonIgnore', () {
    testWidgets('survives inside an otherwise empty card', (tester) async {
      final key = GlobalKey();
      await tester.pumpWidget(
        _app(
          RepaintBoundary(
            key: key,
            child: const MirrorSkeleton(
              isLoading: true,
              child: ColoredBox(
                color: Colors.white,
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: SkeletonIgnore(
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: ColoredBox(color: Color(0xFFFF0000)),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      expect(await _pixels(tester, key, [(30, 30)]), [const Color(0xFFFF0000)]);
    });

    testWidgets('keeps the opacity, scale and clip around it', (tester) async {
      final key = GlobalKey();
      var taps = 0;
      await tester.pumpWidget(
        _app(
          RepaintBoundary(
            key: key,
            child: ColoredBox(
              color: const Color(0xFF000000),
              child: MirrorSkeleton(
                isLoading: true,
                child: SizedBox(
                  width: 100,
                  height: 100,
                  child: Opacity(
                    opacity: 0.5,
                    child: ClipRect(
                      clipper: const _LeftHalf(),
                      child: Transform.scale(
                        scale: 2,
                        alignment: Alignment.topLeft,
                        child: Align(
                          alignment: Alignment.topLeft,
                          child: SkeletonIgnore(
                            child: GestureDetector(
                              onTap: () => taps++,
                              child: const SizedBox(
                                width: 40,
                                height: 40,
                                child: ColoredBox(color: Color(0xFFFFFFFF)),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final [inside, scaled, clipped] = await _pixels(tester, key, [
        (10, 10),
        (45, 70),
        (60, 10),
      ]);
      expect(inside.r, closeTo(0.5, 0.02));
      expect(scaled.r, closeTo(0.5, 0.02));
      expect(clipped, const Color(0xFF000000));
      await tester.tapAt(const Offset(45, 70));
      await tester.tapAt(const Offset(60, 10));
      expect(taps, 1);
    });

    testWidgets('is painted once while fading', (tester) async {
      final key = GlobalKey();
      Widget app(bool loading) => _app(
        RepaintBoundary(
          key: key,
          child: ColoredBox(
            color: const Color(0xFF000000),
            child: MirrorSkeleton(
              isLoading: loading,
              child: const RepaintBoundary(
                child: SkeletonIgnore(
                  child: SizedBox(
                    width: 40,
                    height: 40,
                    child: ColoredBox(color: Color(0x80FFFFFF)),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      Future<double> brightness() async =>
          (await _pixels(tester, key, [(20, 20)])).single.r;

      await tester.pumpWidget(app(false));
      final loaded = await brightness();
      await tester.pumpWidget(app(true));
      await tester.pump(_tick);
      expect(await brightness(), closeTo(loaded, 0.01));
      await tester.pumpWidget(app(false));
      await tester.pump(const Duration(milliseconds: 100));
      expect(await brightness(), closeTo(loaded, 0.01));
      await tester.pumpAndSettle();
      expect(await brightness(), closeTo(loaded, 0.01));
    });
  });

  testWidgets('SkeletonOmit, SkeletonUnite and SkeletonBox', (tester) async {
    expect(await _bonesOf(tester, const SkeletonOmit(child: _box)), isEmpty);

    final united = await _bonesOf(
      tester,
      const SkeletonUnite(
        borderRadius: BorderRadius.all(Radius.circular(12)),
        child: Column(mainAxisSize: MainAxisSize.min, children: [_box, _box]),
      ),
    );
    expect(united.single.size, const Size(50, 100));
    expect(united.single.cornerRadius, 12);

    final boxes = await _bonesOf(
      tester,
      const Column(
        children: [
          SkeletonBox(height: 20),
          SkeletonBox.circle(size: 30),
          SkeletonBox(width: 10),
        ],
      ),
    );
    expect(boxes.map((b) => b.size), [const Size(800, 20), const Size(30, 30)]);
    expect(boxes.last.type, BoneType.circle);
  });

  testWidgets('MirrorSkeleton.fill fills, resizes and stays silent', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    for (final size in [const Size(80, 60), const Size(120, 90)]) {
      await tester.pumpWidget(
        _app(SizedBox.fromSize(size: size, child: const MirrorSkeleton.fill())),
      );
      await tester.pump(_tick);
      expect(_render(tester).bones.single.size, size);
      expect(_render(tester).bones.single.opacityScale, 1);
    }
    expect(find.bySemanticsLabel('Loading'), findsNothing);

    // An image placeholder inside a card that is itself loading.
    final nested = await _bonesOf(
      tester,
      const SizedBox(width: 40, height: 40, child: MirrorSkeleton.fill()),
    );
    expect(nested.single.size, const Size(40, 40));
    final clipped = await _bonesOf(
      tester,
      ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: const SizedBox(
          width: 40,
          height: 40,
          child: MirrorSkeleton.fill(),
        ),
      ),
    );
    expect(clipped.single.cornerRadius, 16);
    handle.dispose();
  });

  testWidgets('theme values apply and can be overridden', (tester) async {
    Widget app(MirrorSkeleton skeleton) => MirrorSkeletonTheme(
      shimmerColor: Colors.red,
      style: MirrorSkeletonStyle.pulse,
      semanticsLabel: 'Laden',
      child: _app(skeleton),
    );
    await tester.pumpWidget(
      app(const MirrorSkeleton(isLoading: true, child: _box)),
    );
    expect(_render(tester).config.color, Colors.red);
    expect(_render(tester).config.style, MirrorSkeletonStyle.pulse);
    expect(_render(tester).config.semanticsLabel, 'Laden');
    await tester.pumpWidget(
      app(
        const MirrorSkeleton(
          isLoading: true,
          shimmerColor: Colors.blue,
          semanticsLabel: null,
          child: _box,
        ),
      ),
    );
    expect(_render(tester).config.color, Colors.blue);
    expect(_render(tester).config.semanticsLabel, isNull);
  });

  testWidgets('allowScrolling scrolls and refreshes but blocks taps', (
    tester,
  ) async {
    var taps = 0;
    var refreshes = 0;
    final controller = ScrollController();
    addTearDown(controller.dispose);
    Widget app({required bool allow}) => _app(
      SizedBox(
        height: 300,
        child: RefreshIndicator(
          onRefresh: () async => refreshes++,
          child: MirrorSkeleton(
            isLoading: true,
            allowScrolling: allow,
            child: ListView(
              controller: controller,
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                for (var i = 0; i < 20; i++)
                  ListTile(title: Text('$i'), onTap: () => taps++),
              ],
            ),
          ),
        ),
      ),
    );
    const center = Offset(100, 150);

    await tester.pumpWidget(app(allow: false));
    await tester.dragFrom(center, const Offset(0, -100));
    expect(controller.offset, 0);

    await tester.pumpWidget(app(allow: true));
    await tester.pump(_tick);
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 400));
    expect(taps, 0);
    await tester.dragFrom(center, const Offset(0, -100));
    await tester.pump(_tick);
    expect(controller.offset, greaterThan(50));
    controller.jumpTo(0);
    await tester.pump(_tick);
    await tester.flingFrom(center, const Offset(0, 250), 1000);
    for (var i = 0; i < 100; i++) {
      await tester.pump(_tick);
    }
    expect(refreshes, 1);
  });

  group('showAfter and minimumVisible', () {
    Widget app({required bool loading}) => _app(
      MirrorSkeleton(
        isLoading: loading,
        showAfter: const Duration(milliseconds: 200),
        minimumVisible: const Duration(milliseconds: 500),
        child: _box,
      ),
    );

    testWidgets('a fast load never shows bones', (tester) async {
      await tester.pumpWidget(app(loading: true));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.pumpWidget(app(loading: false));
      expect(_render(tester).fadeValue, 0);
      await tester.pump(const Duration(milliseconds: 300));
      expect(_render(tester).fadeValue, 0);
    });

    testWidgets('bones that did show stay for the minimum', (tester) async {
      await tester.pumpWidget(app(loading: true));
      await tester.pump(const Duration(milliseconds: 210));
      await tester.pumpWidget(app(loading: false));
      await tester.pump(const Duration(milliseconds: 300));
      expect(_render(tester).fadeValue, 1);
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pumpAndSettle();
      expect(_render(tester).fadeValue, 0);
    });
  });

  testWidgets('reduced motion skips the crossfade', (tester) async {
    Widget app(bool loading) => MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
      child: MirrorSkeleton(isLoading: loading, child: _box),
    );
    await tester.pumpWidget(app(true));
    await tester.pumpWidget(app(false));
    expect(_render(tester).fadeValue, 0);
  });

  testWidgets('translucent bones do not add up', (tester) async {
    final key = GlobalKey();
    await tester.pumpWidget(
      _app(
        RepaintBoundary(
          key: key,
          child: ColoredBox(
            color: const Color(0xFFFFFFFF),
            child: MirrorSkeleton(
              isLoading: true,
              shimmerColor: const Color(0x80000000),
              shimmerHighlightIntensity: 0,
              child: SizedBox(
                width: 200,
                height: 100,
                child: Stack(
                  children: [
                    // Half of the avatar is on the card.
                    const Positioned.fill(
                      top: 50,
                      child: ColoredBox(color: Colors.red),
                    ),
                    Positioned(
                      left: 20,
                      top: 10,
                      child: Container(
                        width: 80,
                        height: 80,
                        decoration: const BoxDecoration(
                          color: Colors.blue,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(_tick);
    final [above, below] = await _pixels(tester, key, [(60, 40), (60, 60)]);
    expect(above, below);
  });

  testWidgets('skeletons side by side share one sweep', (tester) async {
    final key = GlobalKey();
    Widget tile() => const MirrorSkeleton(
      isLoading: true,
      shimmerColor: Color(0xFF202020),
      child: SizedBox(
        width: 400,
        height: 50,
        child: ColoredBox(color: Colors.white),
      ),
    );
    await tester.pumpWidget(
      _app(
        RepaintBoundary(
          key: key,
          child: Column(children: [tile(), const SizedBox(height: 10)]),
        ),
      ),
    );
    // The second one starts later.
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpWidget(
      _app(
        RepaintBoundary(
          key: key,
          child: Column(children: [tile(), const SizedBox(height: 10), tile()]),
        ),
      ),
    );
    final colors = <Color>{};
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      final [a, b] = await _pixels(tester, key, [(200, 25), (200, 85)]);
      expect(a, b);
      colors.add(a);
    }
    expect(colors.length, greaterThan(1), reason: 'the sweep passed by');
  });

  testWidgets('the sweep follows the reading direction', (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.rtl,
        child: MirrorSkeleton(isLoading: true, child: _box),
      ),
    );
    expect(_render(tester).config.direction, ShimmerDirection.rightToLeft);
  });

  testWidgets('text bones are thinner than the line', (tester) async {
    final bone = (await _bonesOf(tester, const Text('Hello'))).single;
    expect(
      bone.lineRects!.single.height,
      moreOrLessEquals(bone.size.height * 0.7, epsilon: 0.5),
    );
  });

  testWidgets('only late frames slow the shimmer down', (tester) async {
    await _bonesOf(tester, _box);
    void report({required int build, required int raster, int wait = 0}) {
      SchedulerBinding.instance.platformDispatcher.onReportTimings!([
        for (var i = 0; i < 30; i++)
          FrameTiming(
            vsyncStart: 0,
            buildStart: 0,
            buildFinish: build,
            rasterStart: build + wait,
            rasterFinish: build + wait + raster,
            rasterFinishWallTime: 0,
          ),
      ]);
    }

    report(build: 10000, raster: 10000, wait: 6000);
    expect(debugSkeletonsSlowedDown, isFalse);
    report(build: 5000, raster: 30000);
    expect(debugSkeletonsSlowedDown, isTrue);
    await tester.pumpWidget(const SizedBox());
    expect(debugSkeletonsSlowedDown, isFalse);
  });

  testWidgets('SliverMirrorSkeleton scrolls, blocks taps and fades', (
    tester,
  ) async {
    var taps = 0;
    var brandTaps = 0;
    final controller = ScrollController();
    addTearDown(controller.dispose);
    Widget app({required bool loading}) => _app(
      CustomScrollView(
        controller: controller,
        slivers: [
          const SliverToBoxAdapter(child: SizedBox(height: 100)),
          SliverMirrorSkeleton(
            isLoading: loading,
            sliver: SliverList.list(
              children: [
                SkeletonIgnore(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => brandTaps++,
                    child: const SizedBox(height: 50),
                  ),
                ),
                for (var i = 0; i < 30; i++)
                  GestureDetector(
                    onTap: () => taps++,
                    child: const SizedBox(
                      height: 50,
                      child: ColoredBox(color: Colors.white),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    List<Bone> bones() => tester
        .renderObject<RenderSliverMirrorSkeleton>(
          find.byType(SliverMirrorSkeleton),
        )
        .bones;

    await tester.pumpWidget(app(loading: true));
    await tester.pump(_tick);
    expect(bones().first.offset.dy, 50);
    await tester.tapAt(const Offset(50, 220));
    await tester.tapAt(const Offset(50, 120));
    expect((taps, brandTaps), (0, 1));

    await tester.dragFrom(const Offset(50, 400), const Offset(0, -220));
    await tester.pump(_tick);
    expect(controller.offset, greaterThan(150));
    // The sliver's origin stays at the top of the viewport.
    expect(bones().first.offset.dy, lessThanOrEqualTo(0));

    await tester.pumpWidget(app(loading: false));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(50, 220));
    expect(taps, 1);
  });

  test('BoneMock.words', () {
    expect(BoneMock.words(15).split(' '), hasLength(15));
    expect(BoneMock.words(0), isEmpty);
  });
}

class _LeftHalf extends CustomClipper<Rect> {
  const _LeftHalf();
  @override
  Rect getClip(Size size) => Offset.zero & Size(size.width / 2, size.height);
  @override
  bool shouldReclip(_LeftHalf oldClipper) => false;
}

class _Unlocatable extends SingleChildRenderObjectWidget {
  const _Unlocatable({super.child});
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderUnlocatable();
}

class _RenderUnlocatable extends RenderProxyBox {
  @override
  void applyPaintTransform(RenderObject child, Matrix4 transform) =>
      throw StateError('no position');
}
