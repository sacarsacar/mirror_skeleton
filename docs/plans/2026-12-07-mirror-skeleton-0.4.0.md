# mirror_skeleton 0.4.0

**Goal:** every bug in Part 1 of `mirror_skeleton_brief.md` fixed, the Part 2 enhancements in, docs correct, and a
0.4.0 that is ready to publish. Publishing itself waits for Sakar.

## Context

- `lib/src/bone_detection.dart` walks the element tree (widget identity), then the render tree twice (a bottom-up
  content cache, then top-down detection). `bone_painting.dart` draws every bone twice (shape, then highlight).
- All 14 tests from the brief fail on 0.3.1; the existing 32 pass.
- Name matching also covered `RangeSlider` and `CupertinoSlider`, so B0 has to replace that coverage, not just drop it.
- The child is not painted while loading, so neither `markNeedsPaint` nor `markNeedsLayout` below a relayout boundary
  reaches the skeleton. B6 needs its own check.

## Decisions

| Topic | Decision |
| --- | --- |
| B15 | Depend on `material_ui` and `cupertino_ui` and check both families. Minimum becomes Flutter 3.44 / Dart 3.12. |
| B2 | Ask each render object for its clip (`describeApproximatePaintClip`) instead of special-casing viewports. |
| B8 | Ask `paintsChild`; `Visibility` does not report it, so use widget identity there. |
| B5 | Dim a solid bone when a later bone sits on it. A circle is only dimmed by text, so an online dot leaves an avatar alone. |
| B6 | Cheap fingerprint of the painted tree, compared after layout, after a widget update, and at most every 100 ms. |
| B11 + mixed corners | `Bone` stores a `BorderRadius`; a clip only rounds the corners a bone shares with it. |
| Shimmer | One shader per frame, in screen coordinates, driven by the frame timestamp, so all skeletons are in step. |

## Steps

- [x] Regression tests copied verbatim and failing
- [x] Detection rewrite: B0, B2, B5, B7, B8, B9, B10, B11, B12, B15
- [x] Render object and painting: B1, B3, B4, B6, B13, B14, the "not tested" list
- [x] Enhancements 1 to 13
- [x] Tests for everything the brief's tests do not cover
- [x] Example app on `material_ui`, dark theme, a page for the new widgets
- [x] README, CHANGELOG, example README
- [x] Verification below, then a PR

## Risks

- Apps on Flutter older than 3.44 stay on 0.3.1.
- Skeletons look different after the upgrade (B5, B11, B12, thinner text). Listed separately in the changelog.

## Verification

`dart format`, `flutter analyze`, `flutter test`, the example in an obfuscated release build next to debug, a minified
web build, every page in light and dark, `dart pub publish --dry-run`.
