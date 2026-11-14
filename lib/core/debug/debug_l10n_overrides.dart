import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/translations.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/legacy.dart' show StateProvider;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:safaeh/safaeh.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _prefsKey = 'debug_l10n_overrides_v1';
const _supportedLocales = ['en', 'ar'];
final _placeholderPattern = RegExp(r'\{\{[^}]+\}\}|\{[^}]*\}');

/// In-memory + persisted translation overrides for debug builds.
///
/// Used by [DebugL10nAssetLoader] so edited strings apply live, and by the
/// debug overlay to reverse-lookup keys from on-screen text.
class DebugL10nOverrides {
  DebugL10nOverrides._();

  static final DebugL10nOverrides instance = DebugL10nOverrides._();

  bool editMode = false;
  bool _packageIsDebug = false;

  /// Generic editor store kept in sync with this singleton.
  final SafaehL10nOverrideStore store = SafaehL10nOverrideStore(
    locales: _supportedLocales,
    persistence: const HisabL10nPersistence(),
  );

  /// Bumped after [reloadUi] so the app tree rebuilds with new `.tr()` values.
  final ValueNotifier<int> revision = ValueNotifier(0);
  final Map<String, Map<String, String>> _overrides = {
    for (final locale in _supportedLocales) locale: <String, String>{},
  };
  final Map<String, Map<String, dynamic>> _bundled = {};

  /// Whether overrides may be applied (debug mode or a `.debug` package).
  bool get shouldApply => kDebugMode || _packageIsDebug;

  int get overrideCount =>
      _overrides.values.fold<int>(0, (sum, map) => sum + map.length);

  Map<String, String> overridesFor(String locale) =>
      Map<String, String>.unmodifiable(_localeMap(locale));

  Future<void> load() async {
    await _detectDebugPackage();
    if (!shouldApply) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      editMode = decoded['editMode'] == true;
      for (final locale in _supportedLocales) {
        _localeMap(locale)
          ..clear()
          ..addAll(_stringMap(decoded[locale]));
      }
      await _syncEditorStore();
    } catch (_) {
      // Keep whatever is already in memory; persistence is best-effort.
    }
  }

  Future<void> save() async {
    if (!shouldApply) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode(_toPersistedJson()));
  }

  Future<Map<String, dynamic>> bundled(String locale) async {
    final cached = _bundled[locale];
    if (cached != null) return cached;
    try {
      final raw = await rootBundle.loadString(
        'assets/translations/$locale.json',
      );
      final decoded = jsonDecode(raw);
      final map = decoded is Map
          ? Map<String, dynamic>.from(decoded)
          : <String, dynamic>{};
      _bundled[locale] = map;
      store.setBundled(locale, map);
      return map;
    } catch (_) {
      final empty = <String, dynamic>{};
      _bundled[locale] = empty;
      return empty;
    }
  }

  Map<String, dynamic> merged(String locale) {
    return mergeOnto(_deepCopy(_bundled[locale] ?? const {}), locale);
  }

  /// Sync snapshot of the last bundled JSON loaded for [locale].
  Map<String, dynamic> bundledSnapshot(String locale) =>
      _deepCopy(_bundled[locale] ?? const {});

  Map<String, dynamic> mergeOnto(Map<String, dynamic> bundled, String locale) {
    final result = _deepCopy(bundled);
    for (final entry in _localeMap(locale).entries) {
      _applyOverride(result, entry.key, entry.value);
    }
    return result;
  }

  void set(String locale, String key, String value) {
    final original = lookupValue(_bundled[locale] ?? const {}, key);
    final map = _localeMap(locale);
    if (original != null && original == value) {
      map.remove(key);
    } else {
      map[key] = value;
    }
    store.set(locale, key, value);
  }

  void remove(String locale, String key) {
    _localeMap(locale).remove(key);
    store.remove(locale, key);
  }

  Future<void> clearAll() async {
    for (final map in _overrides.values) {
      map.clear();
    }
    await store.clearAll();
    await save();
  }

  /// Writes merged overrides into easy_localization and notifies the UI.
  ///
  /// [BuildContext.setLocale] is a no-op when the locale is unchanged, so
  /// this is what actually re-renders edited strings.
  Future<void> reloadUi(Locale locale) async {
    final language = locale.languageCode;
    final base = await bundled(language);
    final merged = mergeOnto(base, language);
    Localization.load(locale, translations: Translations(merged));
    revision.value++;
  }

  /// Loads bundled maps into [store] so the generic editor can reverse-lookup.
  Future<void> hydrateEditorStore() async {
    await bundled('en');
    await bundled('ar');
    await _syncEditorStore();
  }

  String exportJson() {
    return const JsonEncoder.withIndent('  ').convert({
      for (final locale in _supportedLocales)
        locale: Map<String, String>.from(_localeMap(locale)),
    });
  }

  /// Reverse-lookup translation keys whose value matches [text].
  ///
  /// Exact matches are preferred, then placeholder-tolerant matches
  /// (`{}` / `{name}` / `{{name}}`), including flattened plural maps
  /// (`key.one`, `key.other`).
  List<String> findKeysForText(String text, String locale) {
    final needle = _normalize(text);
    if (needle.isEmpty) return const [];

    final exact = <String>[];
    final fuzzy = <String>[];
    final matched = <String>{};

    void consider(Map<String, dynamic> source) {
      final flat = flattenStrings(source);
      for (final entry in flat.entries) {
        if (matched.contains(entry.key)) continue;
        final value = _normalize(entry.value);
        if (value == needle) {
          exact.add(entry.key);
          matched.add(entry.key);
          continue;
        }
        if (_placeholderPattern.hasMatch(entry.value) &&
            _placeholderMatches(entry.value, needle)) {
          fuzzy.add(entry.key);
          matched.add(entry.key);
        }
      }
    }

    consider(merged(locale));
    consider(_bundled[locale] ?? const {});
    for (final other in _supportedLocales) {
      if (other == locale) continue;
      consider(merged(other));
      consider(_bundled[other] ?? const {});
    }

    return [...exact, ...fuzzy];
  }

  Map<String, String> flattenStrings(
    Map<String, dynamic> map, [
    String prefix = '',
  ]) {
    final out = <String, String>{};
    map.forEach((key, value) {
      final path = prefix.isEmpty ? key : '$prefix.$key';
      if (value is String) {
        out[path] = value;
      } else if (value is Map) {
        out.addAll(flattenStrings(Map<String, dynamic>.from(value), path));
      }
    });
    return out;
  }

  String? lookupValue(Map<String, dynamic> map, String key) {
    final direct = map[key];
    if (direct is String) return direct;
    if (!key.contains('.')) return null;
    dynamic current = map;
    for (final part in key.split('.')) {
      if (current is! Map) return null;
      current = current[part];
    }
    return current is String ? current : null;
  }

  /// Test helper — clears memory without touching SharedPreferences.
  @visibleForTesting
  void debugReset() {
    editMode = false;
    _packageIsDebug = false;
    for (final map in _overrides.values) {
      map.clear();
    }
    _bundled.clear();
    store.editMode = false;
    for (final locale in _supportedLocales) {
      store.setBundled(locale, const {});
      for (final key in store.overridesFor(locale).keys.toList()) {
        store.remove(locale, key);
      }
    }
  }

  /// Test helper — inject bundled translations without [rootBundle].
  @visibleForTesting
  void debugSetBundled(String locale, Map<String, dynamic> data) {
    _bundled[locale] = _deepCopy(data);
    store.setBundled(locale, data);
  }

  Future<void> _syncEditorStore() async {
    store.editMode = editMode;
    for (final locale in _supportedLocales) {
      store.setBundled(locale, bundledSnapshot(locale));
      for (final key in store.overridesFor(locale).keys.toList()) {
        store.remove(locale, key);
      }
      for (final entry in overridesFor(locale).entries) {
        store.set(locale, entry.key, entry.value);
      }
    }
  }

  Map<String, String> _localeMap(String locale) {
    return _overrides.putIfAbsent(locale, () => <String, String>{});
  }

  Map<String, Object> _toPersistedJson() {
    return {
      'editMode': editMode,
      for (final locale in _supportedLocales)
        locale: Map<String, String>.from(_localeMap(locale)),
    };
  }

  Future<void> _detectDebugPackage() async {
    if (kDebugMode) {
      _packageIsDebug = true;
      return;
    }
    try {
      final info = await PackageInfo.fromPlatform();
      _packageIsDebug = info.packageName.contains('.debug');
    } catch (_) {
      _packageIsDebug = false;
    }
  }
}

/// Loads bundled JSON and overlays [DebugL10nOverrides] on debug builds.
class DebugL10nAssetLoader extends RootBundleAssetLoader {
  const DebugL10nAssetLoader();

  @override
  Future<Map<String, dynamic>?> load(String path, Locale locale) async {
    final data = await super.load(path, locale);
    if (data == null) return null;
    final store = DebugL10nOverrides.instance;
    if (!store.shouldApply) return data;
    return store.mergeOnto(
      Map<String, dynamic>.from(data),
      locale.languageCode,
    );
  }
}

/// SharedPreferences persistence for [SafaehL10nOverrideStore].
class HisabL10nPersistence implements SafaehL10nPersistence {
  const HisabL10nPersistence();

  @override
  Future<String?> read() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_prefsKey);
  }

  @override
  Future<void> write(String json) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, json);
  }
}

/// easy_localization adapter for [SafaehL10nEditOverlay].
class HisabL10nBackend implements SafaehL10nBackend {
  HisabL10nBackend({required this.localeContext});

  final BuildContext localeContext;

  DebugL10nOverrides get _store => DebugL10nOverrides.instance;

  @override
  List<String> get locales => List<String>.from(_supportedLocales);

  @override
  String get currentLocale {
    if (!localeContext.mounted) return 'en';
    return EasyLocalization.of(localeContext)?.locale.languageCode ?? 'en';
  }

  @override
  Map<String, String> bundled(String locale) {
    return _store.flattenStrings(_store.bundledSnapshot(locale));
  }

  @override
  Map<String, String> overrides(String locale) => _store.overridesFor(locale);

  @override
  Future<void> setOverride(String locale, String key, String value) async {
    _store.set(locale, key, value);
    await _store.save();
  }

  @override
  Future<void> clearOverrides() => _store.clearAll();

  @override
  Future<void> applyLive() async {
    final locale = localeContext.mounted
        ? (EasyLocalization.of(localeContext)?.locale ?? const Locale('en'))
        : const Locale('en');
    await _store.reloadUi(locale);
  }

  @override
  Listenable get revision => _store.revision;
}

/// Seeded from [DebugL10nOverrides.editMode] so the toggle survives restart.
final debugL10nEditModeProvider = StateProvider<bool>(
  (ref) => DebugL10nOverrides.instance.editMode,
);

Map<String, String> _stringMap(Object? raw) {
  if (raw is! Map) return {};
  final out = <String, String>{};
  raw.forEach((key, value) {
    if (key is String && value is String) {
      out[key] = value;
    }
  });
  return out;
}

Map<String, dynamic> _deepCopy(Map<String, dynamic> source) {
  final result = <String, dynamic>{};
  source.forEach((key, value) {
    if (value is Map) {
      result[key] = _deepCopy(Map<String, dynamic>.from(value));
    } else {
      result[key] = value;
    }
  });
  return result;
}

void _applyOverride(Map<String, dynamic> target, String key, String value) {
  if (!key.contains('.')) {
    target[key] = value;
    return;
  }
  final parts = key.split('.');
  Map<String, dynamic> current = target;
  for (var i = 0; i < parts.length - 1; i++) {
    final next = current[parts[i]];
    if (next is Map<String, dynamic>) {
      current = next;
    } else if (next is Map) {
      final copy = Map<String, dynamic>.from(next);
      current[parts[i]] = copy;
      current = copy;
    } else {
      target[key] = value;
      return;
    }
  }
  current[parts.last] = value;
}

String _normalize(String value) => value.trim();

bool _placeholderMatches(String template, String text) {
  final buffer = StringBuffer('^');
  var start = 0;
  for (final match in _placeholderPattern.allMatches(template)) {
    buffer.write(RegExp.escape(template.substring(start, match.start)));
    buffer.write('.*');
    start = match.end;
  }
  buffer.write(RegExp.escape(template.substring(start)));
  buffer.write(r'$');
  return RegExp(buffer.toString(), dotAll: true).hasMatch(text);
}
