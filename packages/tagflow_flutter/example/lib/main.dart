import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:tagflow_example/screens/html.dart';
import 'package:tagflow_example/screens/playground.dart';
import 'package:tagflow_example/screens/reader.dart';
import 'package:tagflow_example/screens/stream.dart';
import 'package:tagflow_example/ui.dart';
import 'package:tagflow_flutter/tagflow_flutter.dart';

void main() => runApp(const TagflowExample());

/// The example app: a widgets-only shell around four screens.
class TagflowExample extends StatelessWidget {
  const TagflowExample({super.key});

  @override
  Widget build(BuildContext context) => WidgetsApp(
    title: 'tagflow',
    color: const Color(0xFF0969DA),
    debugShowCheckedModeBanner: false,
    // WidgetsApp needs a route builder for a home; this one has no
    // transitions, since the app switches screens itself.
    pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
      settings: settings,
      pageBuilder: (context, _, _) => builder(context),
    ),
    home: Builder(
      builder: (context) => TagflowScope(
        // Follow the platform: rebuilds when the system switches modes.
        theme: TagflowTheme.from(
          palette: MediaQuery.platformBrightnessOf(context) == Brightness.dark
              ? TagflowPalette.dark
              : TagflowPalette.light,
        ),
        child: const _Shell(),
      ),
    ),
  );
}

enum _Tab { playground, stream, html, reader }

class _Shell extends StatefulWidget {
  const _Shell();

  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  _Tab _tab = _Tab.playground;
  String? _notice;
  Timer? _noticeTimer;

  @override
  void dispose() {
    _noticeTimer?.cancel();
    super.dispose();
  }

  // A real app opens the link, for example with url_launcher.
  void _open(Uri url) => _notify('Open $url');

  void _notify(String message) {
    _noticeTimer?.cancel();
    setState(() => _notice = message);
    _noticeTimer = Timer(
      const Duration(seconds: 3),
      () => setState(() => _notice = null),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final screen = switch (_tab) {
      _Tab.playground => PlaygroundScreen(onLink: _open),
      _Tab.stream => StreamScreen(onLink: _open),
      _Tab.html => HtmlScreen(onLink: _open),
      _Tab.reader => ReaderScreen(onLink: _open, onNotice: _notify),
    };
    return ColoredBox(
      color: palette.page,
      child: DefaultTextStyle(
        style: TextStyle(color: palette.ink, fontSize: 16, height: 1.4),
        child: SafeArea(
          child: Stack(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Header(
                    tab: _tab,
                    onTab: (tab) => setState(() => _tab = tab),
                  ),
                  Expanded(
                    child: KeyedSubtree(key: ValueKey(_tab), child: screen),
                  ),
                ],
              ),
              if (_notice case final notice?)
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 16,
                  child: Center(child: _Toast(notice)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.tab, required this.onTab});

  final _Tab tab;
  final ValueChanged<_Tab> onTab;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 16,
        runSpacing: 12,
        children: [
          Semantics(
            header: true,
            child: Text.rich(
              TextSpan(
                children: [
                  const TextSpan(
                    text: 'tagflow',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  TextSpan(
                    text: '  widgets only',
                    style: TextStyle(fontSize: 13, color: palette.muted),
                  ),
                ],
              ),
              style: const TextStyle(fontSize: 20),
            ),
          ),
          Segmented<_Tab>(
            options: const {
              _Tab.playground: 'Playground',
              _Tab.stream: 'Stream',
              _Tab.html: 'HTML',
              _Tab.reader: 'Reader',
            },
            selected: tab,
            onChanged: onTab,
          ),
        ],
      ),
    );
  }
}

class _Toast extends StatelessWidget {
  const _Toast(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Semantics(
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: palette.ink,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Text(
            message,
            style: TextStyle(color: palette.page, fontSize: 14),
          ),
        ),
      ),
    );
  }
}
