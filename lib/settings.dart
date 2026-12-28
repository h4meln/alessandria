part of 'main.dart';

Widget toggle(Session s, String key, String title, {String? info}) => Builder(
  builder: (c) => SwitchListTile(
    title: Text(tr(c, title)),
    subtitle: info == null ? null : Text(tr(c, info)),
    value: s.prefs.flag(key),
    onChanged: (v) => s.setPref(key, v),
  ),
);
Future<Map<String, List<LicenseEntry>>> _packageLicenses() async {
  final byPackage = <String, List<LicenseEntry>>{};
  await for (final license in LicenseRegistry.licenses) {
    for (final name in license.packages) {
      (byPackage[name] ??= []).add(license);
    }
  }
  return byPackage;
}

void _licenses(BuildContext c) {
  final themes = InheritedTheme.capture(from: c, to: Navigator.of(c).context);
  final licenses = _packageLicenses();
  String term = '';
  Navigator.push(
    c,
    MaterialPageRoute<void>(
      builder: (_) => themes.wrap(
        Builder(
          builder: (context) => Scaffold(
            appBar: _pageBar(context, tr(context, 'Open-source licenses')),
            body: SafeArea(
              child: FutureBuilder(
                future: licenses,
                builder: (ctx, snap) {
                  if (snap.hasError)
                    return const Center(
                      child: Text('Could not load license information.'),
                    );
                  if (!snap.hasData)
                    return const Center(child: LoadingIndicator());
                  final all = snap.data!;
                  return StatefulBuilder(
                    builder: (c, set) {
                      final names =
                          all.keys
                              .where((v) => v.toLowerCase().contains(term))
                              .toList()
                            ..sort(
                              (a, b) =>
                                  a.toLowerCase().compareTo(b.toLowerCase()),
                            );
                      return Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(14),
                            child: SearchBar(
                              shape: const WidgetStatePropertyAll(
                                StadiumBorder(),
                              ),
                              hintText: tr(c, 'Find a package'),
                              leading: const Icon(Icons.search),
                              onChanged: (v) =>
                                  set(() => term = v.trim().toLowerCase()),
                            ),
                          ),
                          if (names.isEmpty)
                            Text(tr(c, 'No matching packages')),
                          Expanded(
                            child: ListView.builder(
                              itemCount: names.length,
                              itemBuilder: (context, index) {
                                final name = names[index], entries = all[name]!;
                                return tile(
                                  Icons.description_outlined,
                                  name,
                                  () => _licenseDetail(c, name, entries),
                                  info: entries.length == 1
                                      ? '1 license'
                                      : '${entries.length} licenses',
                                  end: const Icon(Icons.chevron_right),
                                );
                              },
                            ),
                          ),
                        ],
                      );
                    },
                  );
                },
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

void _licenseDetail(BuildContext c, String name, List<LicenseEntry> entries) {
  final themes = InheritedTheme.capture(from: c, to: Navigator.of(c).context);
  int current = 0;
  Navigator.push(
    c,
    MaterialPageRoute<void>(
      builder: (_) => themes.wrap(
        Builder(
          builder: (c) => Scaffold(
            appBar: _pageBar(c, name),
            body: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: StatefulBuilder(
                    builder: (c, set) => Column(
                      children: [
                        if (entries.length > 1)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              action(
                                'Previous license',
                                Icons.chevron_left,
                                current == 0
                                    ? null
                                    : () => set(() => current--),
                              ),
                              Text(
                                'License ${current + 1} of ${entries.length}',
                              ),
                              action(
                                'Next license',
                                Icons.chevron_right,
                                current + 1 == entries.length
                                    ? null
                                    : () => set(() => current++),
                              ),
                            ],
                          ),
                        Expanded(
                          child: SelectionArea(
                            child: ListView(
                              key: ValueKey(current),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 22,
                                vertical: 12,
                              ),
                              children: [
                                for (final p in entries[current].paragraphs)
                                  Padding(
                                    padding: EdgeInsetsDirectional.only(
                                      start: p.indent.clamp(0, 5) * 10.0,
                                      bottom: 14,
                                    ),
                                    child: Text(
                                      p.text,
                                      textAlign:
                                          p.indent ==
                                              LicenseParagraph.centeredIndent
                                          ? TextAlign.center
                                          : TextAlign.start,
                                      style: Theme.of(c).textTheme.bodyMedium
                                          ?.copyWith(height: 1.55),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

List<Widget> _settingsActions(BuildContext c, Session s) {
  final style = _Style(_Area.settings, s);
  final actions = <_Pin, VoidCallback>{
    _Pin.themes: () => themes(c, s),
    _Pin.storage: () => _data(c, s),
    _Pin.font: () => _font(c, s),
    _Pin.language: () => languages(c, s),
  };
  return [
    // Only explicitly pinned shortcuts occupy toolbar space. Appearance always
    // provides the full theme editor, including after a personalization reset.
    if (style.raw.items('pins').isNotEmpty)
      for (final pin in style.pins)
        IconButton(
          key: ValueKey('pin-settings-${pin.name}'),
          tooltip: tr(c, pin.label),
          onPressed: actions[pin],
          icon: Icon(pin.icon),
        ),
    const SizedBox(width: 8),
  ];
}

void settings(BuildContext context, Session s) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => ListenableBuilder(
      listenable: Listenable.merge([s, s.update]),
      builder: (_, __) => _Surface(
        s,
        _Area.settings,
        (c) =>
            Scaffold(body: _settingsScroll(c, s, () => Navigator.of(c).pop())),
      ),
    ),
  ),
);

Widget _settingsScroll(
  BuildContext c,
  Session s,
  VoidCallback back, {
  bool reserve = false,
}) {
  // Only a wide side margin can keep the floating menu clear of every
  // switch and preset. The height of the islands varies with the locale.
  const contentWidth = 620.0, menuSpace = 80.0;
  final reserveMenu =
      reserve && MediaQuery.sizeOf(c).width < contentWidth + 2 * menuSpace;
  final actions = _settingsActions(c, s);
  final cs = colors(c);
  return DecoratedBox(
    decoration: BoxDecoration(
      gradient: _plain(c)
          ? null
          : LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [cs.primaryContainer, cs.surface, cs.tertiaryContainer],
            ),
    ),
    child: SafeArea(
      top: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: contentWidth),
          child: Padding(
            padding: EdgeInsets.only(bottom: reserveMenu ? menuSpace : 0),
            child: CustomScrollView(
              key: const PageStorageKey('alessandria-settings'),
              slivers: [
                SliverAppBar(
                  systemOverlayStyle:
                      (cs.brightness == Brightness.light
                              ? SystemUiOverlayStyle.dark
                              : SystemUiOverlayStyle.light)
                          .copyWith(statusBarColor: Colors.transparent),
                  leading: BackButton(onPressed: back),
                  actions: actions,
                  backgroundColor: Colors.transparent,
                  scrolledUnderElevation: 0,
                  expandedHeight: 118,
                  pinned: true,
                  flexibleSpace: LayoutBuilder(
                    builder: (c, b) {
                      final open =
                          b.maxHeight > MediaQuery.paddingOf(c).top + 74;
                      return ColoredBox(
                        color: open ? Colors.transparent : cs.surface,
                        child: SafeArea(
                          bottom: false,
                          child: Align(
                            alignment: AlignmentDirectional.bottomStart,
                            child: Padding(
                              padding: EdgeInsetsDirectional.fromSTEB(
                                open ? 16 : 56,
                                0,
                                open ? 16 : 8.0 + 48 * (actions.length - 1),
                                open ? 8 : 12,
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  tr(c, 'Settings'),
                                  style: displayType(c, open ? 39 : 28),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 104),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(bottom: 20),
                          child: Text(
                            _it(
                              c,
                              'Personalizza Alessandria',
                              'Make Alessandria yours',
                            ),
                            style: Theme.of(c).textTheme.titleMedium
                                ?.copyWith(color: cs.onSurfaceVariant),
                          ),
                        ),
                        ..._settingsContent(c, s),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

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
    _feature(
      c,
      s,
      Row(
        children: [
          _appArt(),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Alessandria',
                  style: displayType(c, 31).copyWith(
                    color: _plain(c)
                        ? colors(c).onSurface
                        : colors(c).onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  [
                    s.update.value.str('version'),
                    kReleaseMode
                        ? 'Release'
                        : kProfileMode
                        ? 'Profile'
                        : 'Debug',
                    'h4meln',
                  ].where((v) => v.isNotEmpty).join(' · '),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
    const SizedBox(height: 10),
    _destinations(c, s, [
      (
        Icons.system_update_alt_outlined,
        'Check for updates',
        () => _updates(c, s),
        null,
      ),
      if (!_Style(_Area.about, s).pins.contains(_Pin.licenses))
        (_Pin.licenses.icon, 'Open-source licenses', () => _licenses(c), null),
      (
        Icons.source_outlined,
        'Source code',
        () => s.send('external', value: sourcesUrl),
        'GitHub',
      ),
    ]),
    _cluster(s, [
      _link(c, s, Icons.menu_book, 'User guide', '/blob/main/docs/READER.md'),
      if (!_Style(_Area.about, s).pins.contains(_Pin.contact))
        _row(c, s, _Pin.contact.icon, 'Contact', () => _contact(c, s)),
      if (_Style(_Area.about, s).raw.items('pins').isEmpty ||
          !_Style(_Area.about, s).pins.contains(_Pin.privacy))
        _row(c, s, _Pin.privacy.icon, 'Privacy', () => _privacy(c, s)),
      _row(
        c,
        s,
        Icons.share_outlined,
        'Share',
        () => _handoff(c, s, 'share'),
        info: 'GitHub · h4meln / alessandria',
      ),
    ]),
  ],
  area: _Area.about,
  footer: _Style(_Area.about, s).raw.items('pins').isEmpty
      ? null
      : (c) => _pinBar(c, _Style(_Area.about, s), {
          _Pin.privacy: () => _privacy(c, s),
          _Pin.licenses: () => _licenses(c),
          _Pin.contact: () => _contact(c, s),
        }),
);
void _privacy(BuildContext c, Session s) => sheet(
  c,
  'Privacy',
  (ctx) => [
    group(ctx, [
      tile(
        Icons.smartphone,
        tr(ctx, 'On this device'),
        null,
        info: tr(
          ctx,
          'Books, annotations and speech recognition stay on this device.',
        ),
      ),
      tile(
        Icons.download_outlined,
        tr(ctx, 'Optional connections'),
        () => _updates(ctx, s),
        info: tr(
          ctx,
          'Update checks contact GitHub. Whisper is included in the app.',
        ),
      ),
      tile(
        Icons.share_outlined,
        tr(ctx, 'Sharing'),
        null,
        info: tr(
          ctx,
          'External links open in your browser. You choose where to share the app link.',
        ),
      ),
    ]),
    TextButton(
      onPressed: () => _updates(ctx, s),
      child: Text(tr(ctx, 'Updates')),
    ),
  ],
);
void _contact(BuildContext context, Session s) => _page(
  context,
  s,
  'Contact',
  (c) => [
    _Island(_it(c, 'Segnalazioni pubbliche', 'Public GitHub issues'), [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Text(
          _it(
            c,
            'Prima di inviare uno screenshot su GitHub, nascondi i titoli privati e le notifiche.',
            'Hide private book titles and notifications before sharing a screenshot on GitHub.',
          ),
        ),
      ),
    ], role: 2),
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
  area: _Area.about,
);
Future<bool> _updateAvailableDialog(BuildContext c, String version) async =>
    await showDialog<bool>(
      context: c,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        icon: Center(child: _appArt()),
        title: Text(tr(ctx, 'Update available')),
        content: Text(
          tr(
            ctx,
            'Alessandria {version} is ready to download.',
          ).replaceAll('{version}', version),
          textAlign: TextAlign.center,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr(ctx, 'Later')),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.system_update_rounded),
            label: Text(tr(ctx, 'View updates')),
          ),
        ],
      ),
    ) ??
    false;

Future<bool> _stopForUpdateDialog(BuildContext c, Data prompt) async =>
    await showDialog<bool>(
      context: c,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        icon: const Icon(Icons.pause_circle_outline_rounded),
        title: Text(tr(ctx, prompt.str('title'))),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr(ctx, prompt.str('message'))),
            for (final step in prompt.items('steps').cast<String>())
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.check_rounded,
                      size: 20,
                      color: colors(ctx).primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text(tr(ctx, step))),
                  ],
                ),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(MaterialLocalizations.of(ctx).cancelButtonLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr(ctx, prompt.str('action'))),
          ),
        ],
      ),
    ) ??
    false;

Future<void> _updates(BuildContext context, Session s) async {
  if (s.updatesOpen) return;
  s.updatesOpen = true;
  try {
    await _page(
      context,
      s,
      'Updates',
      (c) => _updateContents(c, s),
      area: _Area.settings,
    );
  } finally {
    s.updatesOpen = false;
  }
}

List<Widget> _updateContents(BuildContext c, Session s) {
  final status = s.update.value;
  final busy = status.flag('busy');
  final paused = status.flag('paused');
  final progress = status.number('progress').clamp(0.0, 1.0);
  final transfer =
      (busy || paused) &&
      status.integer('size') > 0 &&
      (status['stage'] == 'download' || status['stage'] == 'retry');
  final available = status.str('available');
  final pending = available.isNotEmpty && !status.flag('submitted');
  final permission = status.flag('permission');
  final message = switch (status['stage']) {
    _ when status.flag('pausing') => 'Pausing update…',
    _ when paused => status.str('message'),
    'retry' => 'Reconnecting…',
    'verify' => 'Verifying download…',
    'install' => 'Preparing installation…',
    'download' => 'Downloading',
    _ when permission => 'Allow updates in Android to continue.',
    _ when pending && !busy => 'Update available',
    _ when status.str('message').startsWith('Up to date') => 'Up to date',
    _ when status.flag('submitted') => 'Sent to Android for installation.',
    _ => status.str('message', 'Installed version'),
  };
  final action = busy
      ? 'Pause update'
      : permission
      ? 'Allow updates'
      : paused
      ? 'Resume update'
      : pending
      ? 'Download and install'
      : 'Check now';
  return [
    _feature(
      c,
      s,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          Center(
            child: SizedBox.square(
              dimension: busy || transfer ? 96 : 56,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (transfer)
                    IgnorePointer(
                      child: _MaterialWave(
                        s,
                        progress,
                        paused ||
                            status.flag('pausing') ||
                            status['stage'] == 'retry',
                        circular: true,
                      ),
                    )
                  else if (busy)
                    CircularProgressIndicator(
                      strokeWidth: 5,
                      value: MediaQuery.disableAnimationsOf(c) ? 1 : null,
                    ),
                  Center(child: _appArt()),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Alessandria ${pending ? available : status.str('version')}',
            style: displayType(c, 29),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 5),
          Text(tr(c, message), textAlign: TextAlign.center),
          if (transfer)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '${(progress * 100).floor()}%  ·  ${storageAmount(status.integer('bytes'))} / ${storageAmount(status.integer('size'))}',
                textAlign: TextAlign.center,
                style: Theme.of(c).textTheme.labelLarge,
              ),
            )
          else if (pending && !busy && status.integer('size') > 0)
            Text(
              storageAmount(status.integer('size')),
              textAlign: TextAlign.center,
            ),
          if (!busy || !['install', 'saving'].contains(status['stage'])) ...[
            const SizedBox(height: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 52),
                shape: const StadiumBorder(),
              ),
              icon: Icon(
                busy
                    ? Icons.pause_rounded
                    : permission
                    ? Icons.verified_user_outlined
                    : paused
                    ? Icons.play_arrow_rounded
                    : pending
                    ? Icons.download_rounded
                    : Icons.refresh_rounded,
              ),
              label: Text(tr(c, action), textAlign: TextAlign.center),
              onPressed: status.flag('pausing')
                  ? null
                  : () => s.send(
                      busy
                          ? 'pauseUpdate'
                          : permission
                          ? 'updatePermission'
                          : 'checkUpdate',
                    ),
            ),
          ],
        ],
      ),
    ),
    const SizedBox(height: 16),
    _Island(_it(c, 'Preferenze di aggiornamento', 'Update preferences'), [
      _cluster(s, [
        _switch(
          c,
          s,
          Icons.update,
          'automaticUpdates',
          'Automatic updates',
          fallback: true,
          info: tr(c, 'Check at launch and when returning after an hour.'),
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
    ], role: 2),
  ];
}

Future<void> _alignmentOptions(BuildContext context, NativeSession s) async {
  final installed = await s.platform('getAlignmentPack') == true;
  if (!context.mounted) return;
  s.alignmentInstalled = installed;
  _page(context, s, 'Word synchronization', (c) {
    final active = s.alignmentInstalled && s.prefs.flag('compactAlignment');
    Future<void> removePack() async {
      if (s.alignmentBusy) return;
      if (!await s.confirmAction(
        tr(c, 'Remove alignment model?'),
        tr(
          c,
          'Your books, transcripts and corrections will stay on this device.',
        ),
        tr(c, 'Remove'),
      ))
        return;
      if (!c.mounted || s.alignmentBusy) return;
      final failure = tr(c, 'Could not remove the model.');
      s.alignmentBusy = true;
      s.announce();
      try {
        final ok = await s.platform('removeAlignmentPack');
        if (s.disposed) return;
        if (ok != true) throw StateError('Alignment pack unavailable');
        s.alignmentInstalled = false;
        s.setPref('compactAlignment', false);
      } catch (_) {
        if (!s.disposed) s.notice(failure);
      } finally {
        s.alignmentBusy = false;
        if (!s.disposed) s.announce();
      }
    }

    return [
      _cluster(s, [
        _row(
          c,
          s,
          Icons.timer_outlined,
          'Current timing mode',
          null,
          info: tr(c, active ? 'Forced alignment' : 'Standard timing'),
        ),
        _row(
          c,
          s,
          Icons.transcribe,
          'Transcription',
          null,
          info: tr(c, 'Whisper Tiny is included and works on this device.'),
        ),
      ]),
      _Island(tr(c, 'Word highlighting'), [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 2, 12, 16),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: _it(c, 'Il ', 'The ')),
                TextSpan(
                  text: _it(c, 'faro', 'lighthouse'),
                  style: TextStyle(
                    backgroundColor: colors(c).primaryContainer,
                    color: colors(c).onPrimaryContainer,
                  ),
                ),
                TextSpan(text: _it(c, ' era ancora ', ' was still ')),
                TextSpan(
                  text: _it(c, 'acceso', 'lit'),
                  style: const TextStyle(
                    decoration: TextDecoration.underline,
                    decorationStyle: TextDecorationStyle.dotted,
                    decorationThickness: 2,
                  ),
                ),
                const TextSpan(text: '.'),
              ],
            ),
            style: displayType(c, 27),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Wrap(
            spacing: 16,
            runSpacing: 8,
            children: [
              Text(
                tr(c, 'Verified word'),
                style: TextStyle(
                  backgroundColor: colors(c).primaryContainer,
                  color: colors(c).onPrimaryContainer,
                ),
              ),
              Text(
                tr(c, 'Estimated word'),
                style: const TextStyle(
                  decoration: TextDecoration.underline,
                  decorationStyle: TextDecorationStyle.dotted,
                  decorationThickness: 2,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(tr(c, 'Dotted underlines identify estimates.')),
        ),
      ], role: 2),
      // Retain controls for models installed by previous versions.
      if (s.alignmentInstalled) ...[
        eyebrow(tr(c, 'Optional alignment')),
        _cluster(s, [
          if (s.alignmentBusy)
            _row(
              c,
              s,
              Icons.graphic_eq,
              'Word synchronization',
              null,
              info: tr(c, 'Removing model…'),
              end: const LoadingIndicator.contained(),
            )
          else ...[
            _switch(
              c,
              s,
              Icons.graphic_eq,
              'compactAlignment',
              'Forced alignment',
              selected: active,
              info: 'Check short clips during linked reading, even when transcription is paused.',
            ),
            _row(
              c,
              s,
              Icons.delete_outline,
              'Remove alignment model',
              removePack,
              info: '16 MB',
            ),
          ],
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
      ],
    ];
  });
}

void _data(BuildContext context, Session s) => _page(
  context,
  s,
  'Data and storage',
  (c) {
    final p = s.prefs, depth = p.integer('depth', 3);
    final style = _Style(_Area.storage, s);
    final pins = style.raw.items('pins').isEmpty ? <_Pin>[] : style.pins;
    return [
      if (s is NativeSession) ...[
        _destinations(c, s, [
          if (!pins.contains(_Pin.device))
            (
              _Pin.device.icon,
              'Storage on this device',
              () => storageSheet(c, s),
              'Books, audio, models and saved positions',
            ),
          if (!pins.contains(_Pin.imports))
            (
              _Pin.imports.icon,
              'Imports',
              () => _imports(c, s),
              'Review local copies and linked titles',
            ),
          if (!pins.contains(_Pin.checkpoints))
            (
              _Pin.checkpoints.icon,
              'Checkpoints',
              () => _checkpoints(c, s),
              'Transcription',
            ),
        ]),
        _cluster(s, [
          _row(
            c,
            s,
            Icons.cleaning_services_outlined,
            'Clear temporary files',
            () => _clean(c, s),
          ),
        ]),
      ],
      _Island(_it(c, 'File e cartelle', 'Files and folders'), [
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
          _row(
            c,
            s,
            Icons.folder_copy_outlined,
            'Folders and tags',
            () => organize(c, s),
          ),
        ]),
      ], role: 1),
      _Island(_it(c, 'Ascolto e testo', 'Listening and text'), [
        _cluster(s, [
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
        ]),
      ], role: 2),
      ListTile(
        title: Text(tr(c, 'Nested ZIP depth')),
        trailing: Text('$depth'),
      ),
      Scrub(depth.toDouble(), 0, 8, 8, (v) => s.setPref('depth', v.round())),
      const Text(
        'Depth limits how many archives inside one another are scanned. These settings affect future imports.',
      ),
      if (!pins.contains(_Pin.formats)) ...[
        eyebrow(tr(c, 'Import formats')),
        ..._formats(c, s),
      ],
    ];
  },
  area: _Area.storage,
  footer: _Style(_Area.storage, s).raw.items('pins').isEmpty
      ? null
      : (c) => _pinBar(c, _Style(_Area.storage, s), {
          if (s is NativeSession) ...{
            _Pin.device: () => storageSheet(c, s),
            _Pin.imports: () => _imports(c, s),
            _Pin.checkpoints: () => _checkpoints(c, s),
          },
          _Pin.formats: () =>
              _page(c, s, 'Import formats', (ctx) => _formats(ctx, s)),
        }),
);

List<Widget> _formats(BuildContext c, Session s) {
  final selected = s.prefs.items('formats');
  return [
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
        if (extensions.length == 1)
          _cluster(s, [
            _switch(
              c,
              s,
              icon,
              extensions.first,
              label,
              selected: selected.contains(extensions.first),
              change: (on) => _changeFormat(s, extensions.first, on),
              info: (switch (extensions.first) {
                'audio' => audioFormats,
                'manga' => ['cbz', 'cbr', ...images],
                _ => ['zip', 'rar'],
              }).join(' · ').toUpperCase(),
            ),
          ])
        else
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
                          FilterChip(
                            visualDensity: VisualDensity.standard,
                            label: Text(f.toUpperCase()),
                            selected: selected.contains(f),
                            onSelected: (on) => _changeFormat(s, f, on),
                          ),
                    ],
                  ),
                ],
              ),
            ),
          ),
  ];
}

void _changeFormat(Session s, String format, bool on) {
  final next = s.prefs.items('formats').toSet();
  if (on) {
    next.add(format);
  } else {
    next.remove(format);
  }
  s.setPref('formats', next.toList());
}

Future<void> _clean(BuildContext c, NativeSession s) async {
  if (s.importing || s.reading) {
    s.notice('Close the book and let imports finish first.');
    return;
  }
  final count = await s.platform('cachedSourceCount') as int;
  if (!c.mounted || s.importing || s.reading) return;
  if (count == 0) {
    s.notice(
      _it(
        c,
        'Nessuna copia temporanea da eliminare.',
        'No temporary copies to clear.',
      ),
    );
    return;
  }
  if (!await s.confirmAction(
    _it(c, 'Eliminare i file temporanei?', 'Clear temporary files?'),
    _it(
      c,
      'Copie temporanee da eliminare · $count. Libri, note e trascrizioni resteranno sul dispositivo.',
      'Temporary copies to clear · $count. Books, notes and transcripts will stay on this device.',
    ),
    _it(c, 'Elimina', 'Clear'),
  ))
    return;
  if (s.importing || s.reading || s.disposed) return;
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
          if (snap.hasError)
            return Text(tr(ctx, 'Storage details unavailable.'));
          if (!snap.hasData) return const LinearProgressIndicator();
          final sizes = Map<String, int>.from(snap.data);
          if (sizes.isEmpty) return Text(tr(ctx, 'No saved checkpoints.'));
          return _cluster(s, [
            for (final e in sizes.entries)
              _row(
                ctx,
                s,
                Icons.graphic_eq,
                s.byId[e.key]?.str('title') ?? 'Recording unavailable',
                () => sheet(
                  ctx,
                  'Checkpoint details',
                  (cc) => [
                    SelectableText('ID · ${e.key}'),
                    Text(storageAmount(e.value)),
                  ],
                ),
                info: [
                  storageAmount(e.value),
                  if (s.byId[e.key] case final b?)
                    '${_it(ctx, 'Ascolto', 'Playback')} ${clock(b.number('time'))}',
                  if (s.speech.book?['id'] == e.key)
                    _it(ctx, 'In corso', 'In progress')
                  else if (s.byId.containsKey(e.key))
                    _it(ctx, 'Progresso salvato', 'Saved progress')
                  else
                    _it(ctx, 'Titolo assente', 'Unmatched checkpoint'),
                ].join(' · '),
                end: s.speech.book?['id'] == e.key
                    ? action('Pause', Icons.pause, () async {
                        await s.speech.stop();
                        report = s.platform('checkpoints');
                        s.announce();
                      })
                    : PopupMenuButton<String>(
                        tooltip: tr(ctx, 'More actions'),
                        icon: const Icon(Icons.more_vert),
                        itemBuilder: (menu) => [
                          PopupMenuItem(
                            value: 'remove',
                            child: Text(
                              _it(
                                ctx,
                                'Rimuovi punto di ripresa',
                                'Remove checkpoint',
                              ),
                              style: TextStyle(color: colors(ctx).error),
                            ),
                          ),
                        ],
                        onSelected: (_) async {
                          if (!await s.confirmAction(
                            'Remove checkpoint?',
                            '${s.byId[e.key]?.str('title') ?? 'ID …${e.key.substring(math.max(0, e.key.length - 6))}'} · ${storageAmount(e.value)}. Recognition will restart from the beginning. Your book, listening position and annotations will stay in place.',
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

void activity(BuildContext context, Session s) =>
    sheet(context, 'Activity', (c) => _activityContent(c, s), listen: s);
List<Widget> _activityContent(
  BuildContext c,
  Session s, {
  bool embedded = false,
}) {
  final history = s.recent;
  return [
    if (s.jobs.value.isNotEmpty) eyebrow('Background jobs'),
    ValueListenableBuilder(
      valueListenable: s.jobs,
      builder: (ctx, jobs, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (jobs.isEmpty)
            group(ctx, [
              tile(Icons.done_all_rounded, tr(ctx, 'No background jobs'), null),
            ])
          else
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
              child: Text(tr(ctx, 'Clear job history')),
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
              if (!embedded) Navigator.popUntil(c, (r) => r.isFirst);
              s.send('open', id: b.str('id'));
            },
            subtitle: _bookSummary(c, b),
            trailing: action(
              tr(c, 'History options'),
              Icons.more_vert,
              () => sheet(
                c,
                'History',
                (ctx) => [
                  ListTile(
                    leading: SizedBox(
                      width: 38,
                      height: 54,
                      child: Cover(s, b),
                    ),
                    title: Text(b.str('title')),
                    subtitle: Text(_bookSummary(ctx, b)),
                  ),
                  group(ctx, [
                    for (final (op, label, icon) in [
                      if (!_isImage(b))
                        ('reset', 'Clear saved position', Icons.restart_alt),
                      (
                        'hide',
                        'Hide from history',
                        Icons.visibility_off_outlined,
                      ),
                    ])
                      tile(icon, tr(ctx, label), () async {
                        Navigator.pop(ctx);
                        if (op == 'hide') {
                          final messenger = ScaffoldMessenger.of(c);
                          await s.send('hide', id: b.str('id'));
                          if (!c.mounted) return;
                          messenger
                            ..clearSnackBars()
                            ..showSnackBar(
                              SnackBar(
                                content: Text(tr(c, 'Hidden from history')),
                                action: SnackBarAction(
                                  label: tr(c, 'Undo'),
                                  onPressed: () =>
                                      s.send('unhide', id: b.str('id')),
                                ),
                              ),
                            );
                        } else {
                          s.send(op, id: b.str('id'));
                        }
                      }),
                  ]),
                ],
              ),
            ),
          ),
      ]),
  ];
}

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
  _task<void>(
    context,
    'Storage on this device',
    (c) => [
      FutureBuilder<dynamic>(
        future: report,
        builder: (c, result) {
          if (result.hasError)
            return Text(tr(c, 'Storage details unavailable.'));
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
              Text(
                _it(
                  c,
                  'Dati dell’app · $links titoli collegati',
                  'Private app files · $links linked titles',
                ),
              ),
              const SizedBox(height: 12),
              group(c, [
                for (final item in storageCategories.entries)
                  if ((counts[item.key] ?? 0) > 0 ||
                      item.key == 'imports' ||
                      item.key == 'records')
                    ListTile(
                      title: Text(tr(c, item.value)),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 10, bottom: 6),
                        child: LinearProgressIndicator(
                          value: total == 0
                              ? 0
                              : (counts[item.key] ?? 0) / total,
                          minHeight: 6,
                          borderRadius: BorderRadius.circular(12),
                          color: item.key == 'cache'
                              ? colors(c).tertiary
                              : colors(c).primary,
                        ),
                      ),
                      trailing: Text(storageAmount(counts[item.key] ?? 0)),
                    ),
              ]),
              if (counts['incomplete'] == 1)
                Text(tr(c, 'Some files changed or could not be counted.')),
              const SizedBox(height: 12),
              Text(
                _it(
                  c,
                  'Il totale include le copie locali e i file temporanei. Non include l’APK e i file originali delle cartelle collegate.',
                  'This total excludes the installed APK and original files in linked folders. Android may report a different size on disk.',
                ),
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
  return list..sort((a, b) {
    final left = _linkedSource(a.$1), right = _linkedSource(b.$1);
    if (left != right) return left ? 1 : -1;
    return b.$2.compareTo(a.$2);
  });
}

void _imports(BuildContext context, NativeSession s) {
  var report = _importSizes(s);
  _scrollPage(
    context,
    s,
    'Imports',
    (c) => FutureBuilder<List<(Data, int)>>(
      future: report,
      builder: (ctx, snap) {
        if (snap.hasError) return Text(tr(ctx, 'Storage details unavailable.'));
        if (!snap.hasData) return const LinearProgressIndicator();
        final rows = snap.data!;
        if (rows.isEmpty) return Text(tr(ctx, 'No imports.'));
        final originals = rows.where((e) => _linkedSource(e.$1)).length;
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          itemCount: rows.length + 1,
          itemBuilder: (context, i) {
            if (i == 0)
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _feature(
                    c,
                    s,
                    Text(
                      _it(
                        c,
                        '${rows.length - originals} copie locali · $originals collegati',
                        '$originals originals · ${rows.length - originals} local copies',
                      ),
                      style: displayType(c, 26),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (rows.any(
                    (e) =>
                        !_linkedSource(e.$1) &&
                        e.$2 > 0 &&
                        e.$1.integer('parts', 1) == 1 &&
                        !e.$1.flag('loose'),
                  ))
                    Text(
                      tr(
                        c,
                        'Choose a local copy to link its original file. Alessandria checks that both files match before removing its copy.',
                      ),
                    ),
                  const SizedBox(height: 14),
                ],
              );
            final index = i - 1;
            final (b, bytes) = rows[index];
            final linked = _linkedSource(b);
            final canLink =
                !linked &&
                bytes > 0 &&
                b.integer('parts', 1) == 1 &&
                !b.flag('loose');
            final groupStart = linked ? rows.length - originals : 0;
            final groupSize = linked ? originals : rows.length - originals;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (index == groupStart)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 14, 8, 10),
                    child: Text(
                      linked
                          ? _it(c, 'File collegati', 'Linked files')
                          : _it(c, 'Copie locali', 'Local copies'),
                      style: displayType(c, 24),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: ClipRRect(
                    borderRadius: _corners(
                      _radius(s),
                      index - groupStart,
                      groupSize,
                    ),
                    child: _row(
                      c,
                      s,
                      _formatIcon(b),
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
                      info:
                          '${_formatOf(b)} · ${linked ? tr(c, 'Original file') : storageAmount(bytes)} · ${index - groupStart + 1}/$groupSize',
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    ),
    area: _Area.storage,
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
