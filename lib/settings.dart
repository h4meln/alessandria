part of 'main.dart';

Widget toggle(Session s, String key, String title, {String? info}) =>
    SwitchListTile(
      title: Text(title),
      subtitle: info == null ? null : Text(info),
      value: s.prefs.flag(key),
      onChanged: (v) => s.setPref(key, v),
    );
void settings(BuildContext context, Session s) => _page(
  context,
  s,
  'Settings',
  (c) => [
    _cluster(s, [
      _row(
        c,
        s,
        Icons.palette_outlined,
        'Customize',
        () => customize(c, s),
        primary: true,
        info:
            _paletteName(c, s) +
            ' · ' +
            tr(c, s.prefs.str('brightness', 'System')),
      ),
    ], pill: true),
    _cluster(s, [
      _row(
        c,
        s,
        Icons.language,
        'Language',
        () => languages(c, s),
        info: _languages[s.prefs['locale']]?.$1 ?? 'System language',
      ),
      _row(c, s, Icons.data_usage, 'Data and storage', () => _data(c, s)),
      _row(
        c,
        s,
        Icons.system_update_rounded,
        'Updates',
        () => _updates(c, s),
        info: 'Alessandria ' + s.update.value.str('version'),
      ),
    ]),
    _cluster(s, [
      _switch(c, s, Icons.history, 'resume', 'Open last book at launch'),
      _switch(
        c,
        s,
        Icons.light_mode_outlined,
        'whitePage',
        'White reading pages',
      ),
      _switch(c, s, Icons.nightlight_outlined, 'night', 'Warm night colors'),
      _switch(c, s, Icons.menu_book, 'rtl', 'Read manga right to left'),
      _switch(c, s, Icons.draw_outlined, 'stylus', 'Draw with stylus only'),
    ]),
    _cluster(s, [
      _row(
        c,
        s,
        Icons.folder_copy_outlined,
        'Folders and tags',
        () => organize(c, s),
      ),
      _row(c, s, Icons.info_outline, 'About', () => _about(c, s)),
      _row(c, s, Icons.forum_outlined, 'Contact', () => _contact(c, s)),
    ]),
  ],
);
Widget _link(
  BuildContext c,
  Session s,
  IconData icon,
  String name,
  String link, {
  String? info,
}) => _row(
  c,
  s,
  icon,
  name,
  () => s.send('external', value: sourcesUrl + link),
  info: info,
  end: Icon(Icons.open_in_new, color: colors(c).primary),
);
Widget _appArt() => ClipOval(
  child: Image.asset(
    'android/app/src/main/res/drawable-nodpi/launcher_art.png',
    width: 46,
    height: 46,
    cacheWidth: 144,
    fit: BoxFit.cover,
  ),
);
void _about(BuildContext context, Session s) => _page(
  context,
  s,
  'About',
  (c) => [
    _cluster(s, [
      _row(
        c,
        s,
        Icons.auto_stories,
        'Alessandria',
        null,
        primary: true,
        badge: _appArt(),
      ),
    ], pill: true),
    _cluster(s, [
      _row(
        c,
        s,
        Icons.settings,
        'Build type',
        null,
        info: kReleaseMode
            ? 'RELEASE'
            : kProfileMode
            ? 'PROFILE'
            : 'DEBUG',
      ),
      _row(
        c,
        s,
        Icons.info_outline,
        'Version',
        () => _updates(c, s),
        info: s.update.value.str('version'),
      ),
    ]),
    _cluster(s, [
      _row(c, s, Icons.code, 'Developer', null, info: 'h4meln'),
      _row(
        c,
        s,
        Icons.article_outlined,
        'Open-source licenses',
        () => showLicensePage(
          context: c,
          applicationName: 'Alessandria',
          applicationIcon: _appArt(),
          applicationVersion: s.update.value.str('version'),
        ),
      ),
      _link(c, s, Icons.source_outlined, 'Source code', '', info: 'GitHub'),
    ]),
    _cluster(s, [
      _link(
        c,
        s,
        Icons.menu_book,
        'User guide',
        '/blob/codex/native-flutter-reader/docs/READER.md',
      ),
      _row(
        c,
        s,
        Icons.privacy_tip_outlined,
        'Privacy',
        () => sheet(
          c,
          tr(c, 'Privacy'),
          (ctx) => [
            Text(
              Localizations.localeOf(ctx).languageCode == 'it'
                  ? 'Libri, annotazioni e riconoscimento vocale restano sul dispositivo. I controlli degli aggiornamenti contattano GitHub. Puoi disattivarli in Impostazioni. I link esterni si aprono nel browser.'
                  : 'Books, annotations and speech recognition stay on this device. Update checks contact GitHub. You can turn them off in Settings. External links open in your browser.',
            ),
          ],
        ),
      ),
      _row(
        c,
        s,
        Icons.share_outlined,
        'Share',
        () => s.send('share', value: sourcesUrl),
      ),
    ]),
  ],
);
void _contact(BuildContext context, Session s) => _page(
  context,
  s,
  'Contact',
  (c) => [
    _cluster(s, [
      _link(
        c,
        s,
        Icons.lightbulb_outline,
        'Suggest a feature',
        '/issues/new?title=Feature%20request%20-%20',
        info: 'GitHub Issues',
      ),
      _link(
        c,
        s,
        Icons.bug_report_outlined,
        'Report a bug',
        '/issues/new?title=Bug%20-%20',
        info: 'GitHub Issues',
      ),
    ]),
    _cluster(s, [
      _link(
        c,
        s,
        Icons.forum_outlined,
        'Contact',
        '/issues',
        info: 'h4meln / alessandria',
      ),
    ]),
  ],
);
void _updates(BuildContext context, Session s) =>
    _page(context, s, 'Updates', (c) {
      final status = s.update.value;
      final busy = status.flag('busy');
      final downloading =
          busy && (status['stage'] == 'download' || status['stage'] == 'retry');
      return [
        _cluster(s, [
          _switch(
            c,
            s,
            Icons.update,
            'automaticUpdates',
            'Automatic updates',
            fallback: true,
            info: tr(c, 'Check on launch and install when Android allows it'),
          ),
          _switch(
            c,
            s,
            Icons.science_outlined,
            'prereleases',
            'Include prereleases',
            fallback: true,
          ),
        ]),
        _cluster(s, [
          _row(
            c,
            s,
            Icons.install_mobile,
            busy
                ? 'Updating Alessandria'
                : status.flag('paused')
                ? 'Resume update'
                : 'Check now',
            busy ? null : () => s.send('checkUpdate'),
            info: s.update.value.str(
              'message',
              'Alessandria ' + s.update.value.str('version'),
            ),
          ),
          if (s.update.value.flag('permission'))
            _row(
              c,
              s,
              Icons.verified_user_outlined,
              'Allow updates',
              () => s.send('updatePermission'),
            ),
        ]),
        if (busy) ...[
          LinearProgressIndicator(
            value: downloading ? status.number('progress') : null,
          ),
          const SizedBox(height: 12),
          if (downloading)
            Text(
              storageAmount(status.integer('bytes')) +
                  ' / ' +
                  storageAmount(status.integer('size')),
              textAlign: TextAlign.center,
              style: Theme.of(c).textTheme.labelLarge,
            ),
          if (status['stage'] != 'install')
            Center(
              child: TextButton.icon(
                icon: const Icon(Icons.pause_rounded),
                label: Text(tr(c, 'Pause update')),
                onPressed: status.flag('pausing')
                    ? null
                    : () => s.send('pauseUpdate'),
              ),
            ),
        ],
      ];
    });
Future<void> _alignmentOptions(BuildContext context, NativeSession s) async {
  final installed = await s.platform('getAlignmentPack') == true;
  if (!context.mounted) return;
  s.alignmentInstalled = installed;
  _page(context, s, 'Word synchronization', (c) {
    final active = s.alignmentInstalled && s.prefs.flag('compactAlignment');
    Future<void> changePack(bool install) async {
      if (s.alignmentBusy) return;
      if (!install &&
          !await s.confirmAction(
            tr(c, 'Remove alignment model?'),
            tr(
              c,
              'Your books, transcripts and corrections will stay on this device.',
            ),
            tr(c, 'Remove'),
          ))
        return;
      if (!c.mounted || s.alignmentBusy) return;
      final failure = tr(
        c,
        install
            ? 'Could not download and verify the model.'
            : 'Could not remove the model.',
      );
      s.alignmentBusy = true;
      s.announce();
      try {
        final ok = await s.platform(
          install ? 'installAlignmentPack' : 'removeAlignmentPack',
        );
        if (s.disposed) return;
        if (ok != true) throw StateError('Alignment pack unavailable');
        s.alignmentInstalled = install;
        s.setPref('compactAlignment', install);
      } catch (_) {
        if (!s.disposed) s.notice(failure);
      } finally {
        s.alignmentBusy = false;
        if (!s.disposed) s.announce();
      }
    }

    return [
      _cluster(s, [
        if (s.alignmentBusy)
          _row(
            c,
            s,
            Icons.graphic_eq,
            'Word synchronization',
            null,
            info: tr(
              c,
              s.alignmentInstalled
                  ? 'Removing model…'
                  : 'Downloading and verifying…',
            ),
            end: const LoadingIndicator.contained(),
          )
        else if (!s.alignmentInstalled)
          _row(
            c,
            s,
            Icons.download_outlined,
            'Download and enable',
            () => changePack(true),
            info: 'CavaAlign v1 · 16 MB · Hugging Face',
            primary: true,
          )
        else ...[
          _switch(
            c,
            s,
            Icons.graphic_eq,
            'compactAlignment',
            'Forced alignment',
            selected: active,
            info: 'Use the audio to time the printed words.',
          ),
          _row(
            c,
            s,
            Icons.delete_outline,
            'Remove alignment model',
            () => changePack(false),
            info: '16 MB',
          ),
        ],
      ]),
      if (active && s.prefs['autoSpeech'] == false)
        _cluster(s, [
          _switch(
            c,
            s,
            Icons.transcribe,
            'autoSpeech',
            'Automatic transcription',
            info: 'Enable transcription for new alignment work.',
          ),
        ]),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Text(
          tr(
            c,
            'Alignment runs on this device alongside transcription. It needs extra memory. Turn it off to use the original word timings.',
          ),
          style: Theme.of(c).textTheme.bodyMedium,
        ),
      ),
      const SizedBox(height: 16),
      _cluster(s, [
        _row(
          c,
          s,
          Icons.open_in_new,
          'CavaAlign v1',
          () => s.send(
            'external',
            value: 'https://huggingface.co/cava-reader/cavaalign-v1',
          ),
          info: 'Cava Reader · AGPL-3.0',
        ),
      ]),
    ];
  });
}

void _data(BuildContext context, Session s) =>
    _page(context, s, 'Data and storage', (c) {
      final p = s.prefs,
          depth = p.integer('depth', 3),
          selected = p.items('formats');
      return [
        if (s is NativeSession)
          _cluster(s, [
            _row(
              c,
              s,
              Icons.storage_outlined,
              'Storage on this device',
              () => storageSheet(c, s),
              info: 'Books, audio, models and saved positions',
            ),
            _row(
              c,
              s,
              Icons.file_copy_outlined,
              'Imports',
              () => _imports(c, s),
              info: 'Review local copies and linked titles',
            ),
            _row(c, s, Icons.mic_none, 'Checkpoints', () => _checkpoints(c, s)),
            _row(
              c,
              s,
              Icons.cleaning_services_outlined,
              'Clear temporary files',
              () => _clean(s),
            ),
          ]),
        _cluster(s, [
          _switch(
            c,
            s,
            Icons.copy_all_outlined,
            'copyFolderBooks',
            'Keep local copies of new folder books',
            info: 'Leave off to read from the original folder.',
          ),
          _switch(
            c,
            s,
            Icons.link,
            'linkFiles',
            'Link individual files',
            info: 'Read single files from their original location. Archives and image sets are copied.',
          ),
          _switch(
            c,
            s,
            Icons.transcribe,
            'autoSpeech',
            'Automatic transcription',
            fallback: true,
            info: 'Start or resume recognition with a linked audiobook.',
          ),
          if (s is NativeSession)
            _row(
              c,
              s,
              Icons.graphic_eq,
              'Word synchronization',
              () => _alignmentOptions(c, s),
              info: s.prefs.flag('compactAlignment')
                  ? 'Forced alignment'
                  : 'Standard timing',
            ),
          _row(
            c,
            s,
            Icons.folder_copy_outlined,
            'Folders and tags',
            () => organize(c, s),
          ),
        ]),
        ListTile(
          title: Text(tr(c, 'Nested ZIP depth')),
          trailing: Text('$depth'),
        ),
        Scrub(depth.toDouble(), 0, 8, 8, (v) => s.setPref('depth', v.round())),
        eyebrow(tr(c, 'Import formats')),
        for (final (label, icon, extensions) in const [
          (
            'Books',
            Icons.menu_book,
            ['epub', 'pdf', 'fb2', 'fb3', 'mobi', 'azw', 'azw3', 'kf8'],
          ),
          (
            'Documents',
            Icons.article_outlined,
            ['txt', 'md', 'html', 'htm', 'doc', 'docx', 'ppt', 'pptx', 'odt'],
          ),
          ('Audio', Icons.headphones, ['audio']),
          ('Comics and images', Icons.collections_outlined, ['manga']),
          ('Archives', Icons.folder_zip_outlined, ['archive']),
        ])
          if (extensions.any(
            (f) => s.library.items('formats').any((row) => row.first == f),
          ))
            Card.filled(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(icon, color: colors(c).primary),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            tr(c, label),
                            style: Theme.of(c).textTheme.titleMedium,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final f in extensions)
                          if (s.library
                              .items('formats')
                              .any((row) => row.first == f))
                            _choice(
                              label: Text(f.toUpperCase()),
                              selected: selected.contains(f),
                              onSelected: (on) {
                                final next = selected.toSet();
                                if (on) {
                                  next.add(f);
                                } else {
                                  next.remove(f);
                                }
                                s.setPref('formats', next.toList());
                              },
                            ),
                      ],
                    ),
                    if (extensions.length == 1)
                      Text(
                        (switch (extensions.first) {
                          'audio' => audioFormats,
                          'manga' => ['cbz', 'cbr', ...images],
                          _ => ['zip', 'rar'],
                        }).join(' · ').toUpperCase(),
                        style: Theme.of(c).textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
            ),
      ];
    });

Future<void> _clean(NativeSession s) async {
  if (s.importing || s.reading) {
    s.notice('Close the book and let imports finish first.');
    return;
  }
  if (!await s.confirmAction(
    'Clear temporary files?',
    'Remove unused reading copies from the cache. Saved books, annotations and transcriptions will stay in place.',
    'Clear',
  ))
    return;
  if (s.importing || s.reading) return;
  final bytes = await s.platform('cleanCache') as int;
  PaintingBinding.instance.imageCache.clear();
  s.notice('Freed ' + storageAmount(bytes));
}

void _checkpoints(BuildContext context, NativeSession s) {
  var report = s.platform('checkpoints');
  _page(
    context,
    s,
    'Checkpoints',
    (c) => [
      Text(
        tr(
          c,
          'Paused jobs can resume from their checkpoint. Removing a checkpoint restarts recognition from the beginning.',
        ),
      ),
      const SizedBox(height: 16),
      FutureBuilder<dynamic>(
        future: report,
        builder: (ctx, snap) {
          if (snap.hasError) return const Text('Storage details unavailable.');
          if (!snap.hasData) return const LinearProgressIndicator();
          final sizes = Map<String, int>.from(snap.data);
          if (sizes.isEmpty) return const Text('No saved checkpoints.');
          return _cluster(s, [
            for (final e in sizes.entries)
              _row(
                ctx,
                s,
                Icons.graphic_eq,
                s.byId[e.key]?.str('title') ?? e.key,
                null,
                info: storageAmount(e.value),
                end: s.speech.book?['id'] == e.key
                    ? action('Pause', Icons.pause, () async {
                        await s.speech.stop();
                        report = s.platform('checkpoints');
                        s.announce();
                      })
                    : action(
                        'Remove checkpoint',
                        Icons.delete_outline,
                        () async {
                          if (!await s.confirmAction(
                            'Remove checkpoint?',
                            'The next transcription of this title will start from the beginning. Your book, listening position and annotations will stay in place.',
                            'Remove',
                          ))
                            return;
                          if (s.speech.book?['id'] == e.key) return;
                          final b = s.byId[e.key];
                          if (await s.platform('removeCheckpoint', {
                                'id': e.key,
                              }) !=
                              true) {
                            s.notice('Checkpoint still in use.');
                            return;
                          }
                          if (b != null && !b.flag('transcriptComplete')) {
                            b['transcriptionPaused'] = true;
                            final record = await s.stateOf(b);
                            record.remove('continuousTranscript');
                            record.remove('through');
                            await s.store.record(b, record);
                            await s.store.save();
                          }
                          report = s.platform('checkpoints');
                          s.announce();
                        },
                      ),
              ),
          ]);
        },
      ),
    ],
  );
}

void activity(BuildContext context, Session s) => sheet(context, 'Activity', (
  c,
) {
  final history = s.recent;
  return [
    eyebrow('Background jobs'),
    ValueListenableBuilder(
      valueListenable: s.jobs,
      builder: (ctx, jobs, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (jobs.isEmpty)
            _cluster(s, [
              _row(
                ctx,
                s,
                Icons.done_all_rounded,
                'All caught up',
                null,
                info: 'Imports and transcriptions will appear here.',
              ),
            ]),
          if (jobs.isNotEmpty)
            _cluster(s, [
              for (final j in jobs)
                Material(
                  color: j.flag('active')
                      ? colors(ctx).secondaryContainer
                      : colors(ctx).surfaceContainer,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              backgroundColor: colors(ctx).surface,
                              foregroundColor: colors(ctx).primary,
                              child: Icon(
                                j.str('title').toLowerCase().contains('import')
                                    ? Icons.folder_copy_outlined
                                    : Icons.graphic_eq_rounded,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    j.str('title'),
                                    style: Theme.of(ctx)
                                        .textTheme
                                        .titleSmallEmphasized,
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    j.str('status'),
                                    style: Theme.of(ctx).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            if (j.flag('active'))
                              action(
                                'Stop job',
                                Icons.stop_circle_outlined,
                                j.flag('stopping')
                                    ? null
                                    : () => s.send('stopJob', id: j.str('id')),
                              )
                            else
                              action(
                                'Dismiss',
                                Icons.close,
                                () => s.send('dismiss', id: j.str('id')),
                              ),
                          ],
                        ),
                        if (j.flag('active'))
                          Padding(
                            padding: const EdgeInsets.fromLTRB(4, 12, 8, 4),
                            child: LinearProgressIndicator(
                              value: j['percent'] == null
                                  ? null
                                  : (j.number('percent') / 100).clamp(0, 1),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
            ]),
          if (jobs.any((j) => !j.flag('active')))
            TextButton(
              onPressed: () => s.send('clearJobs'),
              child: const Text('Clear job history'),
            ),
        ],
      ),
    ),
    eyebrow('Reading history'),
    if (history.isEmpty)
      _cluster(s, [
        _row(
          c,
          s,
          Icons.history,
          'No recent books',
          null,
          info: 'Books you open will appear here.',
        ),
      ]),
    if (history.isNotEmpty)
      group(c, [
        for (final b in history)
          bookTile(
            c,
            s,
            b,
            () {
              Navigator.pop(c);
              s.send('open', id: b.str('id'));
            },
            subtitle: b.str('position'),
            trailing: MenuAnchor(
              menuChildren: [
                for (final (op, label, icon) in const [
                  ('reset', 'Clear saved position', Icons.restart_alt),
                  ('hide', 'Hide from history', Icons.visibility_off_outlined),
                ])
                  MenuItemButton(
                    leadingIcon: Icon(icon),
                    onPressed: () => s.send(op, id: b.str('id')),
                    child: Text(label),
                  ),
              ],
              builder: (_, menu, _) => action(
                'History options',
                Icons.more_vert,
                () => menu.isOpen ? menu.close() : menu.open(),
              ),
            ),
          ),
      ]),
  ];
}, listen: s);

String storageAmount(int bytes) {
  if (bytes < 1024) return '$bytes B';
  final (double scale, String unit) = bytes >= 1 << 30
      ? (1073741824.0, 'GiB')
      : bytes >= 1 << 20
      ? (1048576.0, 'MiB')
      : (1024.0, 'KiB');
  final size = bytes / scale;
  return size.toStringAsFixed(size < 10 ? 2 : 1) + ' ' + unit;
}

const storageCategories = <String, String>{
  'imports': 'Imported books and audio',
  'records': 'Transcripts, annotations and edits',
  'speech': 'Recognition checkpoints and results',
  'models': 'Offline speech models',
  'catalog': 'Library index and covers',
  'legacy': 'Previous reader database and files',
  'transfer': 'Unfinished transfer',
  'cache': 'Temporary files and code cache',
  'other': 'Other private files',
};

void storageSheet(BuildContext context, NativeSession session) {
  final report = session.platform('storage');
  final links = session.books
      .where(
        (b) =>
            b['folderFile'] != null ||
            b['uri'] != null ||
            b.items('uris').isNotEmpty,
      )
      .length;
  sheet(
    context,
    'Storage on this device',
    (c) => [
      FutureBuilder<dynamic>(
        future: report,
        builder: (c, result) {
          if (result.hasError)
            return const Text('Storage details unavailable.');
          if (!result.hasData) return const LinearProgressIndicator();
          final counts = Map<String, int>.from(result.data);
          final total = storageCategories.keys.fold<int>(
            0,
            (n, k) => n + (counts[k] ?? 0),
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(storageAmount(total), style: displayType(c, 42)),
              Text('Private app files · $links linked titles'),
              const SizedBox(height: 12),
              group(c, [
                for (final item in storageCategories.entries)
                  if ((counts[item.key] ?? 0) > 0 ||
                      item.key == 'imports' ||
                      item.key == 'records')
                    ListTile(
                      title: Text(item.value),
                      trailing: Text(storageAmount(counts[item.key] ?? 0)),
                    ),
              ]),
              if (counts['incomplete'] == 1)
                const Text('Some files changed or could not be counted.'),
              const SizedBox(height: 12),
              const Text(
                'This total excludes the installed APK and original files in linked folders. Android may report a different size on disk.',
              ),
              if ((counts['legacy'] ?? 0) > 0)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text(
                    'The previous reader’s local files remain after transfer. Clearing app data also deletes the current library and annotations.',
                  ),
                ),
            ],
          );
        },
      ),
    ],
  );
}

bool _linkedSource(Data b) =>
    b['folderFile'] != null || b['uri'] != null || b.items('uris').isNotEmpty;
Future<List<(Data, int)>> _importSizes(NativeSession s) async {
  final list = <(Data, int)>[];
  for (final b in s.books.toList()) {
    int bytes = 0;
    if (!_linkedSource(b)) {
      for (int i = 0; i < math.max(1, b.integer('parts')); i++) {
        final file = s.store.file(b.str('id') + '.$i');
        if (await file.exists()) bytes += await file.length();
      }
    }
    list.add((b, bytes));
  }
  return list..sort((a, b) => b.$2.compareTo(a.$2));
}

void _imports(BuildContext context, NativeSession s) {
  var report = _importSizes(s);
  _page(
    context,
    s,
    'Imports',
    (c) => [
      Text(
        tr(
          c,
          'Choose a local copy to link its original file. Alessandria checks that both files match before removing its copy.',
        ),
      ),
      const SizedBox(height: 16),
      FutureBuilder<List<(Data, int)>>(
        future: report,
        builder: (ctx, snap) {
          if (snap.hasError) return const Text('Storage details unavailable.');
          if (!snap.hasData) return const LinearProgressIndicator();
          final rows = snap.data!;
          if (rows.isEmpty) return const Text('No imports.');
          return SizedBox(
            height: MediaQuery.sizeOf(c).height * .65,
            child: ListView.builder(
              primary: false,
              itemCount: rows.length,
              itemBuilder: (context, index) {
                final (b, bytes) = rows[index];
                final linked = _linkedSource(b);
                final canLink =
                    !linked &&
                    bytes > 0 &&
                    b.integer('parts', 1) == 1 &&
                    !b.flag('loose');
                return Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: ClipRRect(
                    borderRadius: _corners(
                      s.prefs.number('radius', 32),
                      index,
                      rows.length,
                    ),
                    child: _row(
                      c,
                      s,
                      linked ? Icons.link : Icons.description_outlined,
                      b.str('title'),
                      canLink
                          ? () async {
                              try {
                                if (await _linkOriginal(s, b, bytes)) {
                                  report = _importSizes(s);
                                  s.announce();
                                }
                              } catch (e) {
                                s.notice('Could not link the file. $e');
                              }
                            }
                          : null,
                      info: linked
                          ? 'Linked to original'
                          : storageAmount(bytes),
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    ],
  );
}

Future<bool> _linkOriginal(NativeSession s, Data b, int bytes) async {
  bool idle() =>
      s.byId[b['id']] == b &&
      !s.importing &&
      !s.reading &&
      b != s.sound &&
      b != s.speech.book;
  if (!idle()) {
    s.notice('Stop playback, transcription and imports first.');
    return false;
  }
  final item = (await s.pick('*/*')).firstOrNull;
  if (item == null || !idle()) return false;
  final name = b.str('id') + '.0';
  if (await s.platform('retainSource', {'id': name, 'src': item['uri']}) !=
      true) {
    s.notice('The files differ. Your local copy is unchanged.');
    return false;
  }
  if (!idle() ||
      !await s.confirmAction(
        'Use original file?',
        b.str('title') +
            ' matches ' +
            item.str('name') +
            '. Remove only the private copy (' +
            storageAmount(bytes) +
            ')? Keep the original in place to continue reading.',
        'Link and free space',
      ) ||
      !idle())
    return false;
  b['uri'] = item['uri'];
  try {
    await s.store.save();
  } catch (_) {
    b.remove('uri');
    rethrow;
  }
  // Persist the replacement and its Android permission before deleting
  // the redundant media file. Preserve the same record, cover and ID.
  await s.store.file(name).delete();
  return true;
}
