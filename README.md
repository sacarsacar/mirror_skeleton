# 🦴 Mirror Skeleton

Shimmer skeletons for Flutter that come from your real UI. Wrap a widget tree in one line: `MirrorSkeleton` reads the laid-out tree and paints a matching bone for every text line, image, container, button and form control. **Nothing moves** when your data arrives.

[![Pub](https://img.shields.io/pub/v/mirror_skeleton.svg)](https://pub.dev/packages/mirror_skeleton)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![Dart](https://img.shields.io/badge/Dart-3.12%2B-blue)](https://dart.dev)
[![Flutter](https://img.shields.io/badge/Flutter-3.44%2B-blue)](https://flutter.dev)

```dart
MirrorSkeleton(
  isLoading: loading,
  child: YourPage(),
);
```

There is no second placeholder tree to maintain. Change your UI and the skeleton follows.

## 🎬 Demo

| | | |
|:---:|:---:|:---:|
| <img src="https://raw.githubusercontent.com/sacarsacar/mirror_skeleton/main/demo/example1.gif" width="240" alt="Demo 1"> | <img src="https://raw.githubusercontent.com/sacarsacar/mirror_skeleton/main/demo/example2.gif" width="240" alt="Demo 2"> | <img src="https://raw.githubusercontent.com/sacarsacar/mirror_skeleton/main/demo/example3.gif" width="240" alt="Demo 3"> |
| <img src="https://raw.githubusercontent.com/sacarsacar/mirror_skeleton/main/demo/example4.gif" width="240" alt="Demo 4"> | <img src="https://raw.githubusercontent.com/sacarsacar/mirror_skeleton/main/demo/example5.gif" width="240" alt="Demo 5"> | <img src="https://raw.githubusercontent.com/sacarsacar/mirror_skeleton/main/demo/example6.gif" width="240" alt="Demo 6"> |
| <img src="https://raw.githubusercontent.com/sacarsacar/mirror_skeleton/main/demo/example7.gif" width="240" alt="Demo 7"> | <img src="https://raw.githubusercontent.com/sacarsacar/mirror_skeleton/main/demo/example8.gif" width="240" alt="Demo 8"> | |

The recordings are from 0.3. Text bones are thinner since 0.4.

## 🚀 Quick start

```yaml
dependencies:
  mirror_skeleton: ^0.4.0
```

```dart
import 'package:mirror_skeleton/mirror_skeleton.dart';

MirrorSkeleton(
  isLoading: _user == null,
  child: ProfileBody(user: _user ?? User.placeholder()),
);
```

Give your widgets **placeholder data** while loading, so they have something to lay out. `BoneMock` has text of a realistic length:

```dart
User.placeholder() => User(name: BoneMock.name, bio: BoneMock.words(12));
```

It works with `package:material_ui` and with the older `package:flutter/material.dart`, also when both are in one app.

Upgrading from 0.3? Skeletons look a little different. See the [changelog](CHANGELOG.md).

## 🎨 One look for the whole app

Put a `MirrorSkeletonTheme` above your app. Every option of `MirrorSkeleton` can be set there, and each skeleton can still override it.

```dart
MirrorSkeletonTheme(
  style: MirrorSkeletonStyle.pulse,
  showAfter: const Duration(milliseconds: 200),
  minimumVisible: const Duration(milliseconds: 400),
  semanticsLabel: 'Wird geladen',
  child: MaterialApp(home: HomePage()),
);
```

The nearest theme applies as a whole. It isn't merged with the ones above it.

## 🧰 Change a part of the skeleton

| Widget | While loading |
| --- | --- |
| `SkeletonIgnore` | Shows the real content, and it stays tappable. For logos and brand banners. |
| `SkeletonOmit` | Draws nothing, but keeps the space. For decorative `CustomPaint`s and third-party spinners. |
| `SkeletonUnite` | Draws the whole subtree as one bone. For maps and other busy content. |
| `SkeletonBox`, `SkeletonBox.circle` | A plain shape, for content you can't build without its data. |

```dart
MirrorSkeleton(
  isLoading: loading,
  child: Column(
    children: [
      SkeletonIgnore(child: Image.asset('assets/logo.png')),
      SkeletonOmit(child: DottedBackground()),
      SkeletonUnite(
        borderRadius: BorderRadius.circular(16),
        child: MapPreview(),
      ),
      // PostTile counts a view when it is built, so don't build it yet.
      if (post == null)
        const SkeletonBox(height: 240)
      else
        PostTile(post: post),
    ],
  ),
);
```

### Image placeholders

`MirrorSkeleton.fill()` is a single bone that takes the space it is given. Screen readers don't hear about it.

```dart
Image.network(
  url,
  loadingBuilder: (_, child, progress) =>
      progress == null ? child : const MirrorSkeleton.fill(),
);
```

## 📜 Scroll views

A skeleton blocks touches, so by default a scroll view **inside** it can't scroll while loading. There are three ways around that.

**In a `CustomScrollView`, use the sliver version.** The page scrolls as usual:

```dart
CustomScrollView(
  slivers: [
    SliverToBoxAdapter(child: Image.asset('assets/hero.png')),
    SliverMirrorSkeleton(
      isLoading: loading,
      sliver: SliverList.builder(
        itemCount: articles.length,
        itemBuilder: (_, i) => ArticleTile(article: articles[i]),
      ),
    ),
  ],
);
```

It takes its look from the `MirrorSkeletonTheme`.

**Around a list, turn on `allowScrolling`.** Scrolling and pull to refresh work, and taps stay blocked:

```dart
RefreshIndicator(
  onRefresh: load,
  child: MirrorSkeleton(
    isLoading: loading,
    allowScrolling: true,
    child: ListView.builder(
      itemCount: articles.length,
      itemBuilder: (_, i) => ArticleTile(article: articles[i]),
    ),
  ),
);
```

Keep the `RefreshIndicator` outside, as here. Inside the skeleton its spinner would be hidden.

**Or put the scroll view outside** and the skeleton around its content:

```dart
SingleChildScrollView(
  child: MirrorSkeleton(isLoading: loading, child: ProfileBody()),
);
```

## 🎯 What is detected

| Widget | Bone |
| --- | --- |
| `Text`, `RichText` | One per line, as wide as the line |
| `Icon` | Rounded square |
| `Image` | Rounded rectangle |
| `Container`, `ColoredBox`, `DecoratedBox`, `Card`, `Material` | Its own shape, including circles, stadiums and mixed corners. With content on it, a dimmer backdrop. Transparent ones are left out. |
| `CircleAvatar` | Circle |
| Material buttons and chips, `FloatingActionButton` | One bone in the button's shape |
| `TextField`, `TextFormField`, `CupertinoTextField` | One bone for the whole field |
| `Switch`, `Slider`, `RangeSlider` | Track and thumb |
| `Checkbox`, `Radio` | Outline |
| `Divider` | Thin line |
| `CustomPaint` with nothing inside | A chart: circle if small and square, bars if wide, otherwise a block |
| Progress indicators | None. A spinner inside the skeleton is hidden while loading. |

Switches, sliders, checkboxes, radios and activity indicators are recognised in their Cupertino versions too.

It also follows what is really visible:

- **Clips.** List rows outside the viewport are dropped. A `ClipRRect` or a clipping `Card` rounds the corners its content shares with it.
- **Hidden content** has no bones: `Offstage`, `Visibility`, `IndexedStack`, zero opacity.
- **Text on a cover image** stays readable, because the cover becomes a backdrop.
- **Transforms.** Rotated and scaled content gets rotated and scaled bones.
- **Changes while loading.** If the content changes, so do the bones.

None of this depends on class names, so it works in obfuscated and minified builds.

## 📚 Options

All of these work on `MirrorSkeleton` and `MirrorSkeletonTheme`.

| Option | Default | |
| --- | --- | --- |
| `shimmerColor` | from the Material theme | Colour of the bones. Translucent colours work too. |
| `shimmerHighlightColor` | white | Colour of the moving highlight |
| `shimmerHighlightIntensity` | `0.35`, or `0.15` on dark bones | Strength of the highlight, 0 to 1 |
| `shimmerDuration` | 1500 ms | One sweep or pulse |
| `shimmerDirection` | reading direction | `leftToRight`, `rightToLeft`, `topToBottom`, `bottomToTop` |
| `style` | `shimmer` | See below |
| `adaptiveSpeed` | `true` | Slow the animation down while the app drops frames |
| `transitionDuration` | 250 ms | Crossfade to the content. `Duration.zero` turns it off. |
| `showAfter` | zero | Wait this long before showing bones, so a fast load never flashes a skeleton |
| `minimumVisible` | zero | Once bones are showing, keep them at least this long |
| `allowScrolling` | `false` | Let scroll views inside scroll |
| `textHeightFactor` | `0.7` | Height of text bones as a share of the line height |
| `semanticsLabel` | `'Loading'` | What screen readers announce. `null` is silent. |

| Style | Effect |
| --- | --- |
| `shimmer` | A highlight sweeps across the screen. All skeletons share one sweep. |
| `pulse` | Calm change of opacity in place (55% to 100%) |
| `fade` | A deeper pulse (20% to 100%) |
| `wave` | Bones brighten one after the other as a wave passes |

`MirrorSkeleton.fill` takes `borderRadius`, `shape` and `shimmerColor`. `SliverMirrorSkeleton` takes `isLoading`, `sliver` and `semanticsLabel`.

## ♿ Accessibility

- Placeholder data is hidden from screen readers. They hear "Loading" instead, once per skeleton.
- For a grid where every tile has its own skeleton, set `semanticsLabel: null` on the tiles so that it isn't announced 30 times.
- Translate the label once, in the `MirrorSkeletonTheme`.
- With reduced motion turned on, the bones stand still and the content appears without a fade.

## 💡 Tips

- Wrap the body of a screen, not the `Scaffold`, so that the app bar keeps working.
- Skeletons in hidden tabs pause by themselves.

| Problem | Solution |
| --- | --- |
| The skeleton is empty | The child needs a size. Give it placeholder data. |
| A background pattern shows up as a chart | Wrap it in `SkeletonOmit` |
| A third-party spinner shows up as a bone | Wrap it in `SkeletonOmit` |
| A custom render object has no bone | Wrap it in `SkeletonUnite` |
| The logo turns into a bone | Wrap it in `SkeletonIgnore` |
| The list doesn't scroll while loading | See [Scroll views](#-scroll-views) |

## ⚠️ Limitations

- Flutter 3.44 or newer, because of `material_ui`. Older apps can stay on 0.3.1.
- `SkeletonIgnore` content is visible and tappable while loading, but screen readers can't reach it until loading ends.
- Bones don't follow a `Transform` that animates while loading.

## 🎬 Example app

[`example/`](./example) has 15 screens, including a playground for the options and one for the widgets above.

```bash
cd example
flutter run
```

## 🤝 Contributing

Issues and pull requests are welcome on [GitHub](https://github.com/sacarsacar/mirror_skeleton). If `mirror_skeleton` saves you a Sunday afternoon, leave a ⭐.

MIT licensed, see [LICENSE](./LICENSE).
