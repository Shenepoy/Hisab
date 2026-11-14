import 'dart:collection';

/// In-memory ring of `debugPrint` lines captured in debug builds.
///
/// Fed from [ensureHisabWidgetsBinding] so the in-app MCP can tail prints
/// without going through Marionette's private store.
class DevPrintLogBuffer {
  DevPrintLogBuffer({this.maxLogs = 2000});

  final int maxLogs;
  final Queue<String> _logs = Queue<String>();

  void add(String message) {
    _logs.add(message);
    while (_logs.length > maxLogs) {
      _logs.removeFirst();
    }
  }

  List<String> tail({int lines = 200}) {
    if (lines <= 0 || _logs.isEmpty) return const [];
    final start = _logs.length > lines ? _logs.length - lines : 0;
    return _logs.skip(start).toList(growable: false);
  }

  void clear() => _logs.clear();

  int get count => _logs.length;
}

final devPrintLogBuffer = DevPrintLogBuffer();
