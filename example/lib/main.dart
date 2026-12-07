import 'package:material_ui/material_ui.dart';
import 'package:mirror_skeleton/mirror_skeleton.dart';
import 'pages/home_page.dart';

void main() => runApp(const MirrorSkeletonExampleApp());

class MirrorSkeletonExampleApp extends StatelessWidget {
  const MirrorSkeletonExampleApp({super.key});

  static const _seed = Color(0xFF6750A4);

  @override
  Widget build(BuildContext context) {
    // One place for the look of every skeleton in the app.
    return MirrorSkeletonTheme(
      minimumVisible: const Duration(milliseconds: 400),
      child: MaterialApp(
        title: 'MirrorSkeleton Examples',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(colorSchemeSeed: _seed),
        darkTheme: ThemeData(
          colorSchemeSeed: _seed,
          brightness: Brightness.dark,
        ),
        home: const HomePage(),
      ),
    );
  }
}
