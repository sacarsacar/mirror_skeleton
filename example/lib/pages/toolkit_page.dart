import 'package:material_ui/material_ui.dart';
import 'package:mirror_skeleton/mirror_skeleton.dart';

/// The widgets that change how a part of the tree is shown, inside a
/// [SliverMirrorSkeleton]: the page scrolls while it loads.
class ToolkitPage extends StatefulWidget {
  const ToolkitPage({super.key});

  @override
  State<ToolkitPage> createState() => _ToolkitPageState();
}

class _ToolkitPageState extends State<ToolkitPage> {
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    await Future<void>.delayed(const Duration(seconds: 2));
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          const SliverAppBar(pinned: true, title: Text('Toolkit')),
          SliverMirrorSkeleton(
            isLoading: _loading,
            sliver: SliverPadding(
              padding: const EdgeInsets.all(16),
              sliver: SliverList.list(
                children: [
                  _Cover(colors: colors),
                  const SizedBox(height: 24),
                  SkeletonIgnore(
                    child: Text(
                      'SkeletonIgnore: this line is always visible',
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text('SkeletonOmit: no chart for this grid'),
                  const SizedBox(height: 8),
                  SkeletonOmit(
                    child: CustomPaint(
                      size: const Size(double.infinity, 72),
                      painter: _GridPainter(colors.outlineVariant),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text('SkeletonUnite: one bone for the whole map'),
                  const SizedBox(height: 8),
                  SkeletonUnite(
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      height: 96,
                      decoration: BoxDecoration(
                        color: colors.tertiaryContainer,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          Icon(Icons.place),
                          Icon(Icons.directions_walk),
                          Icon(Icons.flag),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text('SkeletonBox: stands in until there is data'),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 56,
                    child: _loading
                        ? const Row(
                            children: [
                              SkeletonBox.circle(size: 56),
                              SizedBox(width: 12),
                              Expanded(child: SkeletonBox(height: 40)),
                            ],
                          )
                        : const Row(
                            children: [
                              CircleAvatar(radius: 28, child: Text('A')),
                              SizedBox(width: 12),
                              Expanded(child: Text('Built from real data')),
                            ],
                          ),
                  ),
                  const SizedBox(height: 16),
                  const Text('MirrorSkeleton.fill: an image placeholder'),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: const SizedBox(
                      height: 96,
                      child: MirrorSkeleton.fill(),
                    ),
                  ),
                  const SizedBox(height: 80),
                ],
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Reload',
        onPressed: _load,
        child: const Icon(Icons.refresh),
      ),
    );
  }
}

/// Text over a cover: the cover turns into a backdrop, so the text shows.
class _Cover extends StatelessWidget {
  const _Cover({required this.colors});

  final ColorScheme colors;

  @override
  Widget build(BuildContext context) {
    final onCover = TextStyle(color: colors.onPrimary);
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: SizedBox(
        height: 160,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: colors.primary),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'A title on a cover',
                    style: Theme.of(
                      context,
                    ).textTheme.titleLarge?.merge(onCover),
                  ),
                  Text(BoneMock.words(6), style: onCover),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GridPainter extends CustomPainter {
  const _GridPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (var x = 0.0; x <= size.width; x += 18) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (var y = 0.0; y <= size.height; y += 18) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(_GridPainter oldDelegate) => oldDelegate.color != color;
}
