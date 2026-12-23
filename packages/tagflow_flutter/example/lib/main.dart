import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:tagflow_example/look.dart';
import 'package:tagflow_example/registry.dart';
import 'package:tagflow_example/screens/build.dart';
import 'package:tagflow_example/screens/html.dart';
import 'package:tagflow_example/screens/keys.dart';
import 'package:tagflow_example/screens/read.dart';
import 'package:tagflow_example/screens/stream.dart';
import 'package:tagflow_example/screens/write.dart';
import 'package:tagflow_example/ui.dart';
import 'package:tagflow_flutter/tagflow_flutter.dart';

void main() => runApp(const TagflowExample());

/// The example app: a widgets-only shell around six screens.
class TagflowExample extends StatefulWidget {
  const TagflowExample({super.key});

  @override
  State<TagflowExample> createState() => _TagflowExampleState();
}

class _TagflowExampleState extends State<TagflowExample> {
  Look _look = Look.plain;
  Brightness? _brightness; // Null follows the platform.

  @override
  Widget build(BuildContext context) => WidgetsApp(
    title: 'tagflow',
    color: const Color(0xFF0969DA),
    debugShowCheckedModeBanner: false,
    builder: (context, _) {
      final brightness =
          _brightness ?? MediaQuery.platformBrightnessOf(context);
      // One scope themes and extends every tagflow view in the app.
      return TagflowScope(
        theme: _look.theme(brightness),
        registry: appRegistry,
        child: PageColor(
          color: _look.page(brightness),
          // An overlay, for the text selection of the editor.
          child: Overlay.wrap(
            child: _Shell(
              look: _look,
              onLook: (look) => setState(() => _look = look),
              onBrightness: () => setState(
                () => _brightness = brightness == Brightness.dark
                    ? Brightness.light
                    : Brightness.dark,
              ),
            ),
          ),
        ),
      );
    },
  );
}

enum _Tab { write, stream, build, html, read, keys }

class _Shell extends StatefulWidget {
  const _Shell({
    required this.look,
    required this.onLook,
    required this.onBrightness,
  });

  final Look look;
  final ValueChanged<Look> onLook;
  final VoidCallback onBrightness;

  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  _Tab _tab = _Tab.write;
  String? _notice;
  Timer? _noticeTimer;

  @override
  void initState() {
    super.initState();
    // On the web the page has no focus until something asks for it, and it
    // then goes to the first tab. Get that over with, so that a screen can
    // have it later.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => FocusScope.of(context).nextFocus(),
    );
  }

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
    final colors = AppColors.of(context);
    final tabs = Tabs<_Tab>(
      options: const {
        _Tab.write: 'Write',
        _Tab.stream: 'Stream',
        _Tab.build: 'Build',
        _Tab.html: 'HTML',
        _Tab.read: 'Read',
        _Tab.keys: 'Keys',
      },
      selected: _tab,
      onChanged: (tab) => setState(() => _tab = tab),
    );
    final controls = Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 12,
      children: [
        Segmented<Look>(
          options: {for (final look in Look.values) look: look.label},
          fontOf: (look) => look.fontFamily,
          selected: widget.look,
          onChanged: widget.onLook,
        ),
        BrightnessButton(onTap: widget.onBrightness),
      ],
    );
    return ColoredBox(
      color: colors.page,
      child: DefaultTextStyle(
        style: TextStyle(
          fontFamily: 'Inter',
          color: colors.ink,
          fontSize: 14,
          height: 1.4,
        ),
        child: SafeArea(
          child: Stack(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (isWide(context))
                    Bar(
                      children: [
                        const _Name(),
                        Expanded(child: tabs),
                        controls,
                      ],
                    )
                  else ...[
                    Bar(
                      children: [
                        const _Name(),
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerEnd,
                            child: controls,
                          ),
                        ),
                      ],
                    ),
                    Bar(children: [Expanded(child: tabs)]),
                  ],
                  Container(height: 1, color: colors.line),
                  Expanded(
                    child: switch (_tab) {
                      _Tab.write => WriteScreen(onLink: _open),
                      _Tab.stream => StreamScreen(onLink: _open),
                      _Tab.build => BuildScreen(onLink: _open),
                      _Tab.html => HtmlScreen(onLink: _open),
                      _Tab.read => ReadScreen(onLink: _open),
                      _Tab.keys => KeysScreen(onLink: _open, onNotice: _notify),
                    },
                  ),
                ],
              ),
              if (_notice case final notice?)
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 24,
                  child: Center(child: Toast(notice)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Name extends StatelessWidget {
  const _Name();

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: const Text(
      'tagflow',
      style: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.4,
      ),
    ),
  );
}
