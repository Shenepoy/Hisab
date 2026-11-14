import 'dart:convert';
import 'dart:ui';

import 'package:easy_localization/src/localization.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/debug/debug_l10n_overrides.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late DebugL10nOverrides store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = DebugL10nOverrides.instance;
    store.debugReset();
    store.debugSetBundled('en', {
      'groups': 'Groups',
      'paid_by': 'Paid by {name}',
      'items': {'one': '1 item', 'other': '{count} items'},
    });
    store.debugSetBundled('ar', {
      'groups': 'المجموعات',
      'paid_by': 'دفع {name}',
    });
  });

  test('merge overlays overrides on bundled values', () {
    store.set('en', 'groups', 'Squads');
    final merged = store.merged('en');
    expect(merged['groups'], 'Squads');
    expect(merged['paid_by'], 'Paid by {name}');
    expect(store.lookupValue(merged, 'items.one'), '1 item');
  });

  test('nested plural override writes into the map', () {
    store.set('en', 'items.other', '{count} things');
    expect(
      store.lookupValue(store.merged('en'), 'items.other'),
      '{count} things',
    );
    expect(store.lookupValue(store.merged('en'), 'items.one'), '1 item');
  });

  test('setting the bundled value removes the override', () {
    store.set('en', 'groups', 'Squads');
    expect(store.overrideCount, 1);
    store.set('en', 'groups', 'Groups');
    expect(store.overrideCount, 0);
    expect(store.merged('en')['groups'], 'Groups');
  });

  test('findKeysForText matches exact bundled values', () {
    expect(store.findKeysForText('Groups', 'en'), ['groups']);
    expect(store.findKeysForText('المجموعات', 'ar'), ['groups']);
  });

  test('findKeysForText matches placeholder values', () {
    expect(store.findKeysForText('Paid by Ahmed', 'en'), ['paid_by']);
    expect(store.findKeysForText('5 items', 'en'), ['items.other']);
    expect(store.findKeysForText('1 item', 'en'), ['items.one']);
  });

  test('findKeysForText still finds a key after it is overridden', () {
    store.set('en', 'groups', 'Squads');
    expect(store.findKeysForText('Squads', 'en'), ['groups']);
    expect(store.findKeysForText('Groups', 'en'), ['groups']);
  });

  test('exportJson contains only overridden keys', () {
    store.set('en', 'groups', 'Squads');
    store.set('ar', 'groups', 'الفرق');
    final exported = jsonDecode(store.exportJson()) as Map<String, dynamic>;
    expect(exported['en'], {'groups': 'Squads'});
    expect(exported['ar'], {'groups': 'الفرق'});
    expect((exported['en'] as Map).containsKey('paid_by'), isFalse);
  });

  test('clearAll restores bundled values and persists', () async {
    store.set('en', 'groups', 'Squads');
    await store.save();
    await store.clearAll();
    expect(store.overrideCount, 0);
    expect(store.merged('en')['groups'], 'Groups');

    store.debugReset();
    store.debugSetBundled('en', {'groups': 'Groups'});
    await store.load();
    expect(store.overrideCount, 0);
    expect(store.merged('en')['groups'], 'Groups');
  });

  test('load restores overrides and editMode from SharedPreferences', () async {
    store.editMode = true;
    store.set('en', 'groups', 'Squads');
    await store.save();

    store.debugReset();
    store.debugSetBundled('en', {'groups': 'Groups'});
    expect(store.editMode, isFalse);
    expect(store.overrideCount, 0);

    await store.load();
    expect(store.editMode, isTrue);
    expect(store.overridesFor('en')['groups'], 'Squads');
    expect(store.merged('en')['groups'], 'Squads');
  });

  test('reloadUi publishes merged strings and bumps revision', () async {
    store.set('en', 'groups', 'Squads');
    final before = store.revision.value;
    await store.reloadUi(const Locale('en'));
    expect(store.revision.value, greaterThan(before));
    expect(Localization.instance.tr('groups'), 'Squads');
  });
}
