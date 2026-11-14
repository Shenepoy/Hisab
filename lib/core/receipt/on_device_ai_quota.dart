import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const int freeOnDeviceAiCallsPerDay = 3;

class OnDeviceAiQuota {
  OnDeviceAiQuota({
    Future<SharedPreferences> Function()? preferences,
    DateTime Function()? now,
  }) : _preferences = preferences ?? SharedPreferences.getInstance,
       _now = now ?? DateTime.now;

  static const _dayKey = 'on_device_ai_quota_day';
  static const _callsKey = 'on_device_ai_quota_calls';
  static const _noticeDayKey = 'on_device_ai_quota_notice_day';

  final Future<SharedPreferences> Function() _preferences;
  final DateTime Function() _now;
  Future<void> _pending = Future<void>.value();

  String get _today {
    final value = _now().toLocal();
    return '${value.year.toString().padLeft(4, '0')}-'
        '${value.month.toString().padLeft(2, '0')}-'
        '${value.day.toString().padLeft(2, '0')}';
  }

  Future<bool> tryConsume({
    required bool isPlus,
    required bool billingConfigured,
  }) {
    if (isPlus || !billingConfigured) return Future<bool>.value(true);
    final result = _pending.then((_) => _consumeFree());
    _pending = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  Future<int> callsToday() async {
    final prefs = await _preferences();
    if (prefs.getString(_dayKey) != _today) return 0;
    return prefs.getInt(_callsKey) ?? 0;
  }

  Future<bool> shouldShowLimitNotice() async {
    final prefs = await _preferences();
    if (prefs.getString(_noticeDayKey) == _today) return false;
    await prefs.setString(_noticeDayKey, _today);
    return true;
  }

  Future<void> reset() async {
    final prefs = await _preferences();
    await prefs.remove(_dayKey);
    await prefs.remove(_callsKey);
    await prefs.remove(_noticeDayKey);
  }

  Future<bool> _consumeFree() async {
    final prefs = await _preferences();
    final today = _today;
    final calls = prefs.getString(_dayKey) == today
        ? prefs.getInt(_callsKey) ?? 0
        : 0;
    if (calls >= freeOnDeviceAiCallsPerDay) return false;
    await prefs.setString(_dayKey, today);
    await prefs.setInt(_callsKey, calls + 1);
    return true;
  }
}

final onDeviceAiQuota = OnDeviceAiQuota();

class OnDeviceAiLimitReached extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool value) => state = value;
}

final onDeviceAiLimitReachedProvider =
    NotifierProvider<OnDeviceAiLimitReached, bool>(OnDeviceAiLimitReached.new);
