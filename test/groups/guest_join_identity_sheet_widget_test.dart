import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/features/groups/widgets/guest_join_identity_sheet.dart';
import 'package:hisab_backend/hisab_backend.dart';

import '../support/fake_cloud.dart';
import '../widget_test_helpers.dart';

void main() {
  setUpAll(() {
    EasyLocalization.logger.enableBuildModes = [];
  });

  tearDown(clearCloudBackend);

  testWidgets('can type a name or pick an unlinked person', (tester) async {
    registerCloudBackend(
      FakeCloudBackend(
        invites: FakeCloudInvites(
          onClaimableParticipants: (_) async => [
            {'id': 'p-sara', 'name': 'Sara', 'avatar_id': null},
          ],
        ),
      ),
    );

    GuestJoinIdentity? chosen;
    await tester.pumpWidget(
      EasyLocalization(
        path: 'assets/translations',
        supportedLocales: testSupportedLocales,
        fallbackLocale: const Locale('en'),
        startLocale: const Locale('en'),
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  chosen = await showGuestJoinIdentitySheet(
                    context,
                    token: 'invite-token-aaaaaaa',
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('Sara'), findsOneWidget);
    expect(find.text('Linked Member'), findsNothing);

    await tester.enterText(find.byType(TextField), 'Nour');
    await tester.pump();
    final joinButton = find.widgetWithText(
      FilledButton,
      'invite_join_without_account',
    );
    expect(joinButton, findsOneWidget);
    await tester.tap(joinButton);
    await tester.pumpAndSettle();
    expect(chosen?.name, 'Nour');
    expect(chosen?.participantId, isNull);

    chosen = null;
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sara'));
    await tester.pump();
    await tester.tap(
      find.widgetWithText(FilledButton, 'invite_join_without_account'),
    );
    await tester.pumpAndSettle();
    expect(chosen?.participantId, 'p-sara');
    expect(chosen?.name, isNull);
  });

  testWidgets('reuses the sheet with preset people and confirm copy', (
    tester,
  ) async {
    GuestJoinIdentity? chosen;
    await tester.pumpWidget(
      EasyLocalization(
        path: 'assets/translations',
        supportedLocales: testSupportedLocales,
        fallbackLocale: const Locale('en'),
        startLocale: const Locale('en'),
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  chosen = await showGuestJoinIdentitySheet(
                    context,
                    people: [
                      {'id': 'p-ali', 'name': 'Ali', 'avatar_id': null},
                    ],
                    titleKey: 'guest_not_this_person',
                    confirmKey: 'guest_reassign_confirm',
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Ali'), findsOneWidget);
    expect(find.text('Sara'), findsNothing);
    await tester.tap(find.text('Ali'));
    await tester.pump();
    await tester.tap(
      find.widgetWithText(FilledButton, 'guest_reassign_confirm'),
    );
    await tester.pumpAndSettle();
    expect(chosen?.participantId, 'p-ali');
    expect(chosen?.displayName, 'Ali');
  });
}
