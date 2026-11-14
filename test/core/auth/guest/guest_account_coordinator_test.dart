import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/auth/guest/device_id_source.dart';
import 'package:hisab/core/auth/guest/guest_account_coordinator.dart';
import 'package:hisab/core/auth/guest/guest_recovery_store.dart';
import 'package:hisab_backend/hisab_backend.dart';

class _FakeDeviceIdSource implements DeviceIdSource {
  _FakeDeviceIdSource(this.id, {this.platform = 'android'});

  final String id;

  @override
  final String platform;

  @override
  Future<String> readOrCreate() async => id;
}

class _MemoryRecoveryStore implements GuestRecoveryStore {
  String? value;

  @override
  Future<void> save(String token) async => value = token;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> clear() async => value = null;
}

class _RecordingAuth implements CloudAuth {
  _RecordingAuth({this.user});

  CloudUser? user;
  String? lastDeviceId;
  String? lastPlatform;
  String? lastRecovery;
  int claimCalls = 0;
  Object? signInError;
  String? issuedRecovery;

  @override
  CloudUser? get currentUser => user;

  @override
  CloudSession? get currentSession =>
      user == null ? null : CloudSession(user: user!);

  @override
  bool get isAuthenticated => user != null;

  @override
  Stream<CloudAuthState> get authStateChanges => const Stream.empty();

  @override
  Future<CloudAuthResponse> signInWithDevice(
    String deviceId, {
    required String platform,
    String? recoveryToken,
  }) async {
    lastDeviceId = deviceId;
    lastPlatform = platform;
    lastRecovery = recoveryToken;
    if (signInError != null) throw signInError!;
    user ??= const CloudUser(id: 'guest-1', isDeviceGuest: true);
    return CloudAuthResponse(
      user: user,
      session: CloudSession(user: user!),
      recoveryToken: issuedRecovery,
    );
  }

  @override
  Future<void> claimGuestFromDevice(String deviceId) async {
    claimCalls += 1;
    lastDeviceId = deviceId;
    user = const CloudUser(id: 'user-1', email: 'a@b.co');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

void main() {
  test('joinAsGuest requires exactly one of name or participantId', () async {
    final coordinator = GuestAccountCoordinator(
      auth: _RecordingAuth(),
      deviceIdSource: _FakeDeviceIdSource('device-aaaa'),
      recoveryStore: _MemoryRecoveryStore(),
    );
    expect(() => coordinator.joinAsGuest(), throwsA(isA<CloudException>()));
    expect(
      () => coordinator.joinAsGuest(name: 'Sara', participantId: 'p1'),
      throwsA(isA<CloudException>()),
    );
  });

  test('joinAsGuest mints a device session', () async {
    final auth = _RecordingAuth();
    final coordinator = GuestAccountCoordinator(
      auth: auth,
      deviceIdSource: _FakeDeviceIdSource('device-aaaa', platform: 'ios'),
      recoveryStore: _MemoryRecoveryStore(),
    );
    await coordinator.joinAsGuest(name: 'Sara');
    expect(auth.lastDeviceId, 'device-aaaa');
    expect(auth.lastPlatform, 'ios');
    expect(coordinator.isGuest, isTrue);
  });

  test('web recovery attaches the stored token then stays a guest', () async {
    final auth = _RecordingAuth();
    final store = _MemoryRecoveryStore()..value = 'webRecoveryToken01';
    final coordinator = GuestAccountCoordinator(
      auth: auth,
      deviceIdSource: _FakeDeviceIdSource('phone-bbbb'),
      recoveryStore: store,
    );
    expect(await coordinator.continueFromWebIfPossible(), isTrue);
    expect(auth.lastRecovery, 'webRecoveryToken01');
    expect(auth.lastDeviceId, 'phone-bbbb');
  });

  test('claimed recovery is cleared and does not mint a session', () async {
    final auth = _RecordingAuth()
      ..signInError = const CloudException(
        'device_already_claimed',
        kind: CloudErrorKind.auth,
        code: 'device_already_claimed',
      );
    final store = _MemoryRecoveryStore()..value = 'claimedRecoveryTok1';
    final coordinator = GuestAccountCoordinator(
      auth: auth,
      deviceIdSource: _FakeDeviceIdSource('phone-bbbb'),
      recoveryStore: store,
    );
    expect(await coordinator.continueFromWebIfPossible(), isFalse);
    expect(store.value, isNull);
  });

  test('afterRegisteredAuth claims then never stays a guest', () async {
    final auth = _RecordingAuth(
      user: const CloudUser(id: 'user-1', email: 'a@b.co'),
    );
    final store = _MemoryRecoveryStore()..value = 'webRecoveryToken01';
    final coordinator = GuestAccountCoordinator(
      auth: auth,
      deviceIdSource: _FakeDeviceIdSource('device-aaaa'),
      recoveryStore: store,
    );
    await coordinator.afterRegisteredAuth();
    expect(auth.claimCalls, 1);
    expect(store.value, isNull);
    expect(coordinator.isGuest, isFalse);
  });

  test('rememberRecovery ignores inbound tokens while signed in', () async {
    final store = _MemoryRecoveryStore();
    final coordinator = GuestAccountCoordinator(
      auth: _RecordingAuth(
        user: const CloudUser(id: 'user-1', email: 'a@b.co'),
      ),
      deviceIdSource: _FakeDeviceIdSource('device-aaaa'),
      recoveryStore: store,
    );
    await coordinator.rememberRecovery('webRecoveryToken01');
    expect(store.value, isNull);
  });

  test('rememberRecovery stores a token when signed out', () async {
    final store = _MemoryRecoveryStore();
    final coordinator = GuestAccountCoordinator(
      auth: _RecordingAuth(),
      deviceIdSource: _FakeDeviceIdSource('device-aaaa'),
      recoveryStore: store,
    );
    await coordinator.rememberRecovery('webRecoveryToken01');
    expect(store.value, 'webRecoveryToken01');
  });

  test('afterRegisteredAuth is a no-op while still a guest', () async {
    final auth = _RecordingAuth(
      user: const CloudUser(id: 'guest-1', isDeviceGuest: true),
    );
    final coordinator = GuestAccountCoordinator(
      auth: auth,
      deviceIdSource: _FakeDeviceIdSource('device-aaaa'),
      recoveryStore: _MemoryRecoveryStore(),
    );
    await coordinator.afterRegisteredAuth();
    expect(auth.claimCalls, 0);
  });
}
