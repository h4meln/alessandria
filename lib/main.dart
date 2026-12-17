import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

part 'session.dart';
part 'design.dart';
part 'library.dart';
part 'organize.dart';
part 'settings.dart';
part 'reader.dart';
part 'audio.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  PaintingBinding.instance.imageCache.maximumSizeBytes = 12 << 20;
  LicenseRegistry.addLicense(() async* {
    for (final font in ['DM Sans', 'Instrument Serif']) {
      yield LicenseEntryWithLineBreaks(
        [font],
        await rootBundle.loadString(
          'assets/fonts/' + font.replaceAll(' ', '') + '-OFL.txt',
        ),
      );
    }
  });
  runApp(Alessandria(session: Session()));
}

class Alessandria extends StatefulWidget {
  const Alessandria({super.key, required this.session, this.canvas});
  final Session session;
  final Widget? canvas;
  @override
  State<Alessandria> createState() => _AppState();
}

class _AppState extends State<Alessandria> {
  Session get s => widget.session;
  final nav = GlobalKey<NavigatorState>();
  final messages = GlobalKey<ScaffoldMessengerState>();
  late final Widget canvas;
  bool? fullscreen;
  (String, String)? paletteKey;
  late ThemeData light, dark;

  @override
  void initState() {
    super.initState();
    canvas =
        widget.canvas ??
        AndroidView(
          viewType: 'alessandria/page',
          gestureRecognizers: {
            Factory<EagerGestureRecognizer>(() => EagerGestureRecognizer()),
          },
        );
    s.onPrompt = handle;
    s.addListener(updateBars);
    updateBars();
  }

  void updateBars() {
    final hide =
        s.reading && s.reader['kind'] != 'audio' && !s.reader.flag('chrome');
    if (hide == fullscreen || widget.canvas != null) return;
    fullscreen = hide;
    SystemChrome.setEnabledSystemUIMode(
      hide ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
    );
  }

  Future<void> handle(String name, Data data) async {
    final ctx = nav.currentState?.overlay?.context;
    if (ctx == null) return;
    switch (name) {
      case 'notice':
        final text = data.str('value');
        final messenger = messages.currentState;
        messenger?.clearSnackBars();
        if (text.isNotEmpty)
          messenger?.showSnackBar(
            SnackBar(
              content: Text(text),
              duration: Duration(
                milliseconds: data.integer('duration', 4500).clamp(1500, 12000),
              ),
            ),
          );
      case 'confirm':
        final ok = await confirm(
          ctx,
          data.str('title'),
          data.str('message'),
          data.str('action'),
        );
        s.send('confirm', id: data.str('key'), value: ok);
      case 'note':
        await sheet(
          ctx,
          'Book note',
          (_) => [
            SelectableText(
              data.str('value'),
              style: const TextStyle(fontSize: 19, height: 1.55),
            ),
          ],
        );
      case 'edit':
        final text = await showDialog<String>(
          context: ctx,
          builder: (c) => EditTextDialog(data.str('value')),
        );
        s.send('edit', value: text);
    }
  }

  @override
  void dispose() {
    s.removeListener(updateBars);
    s.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: s,
    builder: (_, _) {
      final mode = s.prefs.str('brightness', 'System');
      final key = (s.prefs.str('palette', 'Salvia'), mode);
      if (key != paletteKey) {
        paletteKey = key;
        light = themeFor(s.prefs, false);
        dark = themeFor(s.prefs, true);
      }
      return MaterialApp(
        title: 'Alessandria',
        debugShowCheckedModeBanner: false,
        navigatorKey: nav,
        scaffoldMessengerKey: messages,
        theme: light,
        darkTheme: dark,
        themeMode: mode == 'System'
            ? ThemeMode.system
            : mode == 'Light'
            ? ThemeMode.light
            : ThemeMode.dark,
        home: PopScope(
          canPop: !s.reading,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && s.reading) s.send('close');
          },
          child: Scaffold(
            resizeToAvoidBottomInset: false,
            body: Stack(
              fit: StackFit.expand,
              children: [
                ExcludeSemantics(
                  excluding: !s.reading || s.reader['kind'] == 'audio',
                  child: canvas,
                ),
                if (!s.ready)
                  const ColoredBox(
                    color: Color(0xff244d40),
                    child: Center(
                      child: CircularProgressIndicator(color: Colors.white),
                    ),
                  )
                else if (!s.reading)
                  LibraryScreen(s)
                else if (s.reader['kind'] == 'audio')
                  AudioScreen(s)
                else
                  ReaderOverlay(s),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class EditTextDialog extends StatefulWidget {
  const EditTextDialog(this.text, {super.key});
  final String text;
  @override
  State<EditTextDialog> createState() => _EditTextState();
}

class _EditTextState extends State<EditTextDialog> {
  late final text = TextEditingController(text: widget.text);
  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Edit text'),
    scrollable: true,
    content: TextField(
      controller: text,
      minLines: 4,
      maxLines: 12,
      autofocus: true,
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, text.text),
        child: const Text('Save'),
      ),
    ],
  );
}
