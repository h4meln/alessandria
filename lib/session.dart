part of 'main.dart';

typedef Data = Map<String, dynamic>;

extension Fields on Data {
  String str(String key, [String fallback = '']) =>
      this[key]?.toString() ?? fallback;
  int integer(String key, [int fallback = 0]) =>
      (this[key] as num?)?.toInt() ?? fallback;
  double number(String key, [double fallback = 0]) =>
      (this[key] as num?)?.toDouble() ?? fallback;
  bool flag(String key) => this[key] == true;
  List items(String key) => this[key] as List? ?? const [];
  List<Data> rows(String key) => items(key).cast<Data>();
}

abstract class Session extends ChangeNotifier {
  Session({this.channel = const MethodChannel('alessandria/reader')}) {
    channel.setMethodCallHandler(receive);
  }
  final MethodChannel channel;
  final sleepUntil = ValueNotifier<DateTime?>(null);
  Timer? _sleepTimer;
  double? sleepBoundary;
  String? _sleepId;
  void pauseAtChapterEnd(double end) {
    sleepAfter(null);
    _sleepId = audio.value['id'];
    sleepBoundary = end;
    audio.addListener(_checkBoundary);
    sleepUntil.value = DateTime.now().add(
      Duration(
        seconds:
            ((end - audio.value.number('time')) / audio.value.number('rate', 1))
                .ceil(),
      ),
    );
  }

  void _checkBoundary() {
    final a = audio.value, end = sleepBoundary;
    if (end == null) return;
    if (a['id'] != _sleepId) {
      sleepAfter(null);
      return;
    }
    if (a.number('time') >= end && !a.flag('seeking')) {
      sleepAfter(null);
      if (!a.flag('paused')) send('media', value: 'pause');
    }
  }

  void sleepAfter(Duration? duration) {
    audio.removeListener(_checkBoundary);
    sleepBoundary = null;
    _sleepTimer?.cancel();
    sleepUntil.value = duration == null ? null : DateTime.now().add(duration);
    if (duration == null) return;
    final id = audio.value['id'];
    _sleepTimer = Timer(duration, () {
      sleepUntil.value = null;
      if (id != null && audio.value['id'] == id && !audio.value.flag('paused'))
        send('media', value: 'pause');
    });
  }

  final audio = ValueNotifier<Data>({});
  // Share the feedback across the resume card, mini-player and reader. Let
  // Material complete one morph even if the player starts on the same frame.
  // This timer controls only the visual, never playback or word seeking.
  final playFeedback = ValueNotifier<String?>(null);
  Timer? _feedbackTimer;

  void beginPlayFeedback(String id) {
    _feedbackTimer?.cancel();
    playFeedback.value = id;
    _feedbackTimer = Timer(const Duration(milliseconds: 760), endPlayFeedback);
  }

  void endPlayFeedback() {
    _feedbackTimer?.cancel();
    playFeedback.value = null;
  }

  // Presentation state is tied to a recording, independent of stored book progress.
  String? playerRecording, transcriptRecording;
  final update = ValueNotifier<Data>({});
  bool updatesOpen = false;
  final jobs = ValueNotifier<List<Data>>([]);
  bool ready = false;
  bool get reading => reader.isNotEmpty;
  Data library = {}, reader = {}, prefs = {};
  Data shelfPosition = {};
  // Consumed by the matching reader only when its controls are ready.
  ({String id, _Pin pin})? _pendingTool;
  List<Data> get books => library.rows('books');
  List<Data> get recent =>
      books
          .where((b) => b.integer('opened') > 0 && !b.flag('readingHidden'))
          .toList()
        ..sort((a, b) => b.integer('opened').compareTo(a.integer('opened')));
  Map<String, Data> byId = {};
  void Function(String, Data)? onPrompt;

  Future<void> receive(MethodCall event);
  Future<void> send(String op, {String? id, dynamic value});
  Future<dynamic> ask(String op, {String? id, dynamic value});

  Future<List> list(String op, [dynamic value]) async {
    final result = await ask(op, value: value);
    return result is List ? result : const [];
  }

  void setPref(String key, dynamic value) {
    prefs[key] = value;
    send('settings', value: {key: value});
    notifyListeners();
  }

  @override
  void dispose() {
    channel.setMethodCallHandler(null);
    _feedbackTimer?.cancel();
    audio.removeListener(_checkBoundary);
    sleepBoundary = null;
    _sleepTimer?.cancel();
    sleepUntil.dispose();
    playFeedback.dispose();
    jobs.dispose();
    audio.dispose();
    update.dispose();
    super.dispose();
  }
}
