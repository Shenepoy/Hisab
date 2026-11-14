import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/auth/predefined_avatars.dart';
import 'package:hisab/core/auth/sign_in/auth_error_messages.dart';
import 'package:hisab/core/auth/sign_in/heard_about.dart';
import 'package:hisab/core/auth/sign_in/sign_in_controller.dart';
import 'package:hisab/core/auth/sign_in/sign_in_state.dart';
import 'package:hisab/core/auth/guest/device_id_source.dart';
import 'package:hisab/core/auth/guest/guest_account_coordinator.dart';
import 'package:hisab/core/auth/guest/guest_recovery_store.dart';
import 'package:hisab/core/auth/last_used_auth.dart';
import 'package:hisab/core/auth/sign_in_result.dart';
import 'package:hisab_backend/hisab_backend.dart';

import 'fake_auth_service.dart';

void main() {
  late FakeAuthService auth;
  late LastUsedAuthStore lastUsed;

  setUp(() {
    auth = FakeAuthService();
    lastUsed = LastUsedAuthStore.memory();
  });
  tearDown(() => auth.close());

  SignInController build({
    bool isWeb = false,
    Duration timeout = const Duration(milliseconds: 200),
  }) {
    return SignInController(
      authService: auth,
      lastUsed: lastUsed,
      isWeb: isWeb,
      callbackTimeout: timeout,
    );
  }

  group('form interactions', () {
    test('can open directly on sign-up', () {
      final c = SignInController(
        authService: auth,
        initialMode: SignInMode.signUp,
      );
      expect(c.state.mode, SignInMode.signUp);
      expect(c.state.signUpStep, SignUpStep.credentials);
    });

    test('starts on sign-in, first step, password hidden', () {
      final c = build();
      expect(c.state.mode, SignInMode.signIn);
      expect(c.state.signUpStep, SignUpStep.credentials);
      expect(c.state.obscurePassword, isTrue);
      expect(c.state.panel, SignInPanel.none);
      expect(c.state.emailLinkPending, isFalse);
      expect(c.state.outcome, isNull);
    });

    test('toggling mode clears the error and returns to step one', () {
      final c = build()
        ..selectAvatar('fox')
        ..toggleMode();
      expect(c.state.mode, SignInMode.signUp);

      c.goToProfileStep();
      expect(c.state.signUpStep, SignUpStep.profile);

      c.toggleMode();
      expect(c.state.mode, SignInMode.signIn);
      expect(c.state.signUpStep, SignUpStep.credentials);
      expect(c.state.selectedAvatarId, defaultAvatarId);
    });

    test('reveal toggle flips both ways and notifies', () {
      final c = build();
      var notifications = 0;
      c.addListener(() => notifications++);

      c.toggleObscurePassword();
      expect(c.state.obscurePassword, isFalse);
      c.toggleObscurePassword();
      expect(c.state.obscurePassword, isTrue);
      expect(notifications, 2);
    });

    test('profile step is unreachable while signing in', () {
      final c = build()..goToProfileStep();
      expect(c.state.signUpStep, SignUpStep.credentials);
    });

    test('back returns to the credentials step', () {
      final c = build()
        ..toggleMode()
        ..goToProfileStep()
        ..backToCredentials();
      expect(c.state.signUpStep, SignUpStep.credentials);
    });

    test('source step follows profile and can go back', () {
      final c = build()..toggleMode();
      c.goToSourceStep();
      expect(c.state.signUpStep, SignUpStep.source);

      c.selectHeardAbout(HeardAboutSource.friend);
      expect(c.state.heardAboutSource, HeardAboutSource.friend);

      c.backToProfile();
      expect(c.state.signUpStep, SignUpStep.profile);
      expect(c.state.heardAboutSource, HeardAboutSource.friend);
    });

    test('source step is unreachable while signing in', () {
      final c = build()..goToSourceStep();
      expect(c.state.signUpStep, SignUpStep.credentials);
    });

    test('Done on an email panel resolves as pendingEmailLink', () {
      final c = build()..acknowledgePendingEmail();
      expect(c.state.outcome, SignInResult.pendingEmailLink);
      expect(c.state.emailLinkPending, isTrue);
    });
  });

  group('email sign-in', () {
    test('success finishes with SignInResult.success', () async {
      final c = build();
      await c.submit(email: 'a@b.co', password: 'secret1');

      expect(auth.calls, ['signInWithEmail']);
      expect(c.state.outcome, SignInResult.success);
      expect(c.state.busy, isFalse);
    });

    test('bad credentials surface an error and stay on the form', () async {
      auth.signInError = const CloudException('Invalid login credentials');
      final c = build();
      await c.submit(email: 'a@b.co', password: 'wrong1');

      expect(c.state.outcome, isNull);
      expect(c.state.errorKey, AuthErrorKeys.invalidCredentials);
      expect(c.state.busy, isFalse);
      expect(c.state.panel, SignInPanel.none);
    });

    test('unconfirmed email opens the confirm panel, not an error', () async {
      auth.signInError = const CloudException(
        'Email not confirmed',
        code: 'email_not_confirmed',
      );
      final c = build();
      await c.submit(email: 'a@b.co', password: 'secret1');

      expect(c.state.panel, SignInPanel.awaitingConfirmation);
      expect(c.state.errorKey, isNull);
      // Closing now must not read as a cancel — the link is already sent.
      expect(c.state.emailLinkPending, isTrue);
      expect(c.state.confirmationResent, isFalse);
    });

    test('a retry clears the previous error', () async {
      auth.signInError = const CloudException('Invalid login credentials');
      final c = build();
      await c.submit(email: 'a@b.co', password: 'wrong1');
      expect(c.state.errorKey, isNotNull);

      auth.signInError = null;
      await c.submit(email: 'a@b.co', password: 'secret1');
      expect(c.state.errorKey, isNull);
    });
  });

  group('email sign-up', () {
    test('a returned session signs the user straight in', () async {
      final c = build()..toggleMode();
      c.selectAvatar('fox');
      await c.submit(email: 'a@b.co', password: 'secret1', name: '  Sam  ');

      expect(auth.calls, ['signUpWithEmail']);
      expect(auth.lastSignUp?.name, 'Sam');
      expect(auth.lastSignUp?.avatarId, 'fox');
      expect(c.state.outcome, SignInResult.success);
    });

    test('a blank name is sent as null so the backend derives one', () async {
      final c = build()..toggleMode();
      await c.submit(email: 'a@b.co', password: 'secret1', name: '   ');
      expect(auth.lastSignUp?.name, isNull);
    });

    test('no session means confirmation is pending', () async {
      auth.signUpResponse = const CloudAuthResponse(user: kTestUser);
      final c = build()..toggleMode();
      await c.submit(email: 'a@b.co', password: 'secret1');

      expect(c.state.panel, SignInPanel.awaitingConfirmation);
      expect(c.state.emailLinkPending, isTrue);
      expect(c.state.outcome, isNull);
    });

    test('a guest converts in place instead of signing up', () async {
      auth.deviceGuest = true;
      final c = build()..toggleMode();
      await c.submit(email: 'a@b.co', password: 'secret1', name: 'Sara');
      expect(auth.calls, ['convertGuestWithEmail']);
      expect(c.state.outcome, SignInResult.success);
    });

    test('a guest convert that stays anonymous opens check-email', () async {
      auth.deviceGuest = true;
      auth.convertLeavesGuest = true;
      final c = build()..toggleMode();
      await c.submit(email: 'a@b.co', password: 'secret1', name: 'Sara');
      expect(c.state.panel, SignInPanel.awaitingConfirmation);
      expect(c.state.emailLinkPending, isTrue);
      expect(c.state.outcome, isNull);
    });

    test(
      'a guest signing up with an existing email claims that account',
      () async {
        auth.deviceGuest = true;
        auth.convertGuestError = const CloudException(
          'User already registered',
        );
        final claimAuth = _ClaimAuth()
          ..user = const CloudUser(id: 'user-1', email: 'a@b.co');
        final c = SignInController(
          authService: auth,
          guestAccounts: GuestAccountCoordinator(
            auth: claimAuth,
            deviceIdSource: _FixedDeviceId('device-aaaa'),
            recoveryStore: _MemoryStore(),
          ),
        )..toggleMode();
        await c.submit(email: 'a@b.co', password: 'secret1');
        expect(auth.calls, ['convertGuestWithEmail', 'signInWithEmail']);
        expect(claimAuth.claimCalls, 1);
        expect(c.state.outcome, SignInResult.success);
      },
    );

    test('a duplicate address is an inline error', () async {
      auth.signUpError = const CloudException('User already registered');
      final c = build()..toggleMode();
      await c.submit(email: 'a@b.co', password: 'secret1');

      expect(c.state.errorKey, AuthErrorKeys.alreadyRegistered);
      expect(c.state.panel, SignInPanel.none);
    });

    test('a taken address switches to sign-in instead of trapping', () async {
      auth.emailRegistered = true;
      final c = build()..toggleMode();
      await c.continueSignUp('a@b.co');

      expect(auth.calls, ['emailIsRegistered']);
      expect(c.state.mode, SignInMode.signIn);
      expect(c.state.signUpStep, SignUpStep.credentials);
      expect(c.state.errorKey, AuthErrorKeys.alreadyRegistered);
      expect(c.state.busy, isFalse);
    });

    test('a free address advances to the profile step', () async {
      final c = build()..toggleMode();
      await c.continueSignUp('new@b.co');

      expect(auth.calls, ['emailIsRegistered']);
      expect(c.state.signUpStep, SignUpStep.profile);
      expect(c.state.errorKey, isNull);
    });

    test('a failed lookup stays on credentials with an error', () async {
      auth.emailLookupError = const CloudException('boom');
      final c = build()..toggleMode();
      await c.continueSignUp('a@b.co');

      expect(c.state.signUpStep, SignUpStep.credentials);
      expect(c.state.errorKey, AuthErrorKeys.generic);
    });
  });

  group('resend confirmation', () {
    test('marks the banner as resent', () async {
      final c = build();
      await c.resendConfirmation('a@b.co');
      expect(auth.calls, ['resendConfirmation']);
      expect(c.state.confirmationResent, isTrue);
      expect(c.state.errorKey, isNull);
    });

    test('a throttle still counts as sent', () async {
      // The user asked for an email and one went out recently; showing an
      // error here would tell them the opposite of what happened.
      auth.resendError = const CloudException(
        'over rate limit',
        code: 'over_email_send_rate_limit',
      );
      final c = build();
      await c.resendConfirmation('a@b.co');

      expect(c.state.confirmationResent, isTrue);
      expect(c.state.errorKey, isNull);
    });

    test('other failures surface an error', () async {
      auth.resendError = const CloudException('boom');
      final c = build();
      await c.resendConfirmation('a@b.co');

      expect(c.state.confirmationResent, isFalse);
      expect(c.state.errorKey, AuthErrorKeys.generic);
    });

    test('a blank address is a no-op', () async {
      final c = build();
      await c.resendConfirmation('   ');
      expect(auth.calls, isEmpty);
    });
  });

  group('magic link', () {
    test('web stops at the sent panel and waits for no callback', () async {
      final c = build(isWeb: true);
      await c.sendMagicLink('a@b.co');

      expect(c.state.panel, SignInPanel.magicLinkSent);
      expect(c.state.emailLinkPending, isTrue);
      expect(c.state.busy, isFalse);
      expect(c.state.outcome, isNull);
    });

    test('native keeps waiting and completes on the deep link', () async {
      auth.emitSignedInAfterLaunch = true;
      final c = build();
      await c.sendMagicLink('a@b.co');

      expect(c.state.outcome, SignInResult.success);
      expect(c.state.emailLinkPending, isTrue);
    });

    test('native times out with a retryable error', () async {
      final c = build(timeout: const Duration(milliseconds: 20));
      await c.sendMagicLink('a@b.co');

      expect(c.state.errorKey, AuthErrorKeys.oauthTimeout);
      expect(c.state.busy, isFalse);
      // The panel stays: the emailed link may still arrive later.
      expect(c.state.panel, SignInPanel.magicLinkSent);
      expect(c.state.emailLinkPending, isTrue);
    });

    test('an already-signed-in native session short-circuits', () async {
      auth.authenticated = true;
      final c = build();
      await c.sendMagicLink('a@b.co');

      expect(auth.calls, isEmpty);
      expect(c.state.outcome, SignInResult.success);
    });

    test('a send failure is an inline error with no panel', () async {
      auth.magicLinkError = const CloudException('boom');
      final c = build();
      await c.sendMagicLink('a@b.co');

      expect(c.state.errorKey, AuthErrorKeys.generic);
      expect(c.state.panel, SignInPanel.none);
      expect(c.state.emailLinkPending, isFalse);
    });
  });

  group('password reset', () {
    test('shows the sent panel and marks an email as pending', () async {
      final c = build();
      await c.sendPasswordReset('a@b.co');

      expect(auth.calls, ['requestPasswordReset']);
      expect(c.state.panel, SignInPanel.resetSent);
      expect(c.state.busy, isFalse);
      expect(c.state.errorKey, isNull);
      // A recovery link establishes a real session, so a dismiss from here is
      // pending rather than cancelled and the caller keeps its intent.
      expect(c.state.emailLinkPending, isTrue);
    });

    test('never waits for a callback, even on native', () async {
      // A three-minute wait would be wrong here: the recovery link reopens the
      // app into the change-password sheet, not back into this one.
      final c = build(timeout: const Duration(seconds: 30));
      await c.sendPasswordReset('a@b.co').timeout(const Duration(seconds: 1));
      expect(c.state.outcome, isNull);
      expect(c.state.busy, isFalse);
    });

    test('Done then resolves as pendingEmailLink', () async {
      final c = build();
      await c.sendPasswordReset('a@b.co');
      c.acknowledgePendingEmail();
      expect(c.state.outcome, SignInResult.pendingEmailLink);
    });

    test('a throttle is surfaced so the user knows to wait', () async {
      auth.resetError = const CloudException(
        'over rate limit',
        code: 'over_email_send_rate_limit',
      );
      final c = build();
      await c.sendPasswordReset('a@b.co');

      expect(c.state.errorKey, AuthErrorKeys.rateLimit);
      expect(c.state.panel, SignInPanel.none);
      expect(c.state.emailLinkPending, isFalse);
    });
  });

  group('oauth', () {
    test('web reports pendingRedirect once the page navigates', () async {
      final c = build(isWeb: true);
      await c.signInWithProvider(CloudOAuthProvider.google);

      expect(auth.calls, ['signInWithGoogle']);
      expect(c.state.outcome, SignInResult.pendingRedirect);
    });

    test('native completes on the callback', () async {
      auth.emitSignedInAfterLaunch = true;
      final c = build();
      await c.signInWithProvider(CloudOAuthProvider.github);

      expect(auth.calls, ['signInWithGithub']);
      expect(c.state.outcome, SignInResult.success);
    });

    test('a browser that never opened is reported, not awaited', () async {
      auth.oauthLaunched = false;
      final c = build(timeout: const Duration(seconds: 30));
      await c.signInWithProvider(CloudOAuthProvider.google);

      expect(c.state.errorKey, AuthErrorKeys.oauthFailed);
      expect(c.state.busy, isFalse);
    });

    test('native times out with a retryable error', () async {
      final c = build(timeout: const Duration(milliseconds: 20));
      await c.signInWithProvider(CloudOAuthProvider.google);

      expect(c.state.errorKey, AuthErrorKeys.oauthTimeout);
      expect(c.state.busy, isFalse);
    });

    test(
      'closing the browser returns to the form without a timeout error',
      () async {
        final c = build(timeout: const Duration(seconds: 2));
        final attempt = c.signInWithProvider(CloudOAuthProvider.github);
        await Future<void>.delayed(Duration.zero);

        expect(c.awaitingExternalAuth, isTrue);
        c.cancelPendingExternalAuth();
        await attempt;

        expect(c.awaitingExternalAuth, isFalse);
        expect(c.state.busy, isFalse);
        expect(c.state.errorKey, isNull);
        expect(c.state.outcome, isNull);
      },
    );

    test('a launch throw becomes an inline error', () async {
      auth.oauthError = const CloudException('boom');
      final c = build();
      await c.signInWithProvider(CloudOAuthProvider.google);

      expect(c.state.errorKey, AuthErrorKeys.generic);
    });

    test('never reports pendingRedirect on native', () async {
      final c = build(timeout: const Duration(milliseconds: 20));
      await c.signInWithProvider(CloudOAuthProvider.google);
      expect(c.state.outcome, isNull);
    });
  });

  group('native google', () {
    test('succeeds without opening a browser', () async {
      auth.nativeGoogleOutcome = NativeGoogleOutcome.signedIn;
      final c = build();
      await c.signInWithProvider(CloudOAuthProvider.google);

      // No signInWithGoogle: the ID token exchange already made a session, so
      // there is nothing to wait for.
      expect(auth.calls, ['signInWithNativeGoogle']);
      expect(c.state.outcome, SignInResult.success);
      expect(c.state.busy, isFalse);
    });

    test(
      'dismissing the picker returns to the form without an error',
      () async {
        auth.nativeGoogleOutcome = NativeGoogleOutcome.cancelled;
        final c = build();
        await c.signInWithProvider(CloudOAuthProvider.google);

        expect(auth.calls, ['signInWithNativeGoogle']);
        expect(c.state.errorKey, isNull);
        expect(c.state.outcome, isNull);
        expect(c.state.busy, isFalse);
      },
    );

    test('unsupported falls back to the browser', () async {
      auth.nativeGoogleOutcome = NativeGoogleOutcome.unsupported;
      auth.emitSignedInAfterLaunch = true;
      final c = build();
      await c.signInWithProvider(CloudOAuthProvider.google);

      expect(auth.calls, ['signInWithNativeGoogle', 'signInWithGoogle']);
      expect(c.state.outcome, SignInResult.success);
    });

    test('a misconfigured picker falls back instead of failing', () async {
      // A missing SHA-1 fingerprint throws here, but the browser flow reaches
      // the same provider, so the user should never see it.
      auth.nativeGoogleError = const CloudException('DEVELOPER_ERROR');
      auth.emitSignedInAfterLaunch = true;
      final c = build();
      await c.signInWithProvider(CloudOAuthProvider.google);

      expect(auth.calls, ['signInWithNativeGoogle', 'signInWithGoogle']);
      expect(c.state.errorKey, isNull);
      expect(c.state.outcome, SignInResult.success);
    });

    test('web skips the picker entirely', () async {
      auth.nativeGoogleOutcome = NativeGoogleOutcome.signedIn;
      final c = build(isWeb: true);
      await c.signInWithProvider(CloudOAuthProvider.google);

      expect(auth.calls, ['signInWithGoogle']);
      expect(c.state.outcome, SignInResult.pendingRedirect);
    });

    test('github never tries the picker', () async {
      auth.nativeGoogleOutcome = NativeGoogleOutcome.signedIn;
      auth.emitSignedInAfterLaunch = true;
      final c = build();
      await c.signInWithProvider(CloudOAuthProvider.github);

      expect(auth.calls, ['signInWithGithub']);
    });

    test('apple never tries the picker', () async {
      auth.nativeGoogleOutcome = NativeGoogleOutcome.signedIn;
      auth.emitSignedInAfterLaunch = true;
      final c = build();
      await c.signInWithProvider(CloudOAuthProvider.apple);

      expect(auth.calls, ['signInWithApple']);
    });

    test('x never tries the picker', () async {
      auth.nativeGoogleOutcome = NativeGoogleOutcome.signedIn;
      auth.emitSignedInAfterLaunch = true;
      final c = build();
      await c.signInWithProvider(CloudOAuthProvider.twitter);

      expect(auth.calls, ['signInWithTwitter']);
    });

    test('asks for email when oauth returns none', () async {
      auth.user = const CloudUser(id: 'u', provider: 'x');
      auth.emitSignedInAfterLaunch = true;
      final c = build();
      await c.signInWithProvider(CloudOAuthProvider.twitter);
      expect(c.state.collectEmail, isTrue);
      expect(c.state.outcome, isNull);
    });

    test('native google without email asks for one', () async {
      auth.user = const CloudUser(id: 'u', provider: 'google');
      auth.nativeGoogleOutcome = NativeGoogleOutcome.signedIn;
      final c = build();
      await c.signInWithProvider(CloudOAuthProvider.google);
      expect(c.state.collectEmail, isTrue);
      expect(c.state.outcome, isNull);
    });
  });

  group('missing email', () {
    test('refuses an address that already has an account', () async {
      auth.emailRegistered = true;
      final c = SignInController(
        authService: auth,
        lastUsed: lastUsed,
        collectEmail: true,
      );
      await c.submitMissingEmail('taken@b.co');
      expect(auth.calls, ['emailIsRegistered']);
      expect(c.state.errorKey, AuthErrorKeys.alreadyRegistered);
      expect(c.state.collectEmail, isTrue);
    });

    test('sends confirmation after a free address', () async {
      auth.user = const CloudUser(id: 'u', provider: 'x');
      final c = SignInController(
        authService: auth,
        lastUsed: lastUsed,
        collectEmail: true,
      );
      await c.submitMissingEmail('new@b.co');
      expect(auth.lastUpdatedEmail, 'new@b.co');
      expect(c.state.panel, SignInPanel.awaitingConfirmation);
      expect(c.state.emailLinkPending, isTrue);
      expect(c.state.collectEmail, isFalse);
    });
  });

  group('last used', () {
    test('email sign-in is remembered', () async {
      final c = build();
      await c.submit(email: 'a@b.co', password: 'secret1');
      expect(await lastUsed.read(), LastUsedAuthMethod.email);
    });

    test('google oauth is remembered', () async {
      auth.emitSignedInAfterLaunch = true;
      final c = build();
      await c.signInWithProvider(CloudOAuthProvider.github);
      expect(await lastUsed.read(), LastUsedAuthMethod.github);
    });

    test('a cancelled oauth is not remembered', () async {
      final c = build(timeout: const Duration(seconds: 2));
      final attempt = c.signInWithProvider(CloudOAuthProvider.apple);
      await Future<void>.delayed(Duration.zero);
      c.cancelPendingExternalAuth();
      await attempt;
      expect(await lastUsed.read(), isNull);
    });

    test('hydrate surfaces a stored method', () async {
      final stored = LastUsedAuthStore.memory(LastUsedAuthMethod.apple);
      final c = SignInController(authService: auth, lastUsed: stored);
      await c.hydrateLastUsed();
      expect(c.state.lastUsedMethod, LastUsedAuthMethod.apple);
    });
  });

  group('dismiss semantics', () {
    test('nothing sent yet means a dismiss is a real cancel', () async {
      final c = build();
      await c.submit(email: 'a@b.co', password: 'secret1');
      // Success sets an outcome, so start over for the untouched case.
      final fresh = build();
      expect(fresh.state.emailLinkPending, isFalse);
      expect(c.state.emailLinkPending, isFalse);
    });

    test('gesture dismissal is blocked mid-request but not while waiting', () {
      final c = build();
      expect(c.state.canPop, isTrue);
      expect(
        const SignInFormState(busy: true).canPop,
        isFalse,
        reason: 'a request is in flight',
      );
      expect(
        const SignInFormState(
          busy: true,
          panel: SignInPanel.magicLinkSent,
        ).canPop,
        isTrue,
        reason: 'waiting on an email must not trap the user',
      );
    });
  });
}

class _FixedDeviceId implements DeviceIdSource {
  const _FixedDeviceId(this.id);
  final String id;
  @override
  String get platform => 'web';
  @override
  Future<String> readOrCreate() async => id;
}

class _MemoryStore implements GuestRecoveryStore {
  String? value;
  @override
  Future<void> save(String token) async => value = token;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> clear() async => value = null;
}

class _ClaimAuth implements CloudAuth {
  CloudUser? user;
  int claimCalls = 0;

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
  Future<void> claimGuestFromDevice(String deviceId) async {
    claimCalls += 1;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}
