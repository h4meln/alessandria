part of 'main.dart';

const _languages = {
  'en': ('English', 'Change your language to English'),
  'it': ('Italiano', 'Imposta la lingua italiana'),
  'hi': ('हिंदी', 'अपनी भाषा को हिंदी में बदलें'),
  'fr': ('Français', 'Changer la langue en français'),
  'es': ('Español', 'Cambiar el idioma a español'),
  'ru': ('Русский', 'Сменить язык на русский'),
  'pt': ('Português (Brasil)', 'Mudar o idioma para português (Brasil)'),
  'de': ('Deutsch', 'Sprache auf Deutsch ändern'),
  'nl': ('Nederlands', 'Zet de taal op Nederlands'),
};
Locale _locale(String id) => id == 'pt' ? const Locale('pt', 'BR') : Locale(id);

String tr(BuildContext c, String text) {
  final code = Localizations.localeOf(c).languageCode;
  final i = _languages.keys.toList().indexOf(code);
  if (i < 1) return text;
  final labels = _translations[text]?.split('|');
  return labels != null && labels.length >= i ? labels[i - 1] : text;
}

const _translations = <String, String>{
  'Settings': 'Impostazioni|सेटिंग|Paramètres|Ajustes|Настройки|Configurações|Einstellungen|Instellingen',
  'Customize': 'Personalizza|अनुकूलित करें|Personnaliser|Personalizar|Оформление|Personalizar|Anpassen|Aanpassen',
  'Themes': 'Temi|थीम|Thèmes|Temas|Темы|Temas|Designs|Thema’s',
  'Mode': 'Modalità|मोड|Mode|Modo|Режим|Modo|Modus|Modus',
  'System': 'Sistema|सिस्टम|Système|Sistema|Система|Sistema|System|Systeem',
  'Light': 'Chiaro|हल्का|Clair|Claro|Светлая|Claro|Hell|Licht',
  'Dark': 'Scuro|गहरा|Sombre|Oscuro|Тёмная|Escuro|Dunkel|Donker',
  'Palette': 'Palette|रंग|Palette|Paleta|Палитра|Paleta|Palette|Palet',
  'Contrast': 'Contrasto|कंट्रास्ट|Contraste|Contraste|Контраст|Contraste|Kontrast|Contrast',
  'Standard':
      'Standard|मानक|Standard|Estándar|Обычный|Padrão|Standard|Standaard',
  'Medium': 'Medio|मध्यम|Moyen|Medio|Средний|Médio|Mittel|Gemiddeld',
  'High': 'Alto|उच्च|Élevé|Alto|Высокий|Alto|Hoch|Hoog',
  'Custom color': 'Colore personalizzato',
  'Books': 'Libri',
  'Documents': 'Documenti',
  'Comics and images': 'Fumetti e immagini',
  'Archives': 'Archivi',
  'System colors': 'Colori di sistema|सिस्टम रंग|Couleurs système|Colores del sistema|Системные цвета|Cores do sistema|Systemfarben|Systeemkleuren',
  'Card corners': 'Angoli delle schede|कोने|Coins des cartes|Esquinas|Углы карточек|Cantos|Kartenecken|Kaarthoeken',
  'Settings shape': 'Forma delle impostazioni',
  'Compact mode': 'Modalità compatta|कॉम्पैक्ट|Mode compact|Modo compacto|Компактный режим|Modo compacto|Kompaktmodus|Compacte modus',
  'Reduce space between controls': 'Riduci lo spazio tra i controlli',
  'Reading font': 'Carattere di lettura|फ़ॉन्ट|Police de lecture|Fuente de lectura|Шрифт|Fonte de leitura|Leseschrift|Lettertype',
  'Language': 'Lingua|भाषा|Langue|Idioma|Язык|Idioma|Sprache|Taal',
  'System language': 'Lingua di sistema|सिस्टम की भाषा|Langue du système|Idioma del sistema|Язык системы|Idioma do sistema|Systemsprache|Systeemtaal',
  'Use the device language': 'Usa la lingua del dispositivo',
  'Search languages': 'Cerca una lingua',
  'Reading': 'Lettura|पढ़ना|Lecture|Lectura|Чтение|Leitura|Lesen|Lezen',
  'Library': 'Biblioteca|लाइब्रेरी|Bibliothèque|Biblioteca|Библиотека|Biblioteca|Bibliothek|Bibliotheek',
  'Open last book at launch': 'Apri l’ultimo libro all’avvio',
  'White reading pages': 'Pagine bianche',
  'Warm night colors': 'Colori caldi di notte',
  'Read manga right to left': 'Leggi i manga da destra a sinistra',
  'Draw with stylus only': 'Disegna solo con lo stilo',
  'Folders and tags': 'Cartelle e tag',
  'Data and storage': 'Dati e spazio|डेटा और स्टोरेज|Données et stockage|Datos y almacenamiento|Данные и память|Dados e armazenamento|Daten und Speicher|Gegevens en opslag',
  'Updates': 'Aggiornamenti|अपडेट|Mises à jour|Actualizaciones|Обновления|Atualizações|Updates|Updates',
  'About': 'Informazioni|परिचय|À propos|Acerca de|О приложении|Sobre|Über|Over',
  'Contact':
      'Contatti|संपर्क|Contact|Contacto|Контакты|Contato|Kontakt|Contact',
  'Developer': 'Sviluppatore',
  'Source code': 'Codice sorgente',
  'User guide': 'Guida',
  'Share': 'Condividi',
  'Privacy': 'Privacy',
  'Report a bug': 'Segnala un problema',
  'Suggest a feature': 'Suggerisci una funzionalità',
  'Open-source licenses': 'Licenze open source',
  'Build type': 'Tipo di build',
  'Version': 'Versione',
  'Imports': 'Importazioni',
  'Import formats': 'Formati di importazione',
  'Nested ZIP depth': 'Livelli ZIP annidati',
  'Automatic transcription': 'Trascrizione automatica',
  'Highlighted phrases': 'Frasi evidenziate',
  'Find in book': 'Cerca nel libro',
  'Page': 'Pagina',
  'Enter page number': 'Inserisci il numero di pagina',
  'Hide drawing tools': 'Nascondi strumenti di disegno',
  'Show drawing tools': 'Mostra strumenti di disegno',
  'results': 'risultati',
  'All': 'Tutti',
  'Red': 'Rosso',
  'Yellow': 'Giallo',
  'Gold': 'Oro',
  'Green': 'Verde',
  'Light green': 'Verde chiaro',
  'Blue': 'Blu',
  'Purple': 'Viola',
  'Pink': 'Rosa',
  'Black': 'Nero',
  'White': 'Bianco',
  'Matching ahead': 'Sincronizzo in anticipo',
  'Checking audio…':'Verifica dell’audio…',
  'Finding the selected word…': 'Cerco la parola selezionata…',
  'Waiting for device resources': 'In attesa di risorse disponibili',
  'Play now': 'Riproduci ora',
  'Listen only': 'Solo audio',
  'Paused · No verified timing': 'In pausa · Sincronizzazione non verificata',
  'Check short clips during linked reading, even when transcription is paused.': 'Verifica brevi brani durante la lettura anche se la trascrizione è in pausa.',
  'Paused · Matching audio…': 'In pausa · Sincronizzazione…',
  'Could not match this passage.': 'Non ho trovato questo brano. Audio in pausa.',
  'Could not verify this word.': 'Non ho trovato la parola nella registrazione.',
  'Alignment model unavailable.': 'Modello di allineamento non disponibile.',
  'Word synchronization': 'Sincronizzazione delle parole',
  'Forced alignment': 'Allineamento forzato',
  'Standard timing': 'Sincronizzazione standard',
  'Download and enable': 'Scarica e attiva',
  'Use the audio to time the printed words.': 'Usa l’audio per sincronizzare le parole del testo.',
  'Downloading and verifying…': 'Scaricamento e verifica…',
  'Removing model…': 'Rimozione del modello…',
  'Remove alignment model': 'Rimuovi il modello di allineamento',
  'Remove alignment model?': 'Rimuovere il modello di allineamento?',
  'Your books, transcripts and corrections will stay on this device.': 'Libri, trascrizioni e correzioni rimarranno sul dispositivo.',
  'Could not download and verify the model.': 'Impossibile scaricare e verificare il modello.',
  'Could not remove the model.': 'Impossibile rimuovere il modello.',
  'Enable transcription for new alignment work.': 'Attiva la trascrizione per allineare nuovi passaggi.',
  'Alignment runs on this device alongside transcription. It needs extra memory. Turn it off to use the original word timings.': 'L’allineamento avviene sul dispositivo durante la trascrizione e richiede memoria aggiuntiva. Disattivalo per tornare alla sincronizzazione originale.',
  'Check now': 'Controlla ora',
  'Automatic updates': 'Aggiornamenti automatici',
  'Include prereleases': 'Includi versioni preliminari',
  'Storage on this device': 'Spazio su questo dispositivo',
  'Keep local copies of new folder books': 'Copia i nuovi libri dalle cartelle',
  'Clear temporary files': 'Elimina file temporanei',
  'Checkpoints': 'Punti di ripresa',
  'Check on launch and install when Android allows it':
      'Controlla all’avvio e installa quando Android lo consente',
  'Allow updates': 'Consenti aggiornamenti',
  'Link individual files': 'Collega singoli file',
  'Review local copies and linked titles':
      'Controlla le copie locali e i titoli collegati',
  'Read single files from their original location. Archives and image sets are copied.': 'Leggi i singoli file dalla posizione originale. Gli archivi e le raccolte di immagini vengono copiati.',
  'Leave off to read from the original folder.':
      'Disattiva per leggere dalla cartella originale.',
  'Books, audio, models and saved positions':
      'Libri, audio, modelli e posizioni salvate',
  'Start or resume recognition with a linked audiobook.':
      'Avvia o riprendi la trascrizione con un audiolibro collegato.',
  'Paused jobs can resume from their checkpoint. Removing a checkpoint restarts recognition from the beginning.': 'Le trascrizioni sospese possono riprendere dal punto salvato. Se lo elimini la trascrizione dovrà ricominciare.',
  'Updating Alessandria': 'Aggiornamento di Alessandria',
  'Resume update': 'Riprendi aggiornamento',
  'Pause update': 'Sospendi aggiornamento',
  'Add books': 'Aggiungi libri|पुस्तकें जोड़ें|Ajouter des livres|Añadir libros|Добавить книги|Adicionar livros|Bücher hinzufügen|Boeken toevoegen',
  'Search': 'Cerca|खोजें|Rechercher|Buscar|Поиск|Pesquisar|Suchen|Zoeken',
};

void _page(
  BuildContext context,
  Session s,
  String name,
  List<Widget> Function(BuildContext) body,
) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ListenableBuilder(
        listenable: Listenable.merge([s, s.update]),
        builder: (c, _) => Scaffold(
          appBar: AppBar(
            title: Text(
              tr(c, name),
              style: Theme.of(c).textTheme.titleLargeEmphasized,
            ),
            centerTitle: false,
          ),
          body: SafeArea(
            top: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 580),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                  children: body(c),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

Widget _cluster(Session s, List<Widget> rows, {bool pill = false}) => Padding(
  padding: EdgeInsets.only(bottom: s.prefs.flag('compact') ? 10 : 16),
  child: Column(
    children: [
      for (int i = 0; i < rows.length; i++)
        Padding(
          padding: EdgeInsets.only(top: i == 0 ? 0 : 3),
          child: ClipRRect(
            borderRadius: _corners(
              pill ? 80 : s.prefs.number('radius', 32),
              i,
              rows.length,
            ),
            child: rows[i],
          ),
        ),
    ],
  ),
);
BorderRadius _corners(double radius, int i, int count) => BorderRadius.vertical(
  top: Radius.circular(i == 0 ? radius : math.min(radius, 5)),
  bottom: Radius.circular(i + 1 == count ? radius : math.min(radius, 5)),
);

Widget _row(
  BuildContext c,
  Session s,
  IconData icon,
  String name,
  VoidCallback? onTap, {
  String? info,
  Widget? end,
  bool primary = false,
  Widget? badge,
}) {
  final scheme = colors(c), compact = s.prefs.flag('compact');
  final accent = primary ? scheme.onPrimary : scheme.primary;
  return Material(
    color: primary ? scheme.primary : scheme.surfaceContainer,
    child: ListTile(
      horizontalTitleGap: 12,
      contentPadding: EdgeInsets.only(left: compact ? 10 : 14, right: 16),
      minTileHeight: compact ? 60 : 72,
      minVerticalPadding: compact ? 4 : 8,
      leading: CircleAvatar(
        radius: compact ? 19 : 23,
        backgroundColor: primary ? scheme.onPrimary : scheme.surface,
        foregroundColor: scheme.primary,
        child: badge ?? Icon(icon),
      ),
      title: Text(
        tr(c, name),
        style: Theme.of(c).textTheme.titleMediumEmphasized
            ?.copyWith(color: primary ? accent : scheme.onSurface),
      ),
      subtitle: info == null
          ? null
          : Text(tr(c, info), style: TextStyle(fontSize: 13, color: accent)),
      trailing:
          end ??
          (onTap == null
              ? null
              : Icon(
                  Icons.chevron_right,
                  size: 19,
                  color: primary ? accent : scheme.onSurface,
                )),
      onTap: onTap,
    ),
  );
}

Widget _switch(
  BuildContext c,
  Session s,
  IconData icon,
  String key,
  String title, {
  String? info,
  bool fallback = false,
  bool? selected,
  ValueChanged<bool>? change,
}) {
  final value = selected ?? s.prefs[key] as bool? ?? fallback;
  final apply = change ?? (bool v) => s.setPref(key, v);
  final compact = s.prefs.flag('compact'), scheme = colors(c);
  return Material(
    color: scheme.surfaceContainer,
    child: SwitchListTile(
      value: value,
      onChanged: apply,
      contentPadding: EdgeInsetsDirectional.only(
        start: compact ? 10 : 14,
        end: 8,
        top: compact ? 0 : 4,
        bottom: compact ? 0 : 4,
      ),
      secondary: CircleAvatar(
        radius: compact ? 19 : 23,
        backgroundColor: scheme.surface,
        foregroundColor: scheme.primary,
        child: Icon(icon),
      ),
      title: Text(
        tr(c, title),
        style: Theme.of(c).textTheme.titleMediumEmphasized,
      ),
      subtitle: info == null
          ? null
          : Text(
              tr(c, info),
              style: Theme.of(c).textTheme.bodySmall
                  ?.copyWith(color: scheme.primary),
            ),
    ),
  );
}

String _paletteName(BuildContext c, Session s) =>
    tr(c, s.prefs.str('palette', 'Salvia'));
void customize(BuildContext context, Session s) =>
    _page(context, s, 'Customize', (c) {
      final mode = tr(c, s.prefs.str('brightness', 'System'));
      return [
        _cluster(s, [
          _row(
            c,
            s,
            Icons.light_mode_outlined,
            'Themes',
            () => themes(c, s),
            primary: true,
            info: _paletteName(c, s) + ' · ' + mode,
          ),
        ], pill: true),
        _cluster(s, [
          if (s.prefs.items('systemPalette').length == 5 ||
              s.prefs['palette'] == 'System colors')
            _switch(
              c,
              s,
              Icons.wallpaper_rounded,
              'palette',
              'System colors',
              selected: s.prefs['palette'] == 'System colors',
              change: (enabled) {
                if (enabled)
                  s.prefs['manualPalette'] = s.prefs.str('palette', 'Salvia');
                s.setPref(
                  'palette',
                  enabled
                      ? 'System colors'
                      : s.prefs.str('manualPalette', 'Salvia'),
                );
              },
            ),
          _row(
            c,
            s,
            Icons.rounded_corner_rounded,
            'Card corners',
            () => _radius(c, s),
            info: 'Settings shape',
          ),
          _switch(
            c,
            s,
            Icons.keyboard_alt_outlined,
            'compact',
            'Compact mode',
            info: 'Reduce space between controls',
          ),
        ]),
        _cluster(s, [
          _row(
            c,
            s,
            Icons.font_download_outlined,
            'Reading font',
            () => _font(c, s),
            info: s.prefs.str('bookFont', 'serif'),
          ),
        ]),
      ];
    });
void _radius(BuildContext c, Session s) {
  var radius = s.prefs.number('radius', 32);
  showDialog<void>(
    context: c,
    builder: (ctx) => StatefulBuilder(
      builder: (c, rebuild) => AlertDialog(
        title: Text(tr(c, 'Card corners'), textAlign: TextAlign.center),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (int i = 0; i < 3; i++)
              Container(
                margin: const EdgeInsets.only(bottom: 4),
                height: 56,
                decoration: BoxDecoration(
                  color: colors(c).surfaceContainerHighest,
                  borderRadius: _corners(radius, i, 3),
                ),
              ),
            Slider(
              value: radius,
              max: 36,
              divisions: 9,
              label: radius.round().toString(),
              onChanged: (v) {
                rebuild(() => radius = v);
              },
              onChangeEnd: (v) => s.setPref('radius', v),
            ),
          ],
        ),
      ),
    ),
  );
}

void _font(BuildContext c, Session s) => showDialog<void>(
  context: c,
  builder: (ctx) => AlertDialog(
    icon: const Icon(Icons.font_download, size: 38),
    title: Text(tr(ctx, 'Reading font')),
    content: Wrap(
      spacing: 8,
      runSpacing: 10,
      children: [
        for (final font in [
          'Instrument Serif',
          'DM Sans',
          'serif',
          'sans-serif',
          'monospace',
        ])
          _choice(
            label: Text(font, style: TextStyle(fontFamily: font, fontSize: 19)),
            selected: font == s.prefs.str('bookFont', 'serif'),
            onSelected: (_) {
              s.setPref('bookFont', font);
              Navigator.pop(ctx);
            },
          ),
      ],
    ),
  ),
);
void themes(BuildContext context, Session s) =>
    _page(context, s, 'Themes', (c) {
      final p = s.prefs, scheme = colors(c);
      Widget header(String text) => Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 9),
        child: Text(
          tr(c, text),
          style: TextStyle(
            color: scheme.primary,
            fontWeight: FontWeight.bold,
            fontSize: 15,
          ),
        ),
      );
      final mode = p.str('brightness', 'System');
      Widget colorBlock(Color color, [Widget? icon]) => DecoratedBox(
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Center(child: icon),
      );
      return [
        Center(
          child: Container(
            width: 154,
            height: 163,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              border: Border.all(width: 2, color: scheme.outlineVariant),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              children: [
                Container(
                  width: 37,
                  height: 4,
                  decoration: BoxDecoration(
                    color: scheme.outlineVariant,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 52,
                  child: colorBlock(
                    scheme.primary,
                    Icon(
                      Icons.calendar_today_outlined,
                      color: scheme.onPrimary,
                      size: 22,
                    ),
                  ),
                ),
                const SizedBox(height: 5),
                SizedBox(
                  height: 34,
                  child: Row(
                    children: [
                      Expanded(child: colorBlock(scheme.secondaryContainer)),
                      const SizedBox(width: 5),
                      Expanded(child: colorBlock(scheme.tertiaryContainer)),
                    ],
                  ),
                ),
                const Spacer(),
                Align(
                  alignment: Alignment.centerRight,
                  child: SizedBox.square(
                    dimension: 22,
                    child: colorBlock(
                      scheme.onPrimary,
                      Icon(Icons.add, color: scheme.primary, size: 16),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        Card.filled(
          margin: EdgeInsets.zero,
          color: scheme.surfaceContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(p.number('radius', 32)),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(19, 18, 19, 19),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                header('Mode'),
                LayoutBuilder(
                  builder: (context, bounds) => Wrap(
                    spacing: bounds.maxWidth < 280 ? 5 : 12,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (final (value, icon) in const [
                        ('System', Icons.brightness_auto_outlined),
                        ('Light', Icons.light_mode_outlined),
                        ('Dark', Icons.dark_mode_outlined),
                      ])
                        IconButton.filledTonal(
                          key: ValueKey('mode-$value'),
                          tooltip: tr(c, value),
                          isSelected: mode == value,
                          icon: Icon(icon),
                          onPressed: () => s.setPref('brightness', value),
                        ),
                      FilledButton.tonalIcon(
                        key: const ValueKey('mode-OLED'),
                        isSelected: mode == 'OLED',
                        icon: const Icon(Icons.brightness_2, size: 18),
                        label: const Text('OLED'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(86, 48),
                          padding: EdgeInsets.symmetric(
                            horizontal: bounds.maxWidth < 280 ? 9 : 18,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(15),
                          ),
                          foregroundColor: mode == 'OLED'
                              ? scheme.primary
                              : scheme.onSurface,
                          backgroundColor: mode == 'OLED'
                              ? Colors.black
                              : scheme.surface,
                          side: BorderSide(
                            width: mode == 'OLED' ? 2 : 1,
                            color: mode == 'OLED'
                                ? scheme.primary
                                : scheme.outlineVariant,
                          ),
                        ),
                        onPressed: () => s.setPref('brightness', 'OLED'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                header('Palette'),
                Wrap(
                  spacing: 9,
                  runSpacing: 9,
                  children: [
                    for (final name in [...palettes.keys, 'Custom color'])
                      _swatch(c, s, name),
                  ],
                ),
                const SizedBox(height: 16),
                header('Contrast'),
                Wrap(
                  spacing: 7,
                  runSpacing: 6,
                  children: [
                    for (final level in const ['Standard', 'Medium', 'High'])
                      _choice(
                        key: ValueKey('contrast-$level'),
                        label: Text(tr(c, level)),
                        selected: p.str('contrast', 'Standard') == level,
                        onSelected: (_) => s.setPref('contrast', level),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ];
    });
Widget _swatch(BuildContext c, Session s, String name) {
  final custom = name == 'Custom color',
      selected = s.prefs.str('palette', 'Salvia') == name;
  final palette = paletteFor(s.prefs, name);
  return Semantics(
    selected: selected,
    button: true,
    child: Tooltip(
      message: tr(c, name),
      child: FilledButton(
        key: ValueKey('palette-$name'),
        isSelected: selected,
        clipBehavior: Clip.antiAlias,
        style: FilledButton.styleFrom(
          shapeVariant: ButtonShapeVariant.round,
          fixedSize: const Size.square(48),
          minimumSize: const Size.square(48),
          padding: EdgeInsets.zero,
        ),
        onPressed: () =>
            custom ? _customColor(c, s) : s.setPref('palette', name),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Column(
              children: [
                Expanded(
                  child: ColoredBox(
                    color: custom ? customSeed(s.prefs) : palette.$1,
                    child: const SizedBox.expand(),
                  ),
                ),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: ColoredBox(
                          color: custom
                              ? colors(c).secondaryContainer
                              : palette.$3,
                        ),
                      ),
                      Expanded(
                        child: ColoredBox(
                          color: custom ? colors(c).surface : palette.$2,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (custom)
              Center(
                child: CircleAvatar(
                  radius: 12,
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black,
                  child: Icon(Icons.colorize, size: 15),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

void _customColor(BuildContext c, Session s) {
  var hex = customSeed(s.prefs).toARGB32().toRadixString(16).substring(2);
  showDialog<void>(
    context: c,
    builder: (ctx) => StatefulBuilder(
      builder: (c, set) {
        final valid = RegExp(r'^[\da-fA-F]{6}$').hasMatch(hex);
        return AlertDialog(
          title: Text(tr(c, 'Custom color')),
          content: TextFormField(
            initialValue: hex,
            decoration: InputDecoration(
              prefixText: '#',
              suffixIcon: Icon(
                Icons.circle,
                color: valid
                    ? Color(int.parse('ff' + hex, radix: 16))
                    : colors(c).error,
              ),
            ),
            onChanged: (v) => set(() => hex = v.trim()),
          ),
          actions: [
            FilledButton(
              onPressed: valid
                  ? () {
                      s.setPref('custom', int.parse('ff' + hex, radix: 16));
                      s.setPref('palette', 'Custom color');
                      Navigator.pop(ctx);
                    }
                  : null,
              child: const Text('OK'),
            ),
          ],
        );
      },
    ),
  );
}

void languages(BuildContext context, Session s) {
  String query = '';
  _page(
    context,
    s,
    'Language',
    (ctx) => [
      StatefulBuilder(
        builder: (c, set) {
          final current = s.prefs.str('locale');
          return Column(
            children: [
              SearchBar(
                hintText: tr(c, 'Search languages'),
                leading: const Icon(Icons.search),
                trailing: const [Icon(Icons.language)],
                elevation: const WidgetStatePropertyAll(0),
                onChanged: (v) => set(() => query = v.trim().toLowerCase()),
              ),
              const SizedBox(height: 16),
              RadioGroup<String>(
                groupValue: current,
                onChanged: (v) => s.setPref('locale', v ?? ''),
                child: _cluster(s, [
                  for (final e in {
                    '': (
                      tr(c, 'System language'),
                      tr(c, 'Use the device language'),
                    ),
                    ..._languages,
                  }.entries)
                    if ((e.key + ' ' + e.value.$1 + ' ' + e.value.$2)
                        .toLowerCase()
                        .contains(query))
                      _row(
                        c,
                        s,
                        Icons.translate,
                        e.value.$1,
                        () => s.setPref('locale', e.key),
                        info: e.value.$2,
                        badge: e.key.isEmpty
                            ? null
                            : Text(
                                e.key.toUpperCase(),
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                        end: Radio<String>(value: e.key),
                      ),
                ]),
              ),
            ],
          );
        },
      ),
    ],
  );
}
