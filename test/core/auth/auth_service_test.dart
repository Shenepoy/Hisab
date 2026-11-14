import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/auth/auth_service.dart';
import 'package:hisab_backend/hisab_backend.dart';

void main() {
  late _ErroringCloudAuth auth;

  setUp(() {
    auth = _ErroringCloudAuth();
    registerCloudBackend(_TestBackend(auth));
  });

  tearDown(() async {
    clearCloudBackend();
    await auth.close();
  });

  test('does not forward auth refresh errors to the uncaught zone', () async {
    final service = AuthService();
    final zoneErrors = <Object>[];

    await runZonedGuarded(
      () async {
        final subscription = service.onAuthStateChange.listen((_) {});
        auth.emitError(
          StateError('AuthRetryableFetchException: Failed host lookup'),
        );
        await Future<void>.delayed(Duration.zero);
        await subscription.cancel();
      },
      (error, _) {
        zoneErrors.add(error);
      },
    );

    expect(zoneErrors, isEmpty);
  });

  test('continues delivering auth events after a refresh error', () async {
    final service = AuthService();
    final events = <CloudAuthState>[];
    final subscription = service.onAuthStateChange.listen(events.add);

    const state = CloudAuthState(CloudAuthEvent.tokenRefreshed, null);
    auth.emitError(
      StateError('AuthRetryableFetchException: Failed host lookup'),
    );
    auth.emit(state);
    await Future<void>.delayed(Duration.zero);

    await subscription.cancel();
    expect(events, [state]);
  });
}

class _ErroringCloudAuth implements CloudAuth {
  final _events = StreamController<CloudAuthState>.broadcast();

  @override
  CloudUser? get currentUser => null;

  @override
  CloudSession? get currentSession => null;

  @override
  bool get isAuthenticated => false;

  @override
  Stream<CloudAuthState> get authStateChanges => _events.stream;

  void emit(CloudAuthState state) => _events.add(state);

  void emitError(Object error) => _events.addError(error, StackTrace.current);

  Future<void> close() => _events.close();

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

class _TestBackend implements CloudBackend {
  _TestBackend(this.auth);

  @override
  final CloudAuth auth;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}
