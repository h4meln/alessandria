import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:io';
import 'dart:ui' as ui;
import 'dart:isolate';
import 'dart:typed_data' show BytesBuilder;

import 'package:flutter/foundation.dart';
import 'package:archive/archive_io.dart' show OutputFileStream;
import 'package:koni_archive_core/io.dart' as arc;
import 'package:koni_rar/koni_rar.dart' show RarFormat;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as path;
import 'package:pdfrx_engine/pdfrx_engine.dart' as pdf;

import 'documents.dart';
import 'narration.dart' hide Row;

part 'session.dart';
part 'design.dart';
part 'book_model.dart';
part 'library.dart';
part 'organize.dart';
part 'settings.dart';
part 'preferences.dart';
part 'reader.dart';
part 'audio.dart';
part 'native_session.dart';
part 'catalog.dart';
part 'book_view.dart';
part 'speech.dart';
part 'repairs.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  PaintingBinding.instance.imageCache.maximumSizeBytes = 6 << 20;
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
  runApp(Alessandria(session: NativeSession()));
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
  bool? fullscreen;
  Object? paletteKey;
  late ThemeData light, dark;

  @override
  void initState() {
    super.initState();
    s.onPrompt = handle;
    s.addListener(updateBars);
    updateBars();
    if (s is NativeSession)
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) (s as NativeSession).start();
      });
  }

  // The reader controls are overlays. Changing the system bar insets when
  // toggling them would repaginate the book and move the selected word.
  bool get immersive => s.reading && s.reader['kind'] != 'audio';

  void updateBars() {
    final hide = immersive;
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
              content: Text(tr(ctx, text)),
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
      final key = (
        s.prefs.str('palette', 'Salvia'),
        mode,
        s.prefs['custom'],
        s.prefs['bookFont'],
        s.prefs['systemPalette'],
        s.prefs['contrast'],
        s.prefs['compact'],
      );
      if (key != paletteKey) {
        paletteKey = key;
        light = themeFor(s.prefs, false);
        dark = themeFor(s.prefs, true);
      }
      return MaterialApp(
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: _languages.keys.map(_locale),
        locale: _languages.containsKey(s.prefs['locale'])
            ? _locale(s.prefs.str('locale'))
            : null,
        title: 'Alessandria',
        debugShowCheckedModeBanner: false,
        navigatorKey: nav,
        scaffoldMessengerKey: messages,
        builder: (context, child) =>
            _SystemBars(immersive: immersive, child: child!),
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
                if (s.reading && s.reader['kind'] != 'audio')
                  widget.canvas ?? BookView(s as NativeSession),
                if (!s.ready &&
                    s is NativeSession &&
                    (s as NativeSession).startupError != null)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text((s as NativeSession).startupError!),
                          FilledButton(
                            onPressed: (s as NativeSession).start,
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (!s.ready)
                  const ColoredBox(
                    color: Color(0xff244d40),
                    child: Center(child: LoadingIndicator(color: Colors.white)),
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
