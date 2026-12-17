part of 'main.dart';

Widget toggle(Session s, String key, String title, {String? info}) =>
    SwitchListTile(
      title: Text(title),
      subtitle: info == null ? null : Text(info),
      value: s.prefs.flag(key),
      onChanged: (v) => s.setPref(key, v),
    );
void settings(BuildContext context, Session s) => sheet(context, 'Settings', (
  c,
) {
  final p = s.prefs;
  final depth = p.integer('depth', 3);
  final selected = p.items('formats');
  return [
    eyebrow('Appearance'),
    SegmentedButton<String>(
      showSelectedIcon: false,
      segments: [
        for (final option in {
          'Light': Icons.light_mode_outlined,
          'Dark': Icons.dark_mode_outlined,
          'OLED': Icons.brightness_1_outlined,
          'System': Icons.phone_android,
        }.entries)
          ButtonSegment(
            value: option.key,
            label: FittedBox(child: Text(option.key)),
            tooltip: option.key,
          ),
      ],
      selected: {p.str('brightness', 'System')},
      onSelectionChanged: (v) => s.setPref('brightness', v.first),
    ),
    const SizedBox(height: 12),
    Wrap(
      alignment: WrapAlignment.center,
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final entry in palettes.entries)
          Tooltip(
            message: entry.key,
            child: IconButton.filled(
              style: IconButton.styleFrom(
                backgroundColor: entry.value.$1,
                foregroundColor: Colors.white,
                minimumSize: const Size(44, 44),
              ),
              icon: Icon(
                entry.key == p.str('palette', 'Salvia')
                    ? Icons.check_rounded
                    : Icons.circle,
                size: 18,
                color: entry.value.$3,
              ),
              onPressed: () => s.setPref('palette', entry.key),
            ),
          ),
      ],
    ),
    eyebrow('Reading'),
    group(c, [
      toggle(s, 'whitePage', 'White reading pages'),
      toggle(s, 'night', 'Warm night colors'),
      toggle(s, 'resume', 'Open last book at launch'),
      toggle(s, 'rtl', 'Read manga right to left'),
      toggle(s, 'stylus', 'Draw with stylus only'),
    ]),
    eyebrow('Library'),
    group(c, [
      tile(
        Icons.folder_copy_outlined,
        'Folders and tags',
        () => organize(c, s),
        end: const Icon(Icons.chevron_right),
      ),
      ListTile(
        title: const Text('Nested ZIP depth'),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            action(
              'Decrease',
              Icons.remove,
              depth <= 0 ? null : () => s.setPref('depth', depth - 1),
            ),
            Text('$depth'),
            action(
              'Increase',
              Icons.add,
              depth >= 8 ? null : () => s.setPref('depth', depth + 1),
            ),
          ],
        ),
      ),
    ]),
    eyebrow('Import formats'),
    Wrap(
      spacing: 6,
      children: [
        for (final format in s.library.items('formats'))
          FilterChip(
            label: Text(format[2]),
            selected: selected.contains(format.first),
            onSelected: (on) {
              final next = selected.toList();
              if (on) {
                next.add(format.first);
              } else {
                next.remove(format.first);
              }
              s.setPref('formats', next);
            },
          ),
      ],
    ),
    eyebrow('App updates'),
    ValueListenableBuilder(
      valueListenable: s.update,
      builder: (c, u, _) => group(c, [
        toggle(
          s,
          'automaticUpdates',
          'Check automatically',
          info: 'Check GitHub once a day while the app is open. Downloads start only when you choose.',
        ),
        tile(
          Icons.system_update,
          u.str('version', 'Alessandria'),
          null,
          info: u.str('status'),
        ),
        Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: u.flag('checking') ? null : () => s.send('check'),
                child: const Text('Check now'),
              ),
              if (u.flag('available'))
                FilledButton(
                  onPressed: () => s.send('download'),
                  child: const Text('Download APK'),
                ),
            ],
          ),
        ),
      ]),
    ),
    TextButton(
      onPressed: () => showLicensePage(
        context: c,
        applicationName: 'Alessandria',
        applicationVersion: s.update.value.str('version'),
      ),
      child: const Text('Open-source licenses'),
    ),
  ];
}, listen: s);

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
          if (jobs.isEmpty) const Text('No jobs yet.'),
          group(ctx, [
            for (final j in jobs)
              ListTile(
                title: Text(j.str('title')),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(j.str('status')),
                    if (j.flag('active'))
                      LinearProgressIndicator(
                        value: j['percent'] == null
                            ? null
                            : (j.number('percent') / 100).clamp(0, 1),
                      ),
                  ],
                ),
                trailing: j.flag('active')
                    ? action(
                        'Stop job',
                        Icons.stop_circle_outlined,
                        j.flag('stopping')
                            ? null
                            : () => s.send('stopJob', id: j.str('id')),
                      )
                    : action(
                        'Dismiss',
                        Icons.close,
                        () => s.send('dismiss', id: j.str('id')),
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
    if (history.isEmpty) const Text('Books you open will appear here.'),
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
        trailing: PopupMenuButton<String>(
          onSelected: (op) => s.send(op, id: b.str('id')),
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'reset', child: Text('Clear saved position')),
            PopupMenuItem(value: 'hide', child: Text('Hide from history')),
          ],
        ),
      ),
  ];
}, listen: s);
