import 'dart:ui' as ui;

// Covers apps that are still on the old Material library.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirror_skeleton/mirror_skeleton.dart';
import 'package:mirror_skeleton/src/render_mirror_skeleton.dart';

RenderMirrorSkeleton _render(WidgetTester tester) =>
    tester.renderObject<RenderMirrorSkeleton>(find.byType(MirrorSkeleton));

Future<List<Bone>> _bonesOf(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Align(
        alignment: Alignment.topLeft,
        child: MirrorSkeleton(isLoading: true, child: child),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 16));
  return _render(tester).bones;
}

/// Colour of one pixel of the [RepaintBoundary] with [key].
Future<Color> _pixel(WidgetTester tester, GlobalKey key, int x, int y) async {
  late Color color;
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage();
    final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    final i = (y * image.width + x) * 4;
    color = Color.fromARGB(
      data.getUint8(i + 3),
      data.getUint8(i),
      data.getUint8(i + 1),
      data.getUint8(i + 2),
    );
  });
  return color;
}

class _CountingPainter extends CustomPainter {
  _CountingPainter(this.onPaint);
  final VoidCallback onPaint;
  @override
  void paint(Canvas canvas, Size size) => onPaint();
  @override
  bool shouldRepaint(_CountingPainter old) => false;
}

void main() {
  testWidgets('B1 keeps its bones after being re-attached', (tester) async {
    final key = GlobalKey();
    Widget app({required bool moved}) {
      final skeleton = SizedBox(
        key: key,
        width: 100,
        height: 100,
        child: const MirrorSkeleton(
          isLoading: true,
          child: ColoredBox(color: Colors.white),
        ),
      );
      return MaterialApp(
        home: Center(
          child: moved
              ? Padding(padding: EdgeInsets.zero, child: skeleton)
              : skeleton,
        ),
      );
    }

    await tester.pumpWidget(app(moved: false));
    expect(_render(tester).bones, hasLength(1));
    await tester.pumpWidget(app(moved: true));
    await tester.pump(const Duration(milliseconds: 16));
    expect(_render(tester).bones, hasLength(1));
  });

  testWidgets('B2 does not paint list rows outside the viewport', (
    tester,
  ) async {
    final key = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: RepaintBoundary(
          key: key,
          child: ColoredBox(
            color: Colors.black,
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 100,
                height: 100,
                child: MirrorSkeleton(
                  isLoading: true,
                  shimmerColor: Colors.red,
                  shimmerHighlightIntensity: 0,
                  child: ListView(
                    padding: EdgeInsets.zero,
                    children: List.filled(
                      10,
                      const SizedBox(
                        height: 50,
                        child: ColoredBox(color: Colors.white),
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
    await tester.pump(const Duration(milliseconds: 16));
    expect(await _pixel(tester, key, 50, 125), const Color(0xFF000000));
  });

  testWidgets('B3 stays inside an ancestor clip while fading out', (
    tester,
  ) async {
    final key = GlobalKey();
    Widget app({required bool loading}) => MaterialApp(
      home: RepaintBoundary(
        key: key,
        child: ColoredBox(
          color: Colors.black,
          child: Align(
            alignment: Alignment.topLeft,
            child: ClipRect(
              child: SizedBox(
                width: 50,
                height: 50,
                child: OverflowBox(
                  alignment: Alignment.topLeft,
                  maxWidth: 200,
                  maxHeight: 200,
                  child: MirrorSkeleton(
                    isLoading: loading,
                    shimmerColor: Colors.red,
                    child: const SizedBox(
                      width: 200,
                      height: 200,
                      child: ColoredBox(color: Colors.black),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpWidget(app(loading: true));
    await tester.pumpWidget(app(loading: false));
    await tester.pump(const Duration(milliseconds: 50));
    expect(await _pixel(tester, key, 150, 150), const Color(0xFF000000));
  });

  testWidgets('B4 does not repaint its siblings on every tick', (tester) async {
    var paints = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Column(
          children: [
            CustomPaint(
              size: const Size(10, 10),
              painter: _CountingPainter(() => paints++),
            ),
            const MirrorSkeleton(
              isLoading: true,
              child: SizedBox(
                width: 50,
                height: 50,
                child: ColoredBox(color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
    final before = paints;
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(paints, before);
  });

  testWidgets('B5 text over a full-size background stays visible', (
    tester,
  ) async {
    final bones = await _bonesOf(
      tester,
      const SizedBox(
        width: 200,
        height: 100,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: Colors.blue),
            Align(child: Text('Title')),
          ],
        ),
      ),
    );
    final cover = bones.firstWhere((b) => b.type != BoneType.text);
    final text = bones.firstWhere((b) => b.type == BoneType.text);
    expect(cover.opacityScale, lessThan(text.opacityScale));
  });

  testWidgets('B6 refreshes bones when content changes at the same size', (
    tester,
  ) async {
    Widget box(Widget child) => SizedBox(width: 200, height: 100, child: child);
    await _bonesOf(tester, box(const Text('One')));
    final bones = await _bonesOf(
      tester,
      box(const Column(children: [Text('One'), Text('Two')])),
    );
    expect(bones.where((b) => b.type == BoneType.text), hasLength(2));
  });

  testWidgets('B7 a transparent Container(color:) has no bone', (tester) async {
    final bones = await _bonesOf(
      tester,
      Container(width: 100, height: 100, color: Colors.transparent),
    );
    expect(bones, isEmpty);
  });

  testWidgets('B8 hidden content has no bones', (tester) async {
    const box = SizedBox(
      width: 50,
      height: 50,
      child: ColoredBox(color: Colors.white),
    );
    final bones = await _bonesOf(
      tester,
      const Column(
        children: [
          Offstage(child: box),
          Opacity(opacity: 0, child: box),
        ],
      ),
    );
    expect(bones, isEmpty);
  });

  testWidgets('B9 ShapeDecoration gets a bone', (tester) async {
    final bones = await _bonesOf(
      tester,
      Container(
        width: 100,
        height: 40,
        decoration: const ShapeDecoration(
          shape: StadiumBorder(),
          color: Colors.white,
        ),
      ),
    );
    expect(bones, hasLength(1));
    expect(bones.single.cornerRadius, 20);
  });

  testWidgets('B10 BorderRadiusDirectional is read', (tester) async {
    final bones = await _bonesOf(
      tester,
      Container(
        width: 100,
        height: 100,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadiusDirectional.circular(32),
        ),
      ),
    );
    expect(bones.single.cornerRadius, 32);
  });

  testWidgets('B11 a card clip does not round everything inside the card', (
    tester,
  ) async {
    final bones = await _bonesOf(
      tester,
      ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: const SizedBox(
          width: 200,
          height: 200,
          child: Padding(
            padding: EdgeInsets.all(60),
            child: ColoredBox(color: Colors.white),
          ),
        ),
      ),
    );
    expect(bones.single.cornerRadius, lessThan(24));
  });

  testWidgets('B12 a short Material row keeps its contents', (tester) async {
    final bones = await _bonesOf(
      tester,
      const SizedBox(
        width: 300,
        height: 56,
        child: Material(
          color: Colors.grey,
          child: Row(
            children: [
              CircleAvatar(),
              Expanded(child: Text('Name')),
              Text('12:00'),
            ],
          ),
        ),
      ),
    );
    expect(bones.where((b) => b.type == BoneType.text), hasLength(2));
  });

  testWidgets('B13 reduced motion shows no frozen highlight', (tester) async {
    final key = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: RepaintBoundary(
          key: key,
          child: const Align(
            alignment: Alignment.topLeft,
            child: MirrorSkeleton(
              isLoading: true,
              shimmerColor: Color(0xFF202020),
              child: SizedBox(
                width: 400,
                height: 100,
                child: ColoredBox(color: Colors.white),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 16));
    expect(
      await _pixel(tester, key, 10, 50),
      await _pixel(tester, key, 300, 50),
    );
  });

  testWidgets('B14 keyboard frames do not touch the skeleton', (tester) async {
    var rebuilt = 0;
    debugOnRebuildDirtyWidget = (e, _) {
      if (e.widget is MirrorSkeleton) rebuilt++;
    };
    const skeleton = MirrorSkeleton(
      isLoading: true,
      child: SizedBox(width: 50, height: 50),
    );
    Widget app(double inset) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(viewInsets: EdgeInsets.only(bottom: inset)),
        child: skeleton,
      ),
    );
    await tester.pumpWidget(app(0));
    rebuilt = 0;
    await tester.pumpWidget(app(100));
    await tester.pumpWidget(app(200));
    debugOnRebuildDirtyWidget = null;
    expect(rebuilt, 0);
  });
}
