typedef VoidCallback = void Function();

class BuildContext {}

abstract class Widget {
  const Widget();
}

abstract class StatelessWidget extends Widget {
  const StatelessWidget();

  Widget build(BuildContext context);
}

abstract class StatefulWidget extends Widget {
  const StatefulWidget();

  State createState();
}

abstract class State<T extends StatefulWidget> {
  late T widget;

  Widget build(BuildContext context);
}

class ThemeData {
  const ThemeData({this.spacing = 0});

  final double spacing;
}

class Theme {
  static ThemeData of(BuildContext context) => const ThemeData();

  static ThemeData? maybeOf(BuildContext context) => null;
}

class Text extends Widget {
  const Text(this.data);

  final String data;
}

class EdgeInsets {
  const EdgeInsets.all(this.value);

  final double value;
}

class Padding extends Widget {
  const Padding({required this.padding, this.child});

  final EdgeInsets padding;
  final Widget? child;
}

class Column extends Widget {
  const Column({this.children = const []});

  final List<Widget> children;
}

class GestureDetector extends Widget {
  const GestureDetector({this.onTap, this.child});

  final VoidCallback? onTap;
  final Widget? child;
}
