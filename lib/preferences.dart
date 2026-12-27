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
  'Shelves': 'Scaffali|शेल्फ़|Étagères|Estantes|Полки|Estantes|Regale|Planken',
  'Covers': 'Copertine|कवर|Couvertures|Portadas|Обложки|Capas|Cover|Omslagen',
  'List': 'Elenco|सूची|Liste|Lista|Список|Lista|Liste|Lijst',
  'Check for updates': 'Cerca aggiornamenti',
  'History options': 'Opzioni cronologia',
  'Books, annotations and speech recognition stay on this device.': 'I libri, le annotazioni e il riconoscimento vocale restano su questo dispositivo.',
  'Optional connections': 'Connessioni facoltative',
  'Update checks contact GitHub. Whisper is included in the app.': 'La ricerca di aggiornamenti contatta GitHub. Whisper è incluso nell’app.',
  'Sharing': 'Condivisione',
  'External links open in your browser. You choose where to share the app link.': 'I collegamenti esterni si aprono nel browser. Decidi tu dove condividere il link all’app.',
  'Redo stroke': 'Ripristina tratto',
  'Pencil case': 'Astuccio',
  'Margin rail': 'Barra laterale',
  'Thumb fan': 'Ventaglio',
  'Realistic tools': 'Strumenti realistici',
  'Left-handed': 'Per mancini',
  'Switch sides': 'Cambia lato',
  'Fold tools': 'Ripiega strumenti',
  'Stroke width': 'Spessore del tratto',
  'Adjust stroke width directly above the tools.':
      'Regola lo spessore sopra gli strumenti.',
  'Fold the tools into the corner.': 'Ripiega gli strumenti in un angolo.',
  'Undo stroke': 'Annulla tratto',
  'Ink color': 'Colore inchiostro',
  'Import timing JSON': 'Importa tempi da JSON',
  'Library activity': 'Attività della biblioteca',
  'All titles and background work':
      'Tutti i titoli e le attività in background',
  'Waiting for duration': 'In attesa della durata',
  'Star': 'Stella',
  'Person': 'Persona',
  'Book': 'Libro',
  'Manga': 'Manga',
  'Tag': 'Etichetta',
  'Eraser · Ink only': 'Gomma · Solo tratti',
  'Finish drawing': 'Termina disegno',
  'Width': 'Spessore',
  'Show all': 'Mostra tutto',
  'Back to Browse': 'Torna a Sfoglia',
  'Layout': 'Disposizione',
  'Word or phrase': 'Parola o frase',
  'No matching languages': 'Nessuna lingua corrispondente',
  'Remove': 'Rimuovi',
  'No bookmarks yet.': 'Nessun segnalibro.',
  'Current page': 'Pagina corrente',
  'Calculating page count…': 'Calcolo del numero di pagine…',
  'Enter a page from 1 to {count}.': 'Inserisci una pagina da 1 a {count}.',
  'Enter a positive page number.': 'Inserisci un numero di pagina positivo.',
  'Choose a whole number from 1 to {count}.':
      'Scegli un numero intero da 1 a {count}.',
  'Bookmark': 'Segnalibro',
  'Bookmark image': 'Aggiungi segnalibro all’immagine',
  'Save this page': 'Salva questa pagina',
  'Audio bookmarks': 'Segnalibri audio',
  'Single image': 'Immagine singola',
  'Dotted underlines identify estimates.':
      'Le sottolineature tratteggiate indicano le stime.',
  'Unlink audiobook': 'Scollega audiolibro',
  'Clear job history': 'Cancella cronologia attività',
  'Hidden from history': 'Nascosto dalla cronologia',
  'Storage details unavailable.': 'Dettagli sullo spazio non disponibili.',
  'No saved checkpoints.': 'Nessun punto di ripristino salvato.',
  'Some files changed or could not be counted.':
      'Alcuni file sono cambiati o non è stato possibile contarli.',
  'No imports.': 'Nessuna importazione.',
  'Choose a local copy to link its original file. Alessandria checks that both files match before removing its copy.': 'Scegli la copia locale da collegare all’originale. Alessandria verifica che i due file coincidano prima di rimuovere la copia.',
  'Keep screen on': 'Mantieni lo schermo acceso|स्क्रीन चालू रखें|Garder l’écran allumé|Mantener la pantalla encendida|Не выключать экран|Manter a tela ligada|Display eingeschaltet lassen|Scherm aanhouden',
  'While Alessandria is open. Uses more battery.':
      'Solo con Alessandria in primo piano. Consuma più batteria.',
  'Word timings': 'Tempi delle parole',
  'A light on the horizon': 'Una luce all’orizzonte',
  'System serif': 'Con grazie di sistema',
  'System sans': 'Senza grazie di sistema',
  'Monospace': 'Monospaziato',
  'Default reading font': 'Carattere predefinito per i libri',
  'Custom hex color': 'Colore esadecimale',
  'Enter six hexadecimal digits': 'Inserisci sei cifre esadecimali',
  'Six digits, for example B64F34': 'Sei cifre, ad esempio B64F34',
  'Enter six hexadecimal digits.': 'Inserisci sei cifre esadecimali.',
  'Restore default': 'Ripristina predefinito',
  'Progress': 'Avanzamento',
  'Hide keyboard': 'Nascondi tastiera',
  'No highlighted passages yet.': 'Nessun passaggio evidenziato.',
  'Select text on a page to highlight it.':
      'Seleziona il testo sulla pagina per evidenziarlo.',
  'Try a shorter phrase.': 'Prova una frase più breve.',
  'No matches for': 'Nessuna corrispondenza per',
  'No results for': 'Nessun risultato per',
  'Try a shorter title or a different author.':
      'Prova un titolo più breve o un altro autore.',
  'No favorites yet': 'Ancora nessun preferito',
  'Select the star in a title’s details to find it here.':
      'Seleziona la stella nei dettagli del libro per trovarlo qui.',
  'No recent titles': 'Nessun titolo recente',
  'Books you open will appear here.': 'I libri che apri appariranno qui.',
  'No matching books': 'Nessun libro corrispondente',
  'Try a different filter or add a book.':
      'Prova un altro filtro o aggiungi un libro.',
  'Main menu': 'Menu principale|मुख्य मेनू|Menu principal|Menú principal|Главное меню|Menu principal|Hauptmenü|Hoofdmenu',
  'Last read': 'Ultima lettura|पिछली किताब|Dernière lecture|Última lectura|Последняя книга|Última leitura|Zuletzt gelesen|Laatst gelezen',
  'Find a package': 'Cerca pacchetto',
  'No matching packages': 'Nessun pacchetto corrispondente',
  'Your library': 'La tua biblioteca',
  'Connect folder': 'Collega cartella',
  'Import settings': 'Impostazioni di importazione',
  'Bring your books, comics and audiobooks together. Choose files or connect a folder on this device.': 'Riunisci libri, fumetti e audiolibri. Scegli i file o collega una cartella su questo dispositivo.',
  'Time remaining': 'Tempo rimanente|शेष समय|Temps restant|Tiempo restante|Осталось|Tempo restante|Restzeit|Resterende tijd',
  'Total duration': 'Durata totale',
  'Switch player layout': 'Cambia vista del lettore audio',
  'Back to current line': 'Torna alla riga attuale',
  'On this device': 'Su questo dispositivo',
  'Linked book': 'Libro collegato',
  'Choose jumps': 'Scegli salti',
  'Adjust immediately': 'Regola subito',
  'Current time': 'Posizione attuale',
  'Stop audiobook?': 'Interrompere l’audiolibro?',
  'Your listening position will be saved.':
      'La posizione di ascolto verrà salvata.',
  'Image unavailable': 'Immagine non disponibile',
  'Try again': 'Riprova',
  'Check chapter openings': 'Controlla gli inizi di capitolo',
  'Only confirmed headings': 'Solo titoli confermati',
  'These choices apply only to this book.':
      'Queste scelte valgono solo per questo libro.',
  'Book heading': 'Titolo confermato',
  'Detected by text': 'Rilevato dal testo',
  'Stop playback': 'Interrompi riproduzione|चलाना बंद करें|Arrêter la lecture|Detener reproducción|Остановить|Parar reprodução|Wiedergabe stoppen|Afspelen stoppen',
  'Playback position': 'Posizione audio',
  'Create tag': 'Crea etichetta',
  'Connect a folder': 'Collega una cartella',
  'Add to library': 'Aggiungi alla biblioteca',
  'Choose files': 'Scegli file',
  'Choose folder': 'Scegli cartella',
  'Books and audio stay in the selected folder.':
      'Libri e audio restano nella cartella selezionata.',
  'Reads single files from their original location.':
      'Legge i singoli file dalla posizione originale.',
  'Saves a private copy of each file in the app.':
      'Salva una copia privata di ogni file nell’app.',
  'New files will be copied into the app.':
      'I nuovi file saranno copiati nell’app.',
  'Copy new folder books': 'Copia i nuovi libri dalle cartelle',
  'Uses extra space. This only affects new folder imports.':
      'Usa spazio aggiuntivo. Vale solo per le nuove importazioni da cartelle.',
  'Browse by': 'Sfoglia per',
  'Browse library': 'Sfoglia la biblioteca',
  'Publishers': 'Editori',
  'Publication years': 'Anni di pubblicazione',
  'Manage folders and tags': 'Gestisci cartelle ed etichette',
  'All folders': 'Tutte le cartelle',
  'Book covers': 'Copertine|किताबों के कवर|Couvertures|Portadas|Обложки|Capas|Buchcover|Boekomslagen',
  'Book file':
      'Dal libro|फ़ाइल|Fichier|Archivo|Файл|Arquivo|Buchdatei|Boekbestand',
  'Illustrated': 'Illustrate|चित्रित|Illustrées|Ilustradas|Рисунки|Ilustradas|Illustration|Illustraties',
  'Use Alessandria artwork. Covers you set yourself always take priority.': 'Usa le illustrazioni di Alessandria. Le copertine scelte da te hanno sempre la precedenza.',
  'Use the embedded cover or first page when available, then a matching folder image.': 'Usa la copertina del libro o la prima pagina, se disponibile. In alternativa usa l’immagine della cartella.',
  'Use a matching folder image first, then the embedded cover or first page.': 'Usa prima l’immagine della cartella, poi la copertina del libro o la prima pagina.',
  'Rescan a connected folder to find covers for existing titles.': 'Ripeti la scansione della cartella collegata per trovare le copertine dei titoli esistenti.',
  'Show matched images as titles': 'Mostra le copertine anche come titoli',
  'Keep previously imported cover images visible in the library.': 'Mostra in biblioteca anche le immagini di copertina importate in precedenza.',
  'Source folders': 'Cartelle di origine',
  'Add folder': 'Aggiungi cartella',
  'Rescan': 'Scansiona di nuovo',
  'Remove folder': 'Rimuovi cartella',
  'Applies to future imports only.': 'Vale solo per le importazioni future.',
  'Audiobook tools': 'Strumenti audiolibro',
  'Go to page': 'Vai alla pagina',
  'Show cover': 'Mostra copertina',
  'Show transcript': 'Mostra trascrizione',
  'Bookmark audio': 'Aggiungi segnalibro audio',
  'Link ebook': 'Collega ebook',
  'Sort library': 'Ordina la biblioteca',
  'Close search': 'Chiudi ricerca',
  'Clear search': 'Cancella ricerca',
  'Show in library': 'Mostra nella biblioteca',
  'Browse by folder or tag': 'Sfoglia per cartella o etichetta',
  'Sort': 'Ordina',
  'Recent activity': 'Attività recente',
  'Title A–Z': 'Titolo A–Z',
  'Title Z–A': 'Titolo Z–A',
  'Author A–Z': 'Autore A–Z',
  'Author Z–A': 'Autore Z–A',
  'Newest added': 'Aggiunti di recente',
  'Oldest added': 'Aggiunti da più tempo',
  'Most pages': 'Più pagine',
  'Fewest pages': 'Meno pagine',
  'Items without a page count appear last.':
      'I titoli senza numero di pagine appaiono per ultimi.',
  'Imported files': 'File importati',
  'item': 'elemento',
  'items': 'elementi',
  'Edit tag': 'Modifica etichetta',
  'Edit book details': 'Modifica dettagli del libro',
  'Publication': 'Pubblicazione',
  'Title': 'Titolo',
  'Author': 'Autore',
  'Year': 'Anno',
  'Publisher': 'Editore',
  'Editor': 'Curatore',
  'Edition': 'Edizione',
  'Printed pages': 'Pagine stampate',
  'Separate tags with commas.': 'Separa le etichette con una virgola.',
  'Tags, separated by commas': 'Etichette separate da virgole',
  'Enter a positive number': 'Inserisci un numero positivo',
  'Enter a title': 'Inserisci un titolo',
  'Required': 'Obbligatorio',
  'The player uses timed transcript lines for Phrase. Word and Page require Read along. Without matching text, the player uses a time step.': 'Il lettore audio usa le righe della trascrizione per Frase. Parola e Pagina richiedono la lettura sincronizzata. Senza testo corrispondente si usa un intervallo di tempo.',
  'Choose a title': 'Scegli un titolo',
  'Save changes': 'Salva modifiche',
  'Tag name': 'Nome etichetta',
  'To reread': 'Da rileggere',
  'Icon': 'Icona',
  'No authors yet': 'Nessun autore',
  'No series yet': 'Nessuna serie',
  'No publishers yet': 'Nessun editore',
  'No publication years yet': 'Nessun anno di pubblicazione',
  'No tags yet': 'Nessuna etichetta',
  'Create a tag and assign it to titles in Edit details.':
      'Crea un’etichetta e assegnala ai libri modificandone i dettagli.',
  'Add an author in book details to group titles by writer.':
      'Aggiungi l’autore nei dettagli del libro per raggruppare i titoli.',
  'Add a series in book details to group related volumes.':
      'Aggiungi la serie nei dettagli del libro per raggruppare i volumi.',
  'Add the publication year in book details. The import date is separate.': 'Aggiungi l’anno di pubblicazione nei dettagli del libro. La data di importazione è distinta.',
  'Add the publisher in book details to start this list.':
      'Aggiungi l’editore nei dettagli del libro per iniziare questo elenco.',
  'Select one or more files. Single files use the original where possible. Archives and image sets are copied.': 'Seleziona uno o più file. Quando possibile, i singoli file restano nella posizione originale. Gli archivi e le raccolte di immagini vengono copiati.',
  'Select one or more files. Alessandria saves private copies and leaves your originals in place.': 'Seleziona uno o più file. Alessandria salva copie private e lascia gli originali dove sono.',
  'Alessandria keeps access to this folder and scans its subfolders.': 'Alessandria mantiene l’accesso a questa cartella e ne esamina le sottocartelle.',
  'New titles are copied into the app.':
      'I nuovi titoli vengono copiati nell’app.',
  'Books stay in the original folder.':
      'I libri restano nella cartella originale.',
  'Choose a cover': 'Scegli una copertina',
  'Choose image': 'Scegli immagine',
  'Choose JSON file': 'Scegli file JSON',
  'Share app link': 'Condividi il link dell’app',
  'Share link': 'Condividi link',
  'Choose a recipient in Android. Only this link will be shared.':
      'Scegli un destinatario in Android. Verrà condiviso solo questo link.',
  'Select an image for “{title}”. Review it before replacing the current cover.': 'Scegli un’immagine per “{title}”. Controllala prima di sostituire la copertina attuale.',
  'Choose a timing JSON file for “{title}”. Make sure the edition and recording match.': 'Scegli un file JSON con i tempi per “{title}”. Controlla che l’edizione e la registrazione corrispondano.',
  'Remove folder?': 'Rimuovere la cartella?',
  'These titles will be hidden. Your original files stay on the device.': 'Questi titoli verranno nascosti. I file originali resteranno sul dispositivo.',
  'Use this layout': 'Usa questa disposizione',
  'Back to choices': 'Torna alle opzioni',
  'Keep the cover and reading position in view.':
      'Mostra la copertina e la posizione di lettura.',
  'Make more room for recently opened titles.':
      'Lascia più spazio ai titoli aperti di recente.',
  'Keep playback within reach and leave room for the page.':
      'Tieni i comandi a portata di mano e lascia spazio alla pagina.',
  'Show speed, skip and seek while reading.':
      'Mostra velocità, salti e posizione durante la lettura.',
  'Show jumps and timing details beside the current passage.':
      'Mostra i salti e i tempi accanto al brano attuale.',
  'Keep drawing tools within thumb reach.':
      'Tieni gli strumenti a portata di pollice.',
  'Leave the lower part of the page clear for your hand.':
      'Lascia libera la parte inferiore della pagina per appoggiare la mano.',
  'Focus on the cover and playback controls.':
      'Metti in primo piano la copertina e i comandi di riproduzione.',
  'Keep bookmarks, the linked book and transcription in view.':
      'Mostra segnalibri, libro collegato e trascrizione.',
  'Personalize screens': 'Personalizza schermate',
  'Screen': 'Schermata',
  'Resume card': 'Scheda ripresa',
  'Browse shortcuts': 'Scorciatoie di esplorazione',
  'Library tools': 'Strumenti della biblioteca',
  'Title shortcuts': 'Scorciatoie del titolo',
  'EPUB reader': 'Lettore EPUB',
  'Image reader': 'Lettore immagini',
  'Favorite tools': 'Strumenti preferiti',
  'Listening tools': 'Strumenti di ascolto',
  'Settings shortcuts': 'Scorciatoie delle impostazioni',
  'Data shortcuts': 'Scorciatoie dati',
  'Information': 'Informazioni',
  'Select another shortcut first.': 'Scegli prima un’altra scorciatoia.',
  'Two selected · Remove one to swap.':
      'Due selezionate · Rimuovine una per cambiarla.',
  'Choose one or two.': 'Scegli una o due opzioni.',
  'Compact': 'Compatto',
  'Surfaces': 'Superfici',
  'Sage': 'Salvia',
  'Rust': 'Terracotta',
  'Indigo': 'Indaco',
  'Theme': 'Tema',
  'Reset this screen': 'Ripristina questa schermata',
  'Compare layouts': 'Confronta disposizioni',
  'Reading card': 'Scheda di lettura',
  'Compact resume': 'Ripresa compatta',
  'Full controls': 'Controlli completi',
  'Bottom tray': 'Barra in basso',
  'Top tray': 'Barra in alto',
  'Cover and controls': 'Copertina e comandi',
  'Use flat surfaces and hide decorative artwork.':
      'Usa superfici piatte e nascondi le decorazioni.',
  'Full 3D and Android dialogs keep their own controls.':
      'La vista Full 3D e le finestre di Android conservano i propri comandi.',
  'Read': 'Leggi|पढ़ें|Lire|Leer|Читать|Ler|Lesen|Lezen',
  'Bookmarks': 'Segnalibri|बुकमार्क|Signets|Marcadores|Закладки|Marcadores|Lesezeichen|Bladwijzers',
  'Details': 'Dettagli',
  'Authors': 'Autori',
  'Folders': 'Cartelle',
  'Series': 'Serie',
  'Tags': 'Etichette',
  'Add files': 'Aggiungi file',
  'New tag': 'Nuova etichetta',
  'Folder': 'Cartella|फ़ोल्डर|Dossier|Carpeta|Папка|Pasta|Ordner|Map',
  'Highlights': 'Evidenziazioni',
  'Notes': 'Note',
  'Find': 'Cerca',
  'Draw': 'Disegna',
  'Pages': 'Pagine',
  'Fit': 'Adatta',
  'Full screen': 'Schermo intero',
  'Speed': 'Velocità',
  'Transcript': 'Trascrizione',
  'Storage': 'Archiviazione',
  'Font': 'Carattere',
  'Formats': 'Formati',
  'Device': 'Dispositivo',
  'Licenses': 'Licenze',
  'Drawing': 'Disegno',
  'Manage library': 'Gestisci biblioteca',
  'Preview': 'Anteprima',
  'Verified': 'Verificato',
  'Estimated': 'Stimato',
  'Shortcuts and layouts': 'Scorciatoie e disposizioni',
  'Resume': 'Riprendi',
  'Reader illustrations': 'Illustrazioni di lettura',
  'Plain paper': 'Pagina semplice',
  'Illustrations frame the book’s own chapter headings.':
      'Le illustrazioni accompagnano i titoli dei capitoli del libro.',
  'Choose another step before removing this one.':
      'Scegli un’altra unità prima di togliere questa.',
  'Page appearance': 'Aspetto della pagina',
  'A small light appeared beyond the dunes.':
      'Oltre le dune apparve una piccola luce.',
  'Text size': 'Dimensione testo',
  'Smaller': 'Riduci',
  'Larger': 'Ingrandisci',
  'Line spacing': 'Interlinea',
  'Tight': 'Stretta',
  'Wide': 'Ampia',
  'Side margins': 'Margini laterali',
  'Top and bottom margins': 'Margini verticali',
  'Defaults': 'Ripristina',
  'Serif': 'Grazie',
  'Sans': 'Senza grazie',
  'Opening': 'Apertura di',
  'Restoring your reading position': 'Ripristino della posizione di lettura',
  'Library and support': 'Biblioteca e assistenza',
  'No background jobs': 'Nessuna attività in corso',
  'Background jobs': 'Attività in corso',
  'Last opened': 'Ultimo aperto',
  'See list': 'Mostra elenco',
  'Not started': 'Da iniziare',
  'Image': 'Immagine',
  'Linked': 'Collegato',
  'Fit width': 'Larghezza',
  'Fit page': 'Pagina intera',
  'Two pages': 'Due pagine',
  'Read and annotate': 'Lettura e note',
  'Read along': 'Lettura con audio',
  'Image tools': 'Strumenti immagine',
  'More actions': 'Altre azioni',
  'Exit full screen': 'Esci da schermo intero',
  'Image fit': 'Adatta immagine',
  'Image bookmark': 'Segnalibro immagine',
  'Annotate': 'Annota',
  'Pages and bookmarks': 'Pagine e segnalibri',
  'Edit section text': 'Modifica testo',
  'Changes this section locally': 'Le modifiche restano su questo dispositivo',
  'Link an audiobook': 'Collega un audiolibro',
  'Import word timings': 'Importa i tempi delle parole',
  'Customize jumps': 'Personalizza i salti',
  'Standard controls': 'Comandi estesi',
  'Choose up to two time steps and two text steps.': 'Scegli fino a due intervalli di tempo e due unità di testo.|समय और पाठ के दो-दो चरण चुनें।|Choisissez jusqu’à deux durées et deux unités de texte.|Elige hasta dos intervalos y dos unidades de texto.|Выберите до двух интервалов и двух единиц текста.|Escolha até dois intervalos e duas unidades de texto.|Bis zu zwei Zeitintervalle und zwei Texteinheiten auswählen.|Kies maximaal twee tijdstappen en twee teksteenheden.',
  'Split controls': 'Pulsanti divisi|विभाजित बटन|Boutons divisés|Botones divididos|Раздельные кнопки|Botões divididos|Geteilte Tasten|Gesplitste knoppen',
  'Precision': 'Precisione',
  'Quiet dock': 'Comandi compatti',
  'Start folded': 'Avvia ridotto',
  'Line': 'Riga',
  'App theme': 'Tema dell’app',
  'Draw on page': 'Disegna sulla pagina',
  'Jumps': 'Salti',
  'Time step': 'Intervallo di tempo',
  'Text steps': 'Salti nel testo',
  'Select up to two steps, in time or text.':
      'Scegli fino a due salti, in tempo o nel testo.',
  'Remove one step to change the pair.':
      'Deseleziona un salto per cambiare la coppia.',
  'Use compact controls with one step': 'Comandi compatti con un solo salto',
  'When one step is selected, use a single row.':
      'Con un solo salto, mostra i comandi su una riga.',
  'Choose time or text.': 'Scegli tempo o testo.',
  'Word': 'Parola|शब्द|Mot|Palabra|Слово|Palavra|Wort|Woord',
  'Phrase': 'Frase|वाक्य|Phrase|Frase|Фраза|Frase|Satz|Zin',
  'Time': 'Tempo|समय|Durée|Tiempo|Время|Tempo|Zeit|Tijd',
  'Text': 'Testo|पाठ|Texte|Texto|Текст|Texto|Text|Tekst',
  'Transcription': 'Trascrizione',
  'Play': 'Riproduci',
  'Pause': 'Pausa',
  'Playback speed': 'Velocità di ascolto',
  'speed': 'velocità',
  'Normal': 'Normale',
  'Previous page': 'Pagina precedente',
  'Next page': 'Pagina successiva',
  'Back by': 'Indietro di',
  'Forward by': 'Avanti di',
  'Expand audio': 'Espandi audio',
  'Collapse audio': 'Riduci audio',
  'Fine seek': 'Posizione precisa',
  'Follow narration': 'Segui la voce',
  'Earlier lines': 'Righe precedenti',
  'Later lines': 'Righe successive',
  'Play from this passage': 'Ascolta da qui',
  'Repeat phrase': 'Ripeti frase',
  'Play from this word': 'Ascolta da questa parola',
  'Highlight phrase': 'Evidenzia frase',
  'Hold a word to repeat or highlight its phrase. Double-tap to play from there.': 'Tieni premuta una parola per ripetere o evidenziare la frase. Tocca due volte per ascoltare da lì.',
  'End repeat': 'Fine ripetizione',
  'Estimated timing': 'Tempo stimato',
  'Words need verified timings. Dotted underlines indicate estimates.': 'I salti di parola richiedono tempi verificati. La sottolineatura tratteggiata indica una stima.',
  'Text jumps need word timings.':
      'Per i salti nel testo servono i tempi delle parole.',
  'Page jumps are available after pagination.':
      'I salti di pagina saranno disponibili al termine del conteggio.',
  'Duration pending': 'Durata in attesa',
  'No transcript yet': 'Trascrizione non ancora disponibile',
  'Pause transcription': 'Sospendi trascrizione',
  'Resume transcription': 'Riprendi trascrizione',
  'Transcribe on device': 'Trascrivi sul dispositivo',
  'Transcription paused': 'Trascrizione sospesa',
  'Appearance': 'Aspetto',
  'Drawing tools': 'Strumenti di disegno',
  'Reading tools': 'Strumenti di lettura',
  'Hide controls': 'Nascondi comandi',
  'Add bookmark': 'Aggiungi segnalibro',
  'Undo': 'Annulla|पहले जैसा करें|Annuler|Deshacer|Отменить|Desfazer|Rückgängig|Ongedaan maken',
  'Remove bookmark': 'Rimuovi segnalibro',
  'Calculating pages': 'Conteggio pagine',
  'Section': 'Sezione',
  'Chapter': 'Capitolo',
  'Go to time': 'Vai al tempo',
  'Enter a time within this recording.':
      'Inserisci un tempo nella durata della registrazione.',
  'Seeking is unavailable until the duration is known. Your listening position is unchanged.': 'Potrai spostarti quando sarà disponibile la durata. La posizione di ascolto rimane invariata.',
  'Adjustments take effect immediately.':
      'Le regolazioni hanno effetto immediato.',
  'Go': 'Vai',
  'Cancel': 'Annulla',
  'result': 'risultato',
  'Current timing mode': 'Modalità di sincronizzazione attuale',
  'Activity': 'Attività|गतिविधि|Activité|Actividad|Активность|Atividade|Aktivität|Activiteit',
  'Add':
      'Aggiungi|जोड़ें|Ajouter|Añadir|Добавить|Adicionar|Hinzufügen|Toevoegen',
  'Browse': 'Sfoglia|ब्राउज़ करें|Parcourir|Explorar|Обзор|Explorar|Durchsuchen|Bladeren',
  'Search library': 'Cerca nella biblioteca|लाइब्रेरी में खोजें|Rechercher dans la bibliothèque|Buscar en la biblioteca|Поиск по библиотеке|Pesquisar na biblioteca|Bibliothek durchsuchen|Bibliotheek doorzoeken',
  'More': 'Altro|और|Plus|Más|Ещё|Mais|Mehr|Meer',
  'Recent': 'Recenti|हाल के|Récents|Recientes|Недавние|Recentes|Zuletzt|Recent',
  'Favorites': 'Preferiti|पसंदीदा|Favoris|Favoritos|Избранное|Favoritos|Favoriten|Favorieten',
  'Images':
      'Immagini|चित्र|Images|Imágenes|Изображения|Imagens|Bilder|Afbeeldingen',
  'Audio': 'Audio|ऑडियो|Audio|Audio|Аудио|Áudio|Audio|Audio',
  'Reading defaults': 'Preferenze di lettura',
  'Reading history': 'Cronologia di lettura',
  'Audiobook': 'Audiolibro',
  'Linked audiobook': 'Audiolibro collegato',
  'Book details': 'Dettagli del libro',
  'Image details': 'Dettagli dell’immagine',
  'Link an ebook': 'Collega un ebook',
  'Linked ebook': 'Ebook collegato',
  'Read along while listening': 'Segui il testo mentre ascolti',
  'Original file': 'File originale',
  'Private copy': 'Copia privata',
  'Remove from library': 'Rimuovi dalla raccolta',
  'Saved': 'Salvato',
  'Favorite': 'Preferito',
  'Cover': 'Copertina',
  'Edit': 'Modifica',
  'Paused': 'In pausa',
  'Playing': 'In riproduzione',
  'Linked audio': 'Audio collegato',
  'Continue': 'Continua|जारी रखें|Continuer|Continuar|Продолжить|Continuar|Weiter|Verder',
  'Last page': 'Ultima pagina|अंतिम पृष्ठ|Dernière page|Última página|Последняя|Última página|Letzte Seite|Laatste pagina',
  'Continue reading': 'Continua a leggere',
  'Open last page': 'Apri l’ultima pagina',
  'Start reading': 'Inizia a leggere',
  'Listen': 'Ascolta|सुनें|Écouter|Escuchar|Слушать|Ouvir|Hören|Luister',
  'Open player': 'Apri il lettore audio',
  'Open linked reader': 'Apri il libro collegato',
  'View image': 'Apri immagine',
  'Done': 'Fine',
  'Pen': 'Penna',
  'Pencil': 'Matita',
  'Eraser': 'Gomma',
  'Marker': 'Evidenziatore',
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
  'Books': 'Libri|किताबें|Livres|Libros|Книги|Livros|Bücher|Boeken',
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
  'Page': 'Pagina|पृष्ठ|Page|Página|Страница|Página|Seite|Pagina',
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
  'Matching ahead': 'Sincronizzo',
  'Transcribing': 'Trascrizione in corso',
  'Finding the first spoken passage…': 'Cerco il primo brano narrato…',
  'Clear filters': 'Cancella filtri',
  'Choose an audiobook': 'Scegli un audiolibro',
  'Checking audio…': 'Verifica dell’audio…',
  'Finding the selected word…': 'Cerco la parola selezionata…',
  'Waiting for device resources': 'In attesa di risorse disponibili',
  'Play now': 'Riproduci ora',
  'Listen only': 'Solo audio',
  'Paused · No verified timing': 'In pausa · Sincronizzazione non verificata',
  'Check short clips during linked reading, even when transcription is paused.': 'Verifica brevi brani durante la lettura anche se la trascrizione è in pausa.',
  'Paused · Matching audio…': 'In pausa · Sincronizzazione…',
  'Could not match this passage.':
      'Non ho trovato questo brano. Audio in pausa.',
  'Could not verify this word.':
      'Non ho trovato la parola nella registrazione.',
  'Alignment model unavailable.': 'Modello di allineamento non disponibile.',
  'Word synchronization': 'Sincronizzazione delle parole',
  'Forced alignment': 'Allineamento forzato',
  'Standard timing': 'Sincronizzazione standard',
  'Whisper Tiny is included and works on this device.': 'Whisper Tiny è incluso nell’app e funziona sul dispositivo.',
  'Word highlighting': 'Evidenziazione delle parole',
  'Verified word': 'Parola verificata',
  'Estimated word': 'Parola stimata',
  'Optional alignment': 'Allineamento facoltativo',
  'Use the audio to time the printed words.':
      'Usa l’audio per sincronizzare le parole del testo.',
  'Removing model…': 'Rimozione del modello…',
  'Remove alignment model': 'Rimuovi il modello di allineamento',
  'Remove alignment model?': 'Rimuovere il modello di allineamento?',
  'Your books, transcripts and corrections will stay on this device.':
      'Libri, trascrizioni e correzioni rimarranno sul dispositivo.',
  'Could not remove the model.': 'Impossibile rimuovere il modello.',
  'Enable transcription for new alignment work.':
      'Attiva la trascrizione per allineare nuovi passaggi.',
  'Alignment runs on this device alongside transcription. It needs extra memory. Turn it off to use the original word timings.': 'L’allineamento avviene sul dispositivo durante la trascrizione e richiede memoria aggiuntiva. Disattivalo per tornare alla sincronizzazione originale.',
  'Check now': 'Controlla ora',
  'Automatic updates': 'Aggiornamenti automatici',
  'Include prereleases': 'Includi versioni preliminari',
  'Storage on this device': 'Spazio su questo dispositivo',
  'Keep local copies of new folder books': 'Copia i nuovi libri dalle cartelle',
  'Clear temporary files': 'Elimina file temporanei',
  'Checkpoints': 'Punti di ripresa trascrizione',
  'Check daily and tell me when an update is available.':
      'Controlla ogni giorno e avvisami se è disponibile un aggiornamento.',
  'Update available': 'Aggiornamento disponibile',
  'Alessandria {version} is ready to download.':
      'Puoi scaricare Alessandria {version}.',
  'Later': 'Più tardi',
  'View updates': 'Vai agli aggiornamenti',
  'Stop for an update?': 'Interrompere le attività per aggiornare?',
  'We’ll check first. Only if an update is ready, Alessandria will take these steps.': 'Alessandria eseguirà queste operazioni solo se trova un aggiornamento pronto da scaricare.',
  'Stop playback and save your position.':
      'Fermare la riproduzione e salvare la posizione.',
  'Pause transcription and keep its progress.':
      'Sospendere la trascrizione e salvare i progressi.',
  'Finish the current import item and keep completed books.':
      'Terminare l’elemento in corso e conservare i libri già importati.',
  'Save and close the open book.': 'Salvare e chiudere il libro aperto.',
  'Stop and update': 'Interrompi e aggiorna',
  'Saving progress…': 'Salvataggio in corso…',
  'Active tasks changed. Check again.':
      'Le attività sono cambiate. Controlla di nuovo.',
  'Could not save progress. Update stopped.':
      'Salvataggio non riuscito. Aggiornamento interrotto.',
  'Checking GitHub…': 'Ricerca su GitHub…',
  'Installed version': 'Versione installata',
  'Download and install': 'Scarica e installa',
  'Downloading': 'Download in corso',
  'Allow updates in Android to continue.':
      'Autorizza gli aggiornamenti in Android per continuare.',
  'Verifying download…': 'Verifica del download…',
  'Preparing installation…': 'Preparazione dell’installazione…',
  'Reconnecting…': 'Riconnessione…',
  'Pausing update…': 'Sospensione in corso…',
  'Update paused. Resume when the reader is idle.':
      'Aggiornamento sospeso. Riprendi quando il lettore è libero.',
  'Could not check GitHub': 'Impossibile contattare GitHub',
  'Up to date': 'App aggiornata',
  'Sent to Android for installation.':
      'Aggiornamento inviato ad Android per l’installazione.',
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

Future<void> _page(
  BuildContext context,
  Session s,
  String name,
  List<Widget> Function(BuildContext) body, {
  _Area? area,
  WidgetBuilder? footer,
}) => _scrollPage(
  context,
  s,
  name,
  (c) => ListView(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
    children: body(c),
  ),
  area: area,
  footer: footer,
);

Future<void> _scrollPage(
  BuildContext context,
  Session s,
  String name,
  Widget Function(BuildContext) body, {
  _Area? area,
  WidgetBuilder? footer,
}) {
  final scope = area ?? _ScreenStyle.of(context)?.area;
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ListenableBuilder(
        listenable: Listenable.merge([s, s.update]),
        builder: (_, _) => _Surface(
          s,
          scope,
          (c) => Scaffold(
            bottomNavigationBar: footer == null
                ? null
                : _pinnedFooter(c, footer(c)),
            appBar: _pageBar(
              c,
              tr(c, name),
              style:
                  const {
                    'Themes',
                    'Imports',
                    'Reader illustrations',
                    'Updates',
                    'Import settings',
                    'Format groups',
                  }.contains(name)
                  ? displayType(c, 30)
                  : Theme.of(c).textTheme.titleLargeEmphasized,
            ),
            body: SafeArea(
              top: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 580),
                  child: body(c),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

Widget _cluster(Session s, List<Widget> rows, {bool pill = false}) => Builder(
  builder: (c) => Padding(
    padding: EdgeInsets.only(bottom: _dense(c) ? 10 : 16),
    child: Column(
      children: [
        for (int i = 0; i < rows.length; i++)
          if (_plain(c)) ...[
            rows[i],
            if (i < rows.length - 1) const Divider(height: 1),
          ] else
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 3),
              child: ClipRRect(
                borderRadius: _corners(
                  _radius(s) * (pill ? 1 : .8),
                  i,
                  rows.length,
                ),
                child: rows[i],
              ),
            ),
      ],
    ),
  ),
);
BorderRadius _corners(double radius, int i, int count) => BorderRadius.vertical(
  top: Radius.circular(i == 0 ? radius : radius * 5 / 24),
  bottom: Radius.circular(i + 1 == count ? radius : radius * 5 / 24),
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
  final scheme = colors(c), compact = _dense(c);
  final accent = primary ? scheme.onPrimary : scheme.primary;
  return Material(
    color: primary ? scheme.primary : scheme.surfaceContainer,
    child: ListTile(
      horizontalTitleGap: 12,
      contentPadding: EdgeInsets.only(left: compact ? 10 : 14, right: 16),
      minTileHeight: compact ? 52 : 62,
      minVerticalPadding: compact ? 4 : 8,
      leading: badge ?? Icon(icon, color: accent),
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
  final compact = _dense(c), scheme = colors(c);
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
      secondary: Icon(icon, color: scheme.primary),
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
        _destinations(c, s, [
          (
            _Pin.themes.icon,
            'Themes',
            () => themes(c, s),
            '${_paletteName(c, s)} · $mode',
          ),
          (
            Icons.dashboard_customize_outlined,
            'Personalize screens',
            () => _personalize(c, s),
            tr(c, 'Shortcuts and layouts'),
          ),
        ]),
        _cluster(s, [
          _row(
            c,
            s,
            Icons.landscape_outlined,
            'Reader illustrations',
            () => _illustrationPicker(c, s),
            info: _showDunes(s) ? 'Dune' : tr(c, 'Plain paper'),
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
            () => _editRadius(c, s),
            info: '${_radius(s).round()} dp',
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
void _editRadius(BuildContext c, Session s) {
  var radius = _radius(s).clamp(0, 36).toDouble();
  late StateSetter updatePreview;
  sheet<void>(
    c,
    'Card corners',
    (ctx) => [
      Builder(
        builder: (c) {
          final cs = colors(c);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (int i = 0; i < 2; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Material(
                    borderRadius: _corners(radius, i, 2),
                    color: cs.surfaceContainerHigh,
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 5,
                      ),
                      leading: Icon(
                        i == 0
                            ? Icons.menu_book_outlined
                            : Icons.folder_outlined,
                        color: cs.primary,
                      ),
                      title: Text(tr(c, i == 0 ? 'Books' : 'Folders')),
                    ),
                  ),
                ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Slider(
                      value: radius,
                      max: 36,
                      divisions: 18,
                      label: '${radius.round()} dp',
                      semanticFormatterCallback: (n) => '${n.round()} dp',
                      onChanged: (v) => updatePreview(() => radius = v),
                      onChangeEnd: (v) =>
                          s.setPref('radius', v.roundToDouble()),
                    ),
                  ),
                  Text(
                    '${radius.round()} dp',
                    style: Theme.of(c).textTheme.titleMedium,
                  ),
                  const SizedBox(width: 12),
                ],
              ),
              Center(
                child: TextButton.icon(
                  onPressed: () {
                    updatePreview(() => radius = 30);
                    s.setPref('radius', radius);
                  },
                  icon: const Icon(Icons.restart_alt_rounded),
                  label: Text(tr(c, 'Restore default')),
                ),
              ),
            ],
          );
        },
      ),
    ],
    liveSurface: (body) => StatefulBuilder(
      builder: (ctx, set) {
        updatePreview = set;
        final data = themeFor({
          ...s.prefs,
          'radius': radius,
        }, Theme.of(ctx).brightness == Brightness.dark);
        return Theme(
          data: data,
          child: Material(
            key: const ValueKey('corner-surface'),
            color: data.colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.vertical(top: Radius.circular(radius)),
            clipBehavior: Clip.antiAlias,
            animationDuration: _motion(ctx, 90),
            child: Builder(builder: body),
          ),
        );
      },
    ),
  );
}

void _font(BuildContext c, Session s) {
  const families = {
    'Instrument Serif': 'Instrument Serif',
    'DM Sans': 'DM Sans',
    'serif': 'System serif',
    'sans-serif': 'System sans',
    'monospace': 'Monospace',
  };
  final font = s.prefs.str('bookFont', 'serif');
  sheet<void>(
    c,
    'Reading font',
    (ctx) => [
      Builder(
        builder: (c) {
          final cs = colors(c);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Material(
                borderRadius: BorderRadius.circular(_radius(s) * .7),
                color: cs.surfaceContainerHigh,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                  child: AnimatedSwitcher(
                    duration: _motion(c, 180),
                    child: Text(
                      tr(c, 'A light on the horizon'),
                      key: ValueKey(font),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: font,
                        fontSize: font == 'Instrument Serif' ? 31 : 23,
                        height: 1.28,
                        color: cs.onSurface,
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 14, 6, 12),
                child: Text(
                  tr(c, 'Default reading font'),
                  style: Theme.of(c).textTheme.bodySmall
                      ?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
              RadioGroup<String>(
                groupValue: font,
                onChanged: (v) {
                  if (v == null) return;
                  if (font != v) s.setPref('bookFont', v);
                  Navigator.pop(c);
                },
                child: group(c, [
                  for (final item in families.entries)
                    RadioListTile<String>(
                      controlAffinity: ListTileControlAffinity.trailing,
                      selected: font == item.key,
                      title: Text(
                        tr(c, item.value),
                        style: TextStyle(
                          fontFamily: item.key,
                          fontSize: item.key == 'Instrument Serif' ? 23 : 17,
                        ),
                      ),
                      value: item.key,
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

void themes(BuildContext context, Session s) => _page(context, s, 'Themes', (
  c,
) {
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
  final example = s.recent.firstOrNull;
  return [
    _feature(
      c,
      s,
      Row(
        children: [
          if (example != null)
            SizedBox(width: 64, height: 94, child: Cover(s, example, radius: 8))
          else
            Container(
              width: 64,
              height: 90,
              decoration: BoxDecoration(
                color: scheme.primary,
                borderRadius: BorderRadius.circular(_corner(context, 9)),
              ),
              child: Icon(
                Icons.auto_stories_outlined,
                size: 32,
                color: scheme.onPrimary,
              ),
            ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_paletteName(c, s)} · ${tr(c, mode)}',
                  style: Theme.of(c).textTheme.labelLarge,
                ),
                Text(
                  example?.str('title') ?? 'Alessandria',
                  style: displayType(c, 28),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final tone in [
                      scheme.primary,
                      scheme.secondary,
                      scheme.tertiary,
                      scheme.surface,
                    ])
                      DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: tone,
                          border: Border.all(color: scheme.outlineVariant),
                        ),
                        child: const SizedBox.square(dimension: 24),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    ),
    const SizedBox(height: 18),
    Card.filled(
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(_radius(s)),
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
                        borderRadius: BorderRadius.circular(
                          _corner(context, 15),
                        ),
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
          shape: MaterialShapeBorder(
            shape: selected
                ? MaterialShapes.cookie9Sided
                : MaterialShapes.circle,
          ),
          fixedSize: const Size.square(54),
          minimumSize: const Size.square(54),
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
            if (selected)
              Center(
                child: CircleAvatar(
                  radius: 12,
                  backgroundColor: colors(c).primaryContainer,
                  foregroundColor: colors(c).onPrimaryContainer,
                  child: const Icon(Icons.check_rounded, size: 17),
                ),
              )
            else if (custom || name == "System colors")
              Center(
                child: CircleAvatar(
                  radius: 12,
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black,
                  child: Icon(
                    custom ? Icons.colorize : Icons.auto_awesome,
                    size: 15,
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

void _customColor(BuildContext c, Session s) {
  final initial = customSeed(s.prefs).toARGB32().toRadixString(16).substring(2);
  var hex = initial;
  void choose(String code) {
    if (!RegExp(r'^[\da-fA-F]{6}$').hasMatch(code)) return;
    final value = int.parse('ff$code', radix: 16);
    if (value != s.prefs['custom']) s.setPref('custom', value);
    if (s.prefs['palette'] != 'Custom color')
      s.setPref('palette', 'Custom color');
  }

  sheet<void>(
    c,
    'Custom color',
    (ctx) => [
      StatefulBuilder(
        builder: (c, set) {
          final valid = RegExp(r'^[\da-fA-F]{6}$').hasMatch(hex);
          final cs = colors(c);
          final shade = valid
              ? Color(int.parse('ff$hex', radix: 16))
              : customSeed(s.prefs);
          final sample = ColorScheme.fromSeed(
            seedColor: shade,
            brightness: cs.brightness,
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // A stored custom color stays selectable without retyping the code.
              Material(
                color: sample.primaryContainer,
                clipBehavior: Clip.antiAlias,
                borderRadius: BorderRadius.circular(_radius(s) * .7),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  leading: CircleAvatar(backgroundColor: shade),
                  title: Text(
                    'Alessandria',
                    style: displayType(
                      c,
                      27,
                    ).copyWith(color: sample.onPrimaryContainer),
                  ),
                  subtitle: Text(
                    '#${shade.toARGB32().toRadixString(16).substring(2).toUpperCase()}',
                    style: TextStyle(color: sample.onPrimaryContainer),
                  ),
                  trailing: Icon(
                    s.prefs['palette'] == 'Custom color' && valid
                        ? Icons.check_circle_rounded
                        : Icons.palette_outlined,
                    color: sample.primary,
                  ),
                  onTap: valid
                      ? () {
                          choose(hex);
                          Navigator.pop(c);
                        }
                      : null,
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                initialValue: initial,
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  prefixText: '#',
                  helperText: 'RRGGBB · 244D40',
                  labelText: tr(c, 'Custom hex color'),
                  errorText: valid
                      ? null
                      : tr(c, 'Enter six hexadecimal digits'),
                ),
                onChanged: (v) {
                  set(() => hex = v.trim().replaceFirst(RegExp(r'^#'), ''));
                  choose(hex);
                },
                onFieldSubmitted: (_) {
                  if (valid) {
                    choose(hex);
                    Navigator.pop(c);
                  }
                },
              ),
            ],
          );
        },
      ),
    ],
    listen: s,
    area: _Area.settings,
  );
}

String _deviceLanguage(BuildContext c) {
  final locale = View.of(c).platformDispatcher.locale;
  return _languages[locale.languageCode]?.$1 ?? _languages['en']!.$1;
}

void languages(BuildContext context, Session s) {
  String query = '';
  _scrollPage(
    context,
    s,
    'Language',
    (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: StatefulBuilder(
        builder: (c, set) {
          final current = s.prefs.str('locale');
          final languages =
              {
                    '': (tr(c, 'System language'), _deviceLanguage(c)),
                    ..._languages,
                  }.entries
                  .where(
                    (e) => '${e.key} ${e.value.$1} ${e.value.$2}'
                        .toLowerCase()
                        .contains(query),
                  )
                  .toList();
          return Column(
            children: [
              SearchBar(
                hintText: tr(
                  c,
                  MediaQuery.textScalerOf(c).scale(16) > 23
                      ? 'Search'
                      : 'Search languages',
                ),
                leading: const Icon(Icons.search),
                trailing: const [Icon(Icons.language)],
                elevation: const WidgetStatePropertyAll(0),
                onChanged: (v) => set(() => query = v.trim().toLowerCase()),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: ListView(
                  key: ValueKey(query),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.only(bottom: 24),
                  children: [
                    if (languages.isEmpty)
                      Text(
                        tr(c, 'No matching languages'),
                        textAlign: TextAlign.center,
                      )
                    else
                      RadioGroup<String>(
                        groupValue: current,
                        onChanged: (v) => s.setPref('locale', v ?? ''),
                        child: group(c, [
                          for (final e in languages)
                            RadioListTile<String>(
                              value: e.key,
                              title: Text(e.value.$1),
                              subtitle: Text(e.value.$2),
                              secondary: e.key.isEmpty
                                  ? const Icon(Icons.language)
                                  : Text(
                                      e.key.toUpperCase(),
                                      style: Theme.of(c).textTheme.labelLarge,
                                    ),
                            ),
                        ], divided: true),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}
