// Repro: after the key window closes, Flutter makes a hidden window key.
// See README.md for the steps.

// ignore_for_file: invalid_use_of_internal_member, implementation_imports

import 'package:flutter/src/widgets/_window.dart';
import 'package:flutter/widgets.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runWidget(const ReproApp());
}

class ReproApp extends StatefulWidget {
  const ReproApp({super.key});

  @override
  State<ReproApp> createState() => _ReproAppState();
}

class _ReproAppState extends State<ReproApp> {
  final WindowController main = WindowController(size: const Size(700, 500), title: 'A');

  @override
  Widget build(BuildContext context) => WindowManager(
    initialWindows: [WindowEntry(controller: main, builder: (context) => const MainContent())],
  );
}

class _Delegate with WindowControllerDelegate {
  _Delegate(this.onDestroyed);

  final VoidCallback onDestroyed;

  @override
  void onWindowDestroyed() {
    onDestroyed();
    super.onWindowDestroyed();
  }
}

/// Window A: opens B and C.
class MainContent extends StatelessWidget {
  const MainContent({super.key});

  void _open(BuildContext context, String title) {
    final WindowRegistry registry = WindowRegistry.of(context);
    late final WindowEntry entry;
    final WindowController controller = WindowController(
      size: const Size(420, 300),
      title: title,
      delegate: _Delegate(() => registry.unregister(entry)),
    );
    entry = WindowEntry(controller: controller, builder: (context) => Pane(title: title));
    registry.register(entry);
  }

  @override
  Widget build(BuildContext context) => Pane(
    title: 'A',
    children: [
      _Button(label: 'Open B', onTap: () => _open(context, 'B')),
      _Button(label: 'Open C', onTap: () => _open(context, 'C')),
    ],
  );
}

/// A window's content: its title and a focusable box that shows whether it has Dart focus.
class Pane extends StatelessWidget {
  const Pane({super.key, required this.title, this.children = const []});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.ltr,
    child: DefaultTextStyle(
      style: const TextStyle(fontSize: 18, color: Color(0xFF000000)),
      child: ColoredBox(
        color: const Color(0xFFF2F2F2),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              Text('Window $title', style: const TextStyle(fontSize: 32)),
              Focus(
                autofocus: true,
                child: Builder(
                  builder: (context) => Text(
                    Focus.of(context).hasPrimaryFocus ? 'Dart focus: here' : 'Dart focus: elsewhere',
                  ),
                ),
              ),
              ...children,
            ],
          ),
        ),
      ),
    ),
  );
}

class _Button extends StatelessWidget {
  const _Button({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: ColoredBox(
      color: const Color(0xFF3366CC),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Text(label, style: const TextStyle(color: Color(0xFFFFFFFF))),
      ),
    ),
  );
}
