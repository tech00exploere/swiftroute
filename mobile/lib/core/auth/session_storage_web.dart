// Transitive SDK/web dependency available via flutter_web_plugins / google_sign_in_web.
// ignore: depend_on_referenced_packages
import 'package:web/web.dart' as web;

const String _storageKey = 'swiftroute_auth_session_v1';

String? readPersistedSessionJson() {
  try {
    return web.window.localStorage.getItem(_storageKey);
  } catch (_) {
    return null;
  }
}

void writePersistedSessionJson(String json) {
  try {
    web.window.localStorage.setItem(_storageKey, json);
  } catch (_) {}
}

void clearPersistedSessionJson() {
  try {
    web.window.localStorage.removeItem(_storageKey);
  } catch (_) {}
}
