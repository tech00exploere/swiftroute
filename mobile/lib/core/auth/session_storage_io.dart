import 'dart:io';

const String _fileName = 'swiftroute_auth_session_v1.json';

bool get _isFlutterTest => Platform.environment.containsKey('FLUTTER_TEST');

File _sessionFile() => File('${Directory.systemTemp.path}${Platform.pathSeparator}$_fileName');

String? readPersistedSessionJson() {
  if (_isFlutterTest) return null;
  try {
    final file = _sessionFile();
    if (!file.existsSync()) return null;
    final contents = file.readAsStringSync();
    return contents.trim().isEmpty ? null : contents;
  } catch (_) {
    return null;
  }
}

void writePersistedSessionJson(String json) {
  if (_isFlutterTest) return;
  try {
    _sessionFile().writeAsStringSync(json, flush: true);
  } catch (_) {}
}

void clearPersistedSessionJson() {
  if (_isFlutterTest) return;
  try {
    final file = _sessionFile();
    if (file.existsSync()) {
      file.deleteSync();
    }
  } catch (_) {}
}
