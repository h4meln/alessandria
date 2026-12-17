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

class Session extends ChangeNotifier {
  Session({this.channel = const MethodChannel('alessandria/reader')}) {
    channel.setMethodCallHandler(receive);
  }
  final MethodChannel channel;
  final audio = ValueNotifier<Data>({});
  final update = ValueNotifier<Data>({});
  final jobs = ValueNotifier<List<Data>>([]);
  final Map<int, Completer<dynamic>> _pending = {};
  int _serial = 0;
  bool ready = false;
  bool get reading => reader.isNotEmpty;
  Data library = {}, reader = {}, prefs = {};
  Data shelfPosition = {};
  List<Data> get books => library.rows('books');
  List<Data> get recent =>
      books
          .where((b) => b.integer('opened') > 0 && !b.flag('readingHidden'))
          .toList()
        ..sort((a, b) => b.integer('opened').compareTo(a.integer('opened')));
  Map<String, Data> byId = {};
  void Function(String, Data)? onPrompt;

  Future<void> receive(MethodCall event) async {
    final data = jsonDecode(event.arguments as String);
    switch (event.method) {
      case 'reply':
        final pending = _pending.remove(data['request']);
        pending?.complete(data.containsKey('error') ? false : data['value']);
      case 'library':
        library = data;
        prefs = library['settings'] ?? <String, dynamic>{};
        byId = {for (final b in books) b.str('id'): b};
        ready = true;
        notifyListeners();
      case 'reader':
        final next = (data as Data?) ?? <String, dynamic>{};
        if (!mapEquals(reader, next)) {
          reader = next;
          notifyListeners();
        }
      case 'audio':
        audio.value = data ?? <String, dynamic>{};
      case 'jobs':
        jobs.value = (data as List).cast<Data>();
      case 'update':
        update.value = data;
      default:
        onPrompt?.call(event.method, data is String ? {'value': data} : data);
    }
  }

  Future<void> send(String op, {String? id, dynamic value, int? request}) =>
      channel.invokeMethod<void>(
        'command',
        jsonEncode({
          'op': op,
          'id': id ?? '',
          'value': value,
          if (request != null) 'request': request,
        }),
      );

  Future<dynamic> ask(String op, {String? id, dynamic value}) async {
    final number = ++_serial;
    final response = _pending[number] = Completer<dynamic>();
    try {
      await send(op, id: id, value: value, request: number);
      return await response.future.timeout(
        const Duration(seconds: 30),
        onTimeout: () => false,
      );
    } finally {
      _pending.remove(number);
    }
  }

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
    for (final pending in _pending.values) {
      pending.complete(false);
    }
    _pending.clear();
    jobs.dispose();
    audio.dispose();
    update.dispose();
    super.dispose();
  }
}
