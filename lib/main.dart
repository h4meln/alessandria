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
import 'package:flutter/physics.dart' as physics;
import 'package:flutter/rendering.dart' show RenderProxyBox;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as path;
import 'package:pdfrx_engine/pdfrx_engine.dart' as pdf;

import 'documents.dart';
import 'narration.dart' hide Row;

part 'session.dart';
part 'design.dart';
part 'surfaces.dart';
part 'illustrations.dart';
part 'components.dart';
part 'book_model.dart';
part 'library.dart';
part 'library_menu.dart';
part 'organize.dart';
part 'settings.dart';
part 'listening_settings.dart';
part 'preferences.dart';
part 'personalization.dart';
part 'reader.dart';
part 'drawing.dart';
part 'reader_art.dart';
part 'reader_jumps.dart';
part 'reader_dock.dart';
part 'audio.dart';
part 'listening_player.dart';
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

class _AppState extends State<Alessandria> with WidgetsBindingObserver {
  Session get s => widget.session;
  final nav = GlobalKey<NavigatorState>();
  final messages = GlobalKey<ScaffoldMessengerState>();
  bool? fullscreen;
  bool keyboardOpen = false;
  Timer? restoreBars;
  Object? paletteKey;
  late ThemeData light, dark;

  @override
  void initState() {
    super.initState();
    s.onPrompt = handle;
    WidgetsBinding.instance.addObserver(this);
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

  void updateBars({bool force = false}) {
    final hide = immersive;
    if ((!force && hide == fullscreen) || widget.canvas != null) return;
    fullscreen = hide;
    if (s is NativeSession && Platform.isAndroid) {
      unawaited(s.channel.invokeMethod<void>('readerBars', {'reading': hide}));
    }
  }

  @override
  void didChangeMetrics() {
    if (widget.canvas != null || !Platform.isAndroid) return;
    final visible = View.of(context).viewInsets.bottom > 0;
    if (visible == keyboardOpen) return;
    keyboardOpen = visible;
    restoreBars?.cancel();
    // Android temporarily requires navigation while typing and for the
    // first second after dismissal. Leave swipe-revealed bars to Android.
    if (!visible) {
      restoreBars = Timer(
        const Duration(milliseconds: 1100),
        () => updateBars(force: true),
      );
    }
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
      case 'updateAvailable':
        final available = data.str('version');
        final open = await _updateAvailableDialog(ctx, available);
        if (open &&
            mounted &&
            ctx.mounted &&
            !s.updatesOpen &&
            s.update.value['available'] == available) {
          _updates(ctx, s);
        }
      case 'confirm':
        final ok = data['steps'] != null
            ? await _stopForUpdateDialog(ctx, data)
            : data['preview'] == null
            ? await confirm(
                ctx,
                data.str('title'),
                data.str('message'),
                data.str('action'),
              )
            : await showDialog<bool>(
                    context: ctx,
                    builder: (c) => AlertDialog(
                      title: Text(data.str('title')),
                      scrollable: true,
                      content: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(data.str('message')),
                          const SizedBox(height: 12),
                          Image.file(
                            File(data.str('preview')),
                            cacheWidth: 512,
                            height: 220,
                            fit: BoxFit.contain,
                            errorBuilder: (_, _, _) => const Text(
                              'This image could not be opened. Your current cover is unchanged.',
                            ),
                            frameBuilder: (ctx, image, frame, _) =>
                                frame == null
                                ? const LinearProgressIndicator()
                                : Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      image,
                                      const SizedBox(height: 16),
                                      FilledButton(
                                        onPressed: () => Navigator.pop(c, true),
                                        child: Text(data.str('action')),
                                      ),
                                    ],
                                  ),
                          ),
                        ],
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(c, false),
                          child: Text(
                            MaterialLocalizations.of(c).cancelButtonLabel,
                          ),
                        ),
                      ],
                    ),
                  ) ??
                  false;
        s.send('confirm', id: data.str('key'), value: ok);
      case 'note':
        await sheet(
          ctx,
          'Book note',
          (c) => [
            if (s.reader['page'] != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  '${tr(c, 'Page')} ${s.reader.integer('page') + 1}',
                  style: Theme.of(c).textTheme.labelLarge,
                ),
              ),
            SelectableText(
              data.str('value'),
              style: const TextStyle(fontSize: 19, height: 1.55),
            ),
          ],
        );
      case 'edit':
        final text = await Navigator.push<String>(
          ctx,
          MaterialPageRoute(
            builder: (c) => _Surface(
              s,
              _readerArea(s),
              (_) => EditTextDialog(
                data.str('value'),
                segment: data.flag('segment'),
                page: s.reader['page'] == null
                    ? null
                    : s.reader.integer('page') + 1,
              ),
            ),
          ),
        );
        s.send('edit', value: text);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    restoreBars?.cancel();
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
        s.prefs['radius'],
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
                  _Surface(
                    s,
                    _readerArea(s),
                    (_) => widget.canvas ?? BookView(s as NativeSession),
                  ),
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
  const EditTextDialog(this.text, {super.key, this.segment = false, this.page});
  final int? page;
  final bool segment;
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

  bool get dirty => text.text != widget.text;
  Future<void> cancel() async {
    if (!dirty ||
        await confirm(
          context,
          'Discard draft?',
          'Changes to this local text have not been saved.',
          'Discard',
        )) {
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope<String>(
    canPop: !dirty,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) cancel();
    },
    child: Scaffold(
      appBar: AppBar(
        title: Text(widget.segment ? 'Edit transcript' : 'Edit section'),
        leading: BackButton(onPressed: cancel),
        actions: [
          action(
            'Undo changes',
            Icons.undo,
            dirty ? () => setState(() => text.text = widget.text) : null,
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (MediaQuery.viewInsetsOf(context).bottom == 0 &&
                  MediaQuery.sizeOf(context).height > 520) ...[
                if (widget.text.trim().isNotEmpty)
                  Card.filled(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            [
                              _it(context, 'Originale', 'Original'),
                              if (!widget.segment && widget.page != null)
                                '${tr(context, 'Page')} ${widget.page}',
                            ].join(' · '),
                            style: Theme.of(context).textTheme.labelLarge,
                          ),
                          Text(
                            widget.text,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Text(
                    widget.segment ? 'Only this transcript segment changes.' : 'This edits the whole section in your local copy. Review highlights before saving.',
                  ),
                ),
              ],
              Expanded(
                child: TextField(
                  controller: text,
                  expands: true,
                  minLines: null,
                  maxLines: null,
                  autofocus: true,
                  textAlignVertical: TextAlignVertical.top,
                  style: const TextStyle(height: 1.55),
                  decoration: InputDecoration(
                    labelText: widget.segment
                        ? 'Transcript segment'
                        : 'Section text',
                    alignLabelWithHint: true,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(height: 8),
              OverflowBar(
                alignment: MainAxisAlignment.end,
                spacing: 10,
                children: [
                  TextButton(onPressed: cancel, child: const Text('Cancel')),
                  FilledButton.icon(
                    onPressed: dirty
                        ? () => Navigator.pop(context, text.text)
                        : null,
                    icon: const Icon(Icons.check),
                    label: const Text('Save'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
