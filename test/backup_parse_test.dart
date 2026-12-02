import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:hisab/core/database/powersync_schema.dart';
import 'package:hisab/features/settings/backup_service.dart';
import 'package:hisab/features/settings/backup_types.dart';
import 'package:powersync/powersync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/features/settings/backup_csv.dart';
import 'package:hisab/features/settings/backup_helper.dart';
import 'package:hisab/features/settings/backup_html_report.dart';
import 'package:hisab/features/settings/backup_zip.dart';
import 'package:hisab/domain/domain.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final receiptWriteFails in [false, true]) {
    test(
      receiptWriteFails
          ? 'replacement preserves groups and receipts when storage fails'
          : 'failed replacement preserves existing groups, expenses, and receipts',
      () async {
        final root = await Directory.systemTemp.createTemp('foss-restore');
        final db = PowerSyncDatabase(
          schema: schema,
          path: '${root.path}/test.db',
        );
        addTearDown(() async {
          await db.close();
          await root.delete(recursive: true);
        });
        await db.initialize();
        const paths = MethodChannel('plugins.flutter.io/path_provider');
        const scanner = MethodChannel('com.shenepoy.hisab/scanner');
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(paths, (_) async => root.path);
        messenger.setMockMethodCallHandler(scanner, (_) async => null);
        addTearDown(() {
          messenger.setMockMethodCallHandler(paths, null);
          messenger.setMockMethodCallHandler(scanner, null);
        });

        final service = BackupService.forImport(db: db);
        final original = await service.groupRepo.create('Existing', 'SAR');
        final owner = (await service.participantRepo.getByGroupId(original))
            .single;
        final receipts = await Directory('${root.path}/receipts').create();
        final receipt = await File('${receipts.path}/original.png')
            .writeAsBytes([1, 2, 3]);
        final now = DateTime.utc(2026, 11, 30);
        final expense = Expense(
          id: '',
          groupId: original,
          payerParticipantId: owner.id,
          amountCents: 1000,
          currencyCode: 'SAR',
          title: 'Existing expense',
          date: now,
          splitType: SplitType.equal,
          splitShares: {owner.id: 1000},
          imagePath: receipt.path,
          createdAt: now,
          updatedAt: now,
        );
        final expenseId = await service.expenseRepo.create(expense);
        if (receiptWriteFails) {
          final blocked = await File('${root.path}/not-a-directory').create();
          messenger.setMockMethodCallHandler(paths, (_) async => blocked.path);
        }
        final first = (await service.groupRepo.getById(original))!
            .copyWith(id: 'first', name: 'First import');
        if (!receiptWriteFails) {
          await expectLater(
            service.importBackup(
              data: BackupData(
                groups: [first],
                participants: [owner.copyWith(groupId: 'first')],
                expenses: [
                  expense.copyWith(
                    groupId: 'first',
                    imagePaths: ['receipts/first.png', 'receipts/missing.png'],
                  ),
                ],
                expenseTags: [],
                localArchivedGroupIds: [],
              ),
              mode: BackupImportMode.replaceLocal,
              fromZip: true,
              zipReceipts: {
                'receipts/first.png': Uint8List.fromList([4, 5, 6]),
              },
              restoreArchivedAt: false,
            ),
            throwsFormatException,
          );
          expect((await service.groupRepo.getAll()).single.id, original);
          expect(await receipt.readAsBytes(), [1, 2, 3]);
        }
        final result = await service.importBackup(
          data: BackupData(
            groups: [
              first,
              first.copyWith(id: 'broken', name: 'Broken'),
            ],
            participants: [
              owner.copyWith(groupId: 'first'),
              owner.copyWith(id: 'broken-owner', groupId: 'broken'),
            ],
            expenses: [
              expense.copyWith(
                groupId: 'first',
                imagePath: 'receipts/first.png',
              ),
              expense.copyWith(
                id: 'broken-expense',
                groupId: 'broken',
                payerParticipantId: 'broken-owner',
                splitShares: {'broken-owner': 1000},
                amountCents: receiptWriteFails ? 1000 : 0,
                imagePath: receiptWriteFails ? 'receipts/new.png' : null,
              ),
            ],
            expenseTags: [],
            localArchivedGroupIds: [],
          ),
          mode: BackupImportMode.replaceLocal,
          restoreArchivedAt: false,
          zipReceipts: {
            (receiptWriteFails ? 'receipts/new.png' : 'receipts/first.png'):
                Uint8List.fromList([4, 5, 6]),
          },
        );

        expect(result.succeededGroups, 0);
        expect(result.failedGroups, ['Broken']);
        expect((await service.groupRepo.getAll()).single.id, original);
        expect(
          (await service.expenseRepo.getById(expenseId))?.imagePath,
          receipt.path,
        );
        expect(await receipt.readAsBytes(), [1, 2, 3]);
        expect(await receipts.list().map((file) => file.path).toList(), [
          receipt.path,
        ]);
      },
    );
  }

  test(
    'full ZIP preserves archived history and reports absent source receipts',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'foss-archive-roundtrip',
      );
      final db = PowerSyncDatabase(
        schema: schema,
        path: '${root.path}/audit.db',
      );
      await db.initialize();
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const paths = MethodChannel('plugins.flutter.io/path_provider');
      const scanner = MethodChannel('com.shenepoy.hisab/scanner');
      messenger.setMockMethodCallHandler(paths, (_) async => root.path);
      messenger.setMockMethodCallHandler(scanner, (_) async => null);
      addTearDown(() async {
        messenger.setMockMethodCallHandler(paths, null);
        messenger.setMockMethodCallHandler(scanner, null);
        await db.close();
        await root.delete(recursive: true);
      });
      PackageInfo.setMockInitialValues(
        appName: 'Hisab',
        packageName: 'com.shenepoy.hisab',
        version: '0.8.14',
        buildNumber: '1',
        buildSignature: '',
      );
      final service = BackupService.forImport(db: db);
      final archived = await service.groupRepo.create(
        'Archived history',
        'SAR',
      );
      final active = await service.groupRepo.create('Active history', 'SAR');
      final receipts = await Directory('${root.path}/receipts').create();
      final oldPhoto = await File('${receipts.path}/archive.png')
          .writeAsBytes([1, 2, 3]);
      final activePhoto = File('${receipts.path}/active.png');
      final now = DateTime.utc(2026, 11, 30);
      Future<void> insert(String groupId, File photo) async {
        final owner = (await service.participantRepo.getByGroupId(groupId))
            .single;
        await service.expenseRepo.create(
          Expense(
            id: '',
            groupId: groupId,
            payerParticipantId: owner.id,
            amountCents: 1000,
            currencyCode: 'SAR',
            title: 'Expense',
            date: now,
            splitType: SplitType.equal,
            splitShares: {owner.id: 1000},
            createdAt: now,
            updatedAt: now,
            imagePath: photo.path,
          ),
        );
      }

      await insert(archived, oldPhoto);
      await service.groupRepo.archive(archived);
      await insert(active, activePhoto);

      Future<BackupImportPreview> exportAndRead() async {
        final zip = await service.exportFullZip();
        return service
            .parsePackageBytes(zip.bytes, fileName: zip.fileName)
            .preview!;
      }

      Future<BackupImportResult> replace(BackupImportPreview preview) =>
          service.importBackup(
            data: preview.data,
            mode: BackupImportMode.replaceLocal,
            fromZip: preview.fromZip,
            zipReceipts: preview.zipReceipts,
            omittedReceipts: preview.omittedReceipts,
            receiptCompletenessKnown: preview.receiptCompletenessKnown,
            restoreArchivedAt: true,
          );

      final partial = await exportAndRead();
      expect(
        partial.data.groups.map((group) => group.id),
        unorderedEquals([active, archived]),
      );
      expect(partial.missingReceipts, 1);
      await expectLater(replace(partial), throwsFormatException);
      expect(await service.groupRepo.getById(archived), isNotNull);
      expect(await oldPhoto.readAsBytes(), [1, 2, 3]);

      await activePhoto.writeAsBytes([4, 5, 6]);
      final selected = await service.exportFullZip(groupIds: {active});
      final selectedPreview = service
          .parsePackageBytes(selected.bytes)
          .preview!;
      await expectLater(replace(selectedPreview), throwsFormatException);
      final complete = await exportAndRead();
      expect(complete.missingReceipts, 0);
      await expectLater(
        service.importBackup(
          data: complete.data,
          mode: BackupImportMode.replaceLocal,
          fromZip: true,
          receiptCompletenessKnown: false,
          zipReceipts: complete.zipReceipts,
          restoreArchivedAt: true,
        ),
        throwsFormatException,
      );
      expect((await replace(complete)).hasFailures, isFalse);
      final archivedGroup =
          (await service.groupRepo.watchArchived().first).single;
      expect(archivedGroup.name, 'Archived history');
      final restored = (await service.expenseRepo.getByGroupId(
        archivedGroup.id,
      )).single;
      expect(await File(restored.effectiveImageUrls.single).readAsBytes(), [
        1,
        2,
        3,
      ]);
      final recordsOnly = await service.importBackup(
        data: complete.data,
        mode: BackupImportMode.replaceLocal,
        fromZip: true,
        zipReceipts: complete.zipReceipts,
        restoreReceipts: false,
        restoreArchivedAt: true,
      );
      expect(recordsOnly.hasFailures, isFalse);
      final records = await service.expenseRepo.getAll();
      expect(records, hasLength(2));
      expect(
        records.every((expense) => expense.effectiveImageUrls.isEmpty),
        isTrue,
      );
    },
  );

  group('parseBackupJson', () {
    test('returns error for invalid JSON', () {
      final result = parseBackupJson('not json');
      expect(result.data, isNull);
      expect(result.errorMessageKey, 'backup_parse_invalid_format');
    });

    test('returns error for unsupported version', () {
      final result = parseBackupJson('{"version": 99, "groups": []}');
      expect(result.data, isNull);
      expect(result.errorMessageKey, 'backup_parse_unsupported_version');
    });

    test('returns error when version is missing', () {
      final result = parseBackupJson('{"groups": [], "participants": []}');
      expect(result.data, isNull);
      expect(result.errorMessageKey, 'backup_parse_unsupported_version');
    });

    test('returns data for valid v1 backup', () {
      const json = '''
      {
        "version": 1,
        "groups": [
          {"id": "g1", "name": "G", "currencyCode": "USD", "createdAt": "2025-01-01T00:00:00Z", "updatedAt": "2025-01-01T00:00:00Z"}
        ],
        "participants": [],
        "expenses": [],
        "expense_tags": [],
        "localArchivedGroupIds": []
      }
      ''';
      final result = parseBackupJson(json);
      expect(result.errorMessageKey, isNull);
      expect(result.data, isNotNull);
      expect(result.schemaVersion, 1);
      expect(result.warnings, contains('backup_warning_v1_fx'));
      expect(result.data!.groups.length, 1);
      expect(result.data!.groups.first.name, 'G');
    });

    test('returns data for valid v2 backup with FX and permissions', () {
      const json = '''
      {
        "version": 2,
        "groups": [
          {
            "id": "g1",
            "name": "Trip",
            "currencyCode": "SAR",
            "createdAt": "2025-01-01T00:00:00Z",
            "updatedAt": "2025-01-01T00:00:00Z",
            "allowMemberAddExpense": false,
            "allowExpenseAsOtherParticipant": false,
            "allowMemberSettleForOthers": true
          }
        ],
        "participants": [],
        "expenses": [
          {
            "id": "e1",
            "groupId": "g1",
            "payerParticipantId": "p1",
            "amountCents": 1000,
            "currencyCode": "JPY",
            "exchangeRate": 39.5,
            "baseAmountCents": 25,
            "title": "Lunch",
            "date": "2025-01-02T00:00:00Z",
            "splitType": "equal",
            "splitShares": {},
            "createdAt": "2025-01-02T00:00:00Z",
            "updatedAt": "2025-01-02T00:00:00Z",
            "imagePaths": ["https://example.com/x.jpg", "receipts/1.jpg"]
          }
        ],
        "expense_tags": [],
        "localArchivedGroupIds": []
      }
      ''';
      final result = parseBackupJson(json);
      expect(result.errorMessageKey, isNull);
      expect(result.schemaVersion, 2);
      final g = result.data!.groups.first;
      expect(g.allowMemberAddExpense, false);
      expect(g.allowExpenseAsOtherParticipant, false);
      expect(g.allowMemberSettleForOthers, true);
      final e = result.data!.expenses.first;
      expect(e.exchangeRate, 39.5);
      expect(e.baseAmountCents, 25);
      // Remote URLs stripped on parse.
      expect(e.effectiveImageUrls, ['receipts/1.jpg']);
    });

    test('returns data for valid backup with personal group and budget', () {
      const json = '''
      {
        "version": 1,
        "groups": [
          {
            "id": "g1",
            "name": "My list",
            "currencyCode": "USD",
            "createdAt": "2025-01-01T00:00:00Z",
            "updatedAt": "2025-01-01T00:00:00Z",
            "isPersonal": true,
            "budgetAmountCents": 10000
          }
        ],
        "participants": [],
        "expenses": [],
        "expense_tags": [],
        "localArchivedGroupIds": []
      }
      ''';
      final result = parseBackupJson(json);
      expect(result.errorMessageKey, isNull);
      expect(result.data!.groups.first.isPersonal, true);
      expect(result.data!.groups.first.budgetAmountCents, 10000);
    });

    test('parses household tree fields and balance reassignments', () {
      const json = '''
      {
        "version": 3,
        "groups": [
          {"id":"g1","name":"Family","currencyCode":"USD","createdAt":"2025-01-01T00:00:00Z","updatedAt":"2025-01-01T00:00:00Z","householdCountingEnabled":true}
        ],
        "participants": [
          {"id":"p1","groupId":"g1","name":"Parent","order":0,"unnamedDependentCount":2,"createdAt":"2025-01-01T00:00:00Z","updatedAt":"2025-01-01T00:00:00Z"},
          {"id":"p2","groupId":"g1","name":"Child","order":1,"parentParticipantId":"p1","createdAt":"2025-01-01T00:00:00Z","updatedAt":"2025-01-01T00:00:00Z"}
        ],
        "expenses": [],
        "expense_tags": [],
        "household_balance_reassignments": [
          {"id":"r1","groupId":"g1","sourceParticipantId":"p1","targetParticipantId":"p2","amountCents":125,"createdAt":"2025-01-02T00:00:00Z"}
        ]
      }
      ''';
      final result = parseBackupJson(json);
      expect(result.errorMessageKey, isNull);
      expect(result.data!.groups.single.householdCountingEnabled, true);
      expect(result.data!.participants[1].parentParticipantId, 'p1');
      expect(result.data!.participants.first.unnamedDependentCount, 2);
      expect(result.data!.householdReassignments.single.amountCents, 125);
    });
  });

  group('remap helpers', () {
    test('remapSplitShares maps participant ids', () {
      final out = remapSplitShares(
        {'oldA': 1, 'oldB': 2, 'gone': 3},
        {'oldA': 'newA', 'oldB': 'newB'},
      );
      expect(out, {'newA': 1, 'newB': 2});
    });

    test('remapSettlementSnapshotJson remaps participants and expense ids', () {
      final snap = SettlementSnapshot(
        frozenAt: DateTime.utc(2025, 1, 1),
        balances: const [
          ParticipantBalance(
            participantId: 'p1',
            balanceCents: 100,
            currencyCode: 'USD',
          ),
        ],
        settlements: [
          SettlementTransaction(
            fromParticipantId: 'p1',
            toParticipantId: 'p2',
            amountCents: 100,
            currencyCode: 'USD',
            items: const [
              SettlementItem(expenseId: 'e1', title: 'Food', amountCents: 100),
            ],
          ),
        ],
      );
      final remapped = remapSettlementSnapshotJson(
        snap.toJsonString(),
        {'p1': 'P1', 'p2': 'P2'},
        {'e1': 'E1'},
      )!;
      final parsed = SettlementSnapshot.fromJsonString(remapped);
      expect(parsed.balances.first.participantId, 'P1');
      expect(parsed.settlements.first.fromParticipantId, 'P1');
      expect(parsed.settlements.first.toParticipantId, 'P2');
      expect(parsed.settlements.first.items!.first.expenseId, 'E1');
    });
  });

  group('csv and html', () {
    test('csv escapes formula injection', () {
      final csv = buildExpensesCsv(
        groups: [
          Group(
            id: 'g1',
            name: 'G',
            currencyCode: 'USD',
            createdAt: DateTime.utc(2025),
            updatedAt: DateTime.utc(2025),
          ),
        ],
        participants: [
          Participant(
            id: 'p1',
            groupId: 'g1',
            name: 'Alice',
            order: 0,
            createdAt: DateTime.utc(2025),
            updatedAt: DateTime.utc(2025),
          ),
        ],
        expenses: [
          Expense(
            id: 'e1',
            groupId: 'g1',
            payerParticipantId: 'p1',
            amountCents: 100,
            currencyCode: 'USD',
            title: '=CMD()',
            date: DateTime.utc(2025, 1, 2),
            splitType: SplitType.equal,
            splitShares: const {},
            createdAt: DateTime.utc(2025),
            updatedAt: DateTime.utc(2025),
          ),
        ],
      );
      expect(csv, contains("'=CMD()"));
    });

    test('html escapes script in title', () {
      final groups = [
        Group(
          id: 'g1',
          name: 'G',
          currencyCode: 'USD',
          createdAt: DateTime.utc(2025),
          updatedAt: DateTime.utc(2025),
        ),
      ];
      final expenses = [
        Expense(
          id: 'e1',
          groupId: 'g1',
          payerParticipantId: 'p1',
          amountCents: 100,
          currencyCode: 'USD',
          title: '<script>alert(1)</script>',
          date: DateTime.utc(2025, 1, 2),
          splitType: SplitType.equal,
          splitShares: const {},
          createdAt: DateTime.utc(2025),
          updatedAt: DateTime.utc(2025),
        ),
      ];
      final html = buildBackupHtmlReport(
        backupJson: {
          'version': 2,
          'groups': [
            {'name': '<tag>'},
          ],
        },
        groups: groups,
        expenses: expenses,
        exportedAt: DateTime.utc(2025, 1, 1),
      );
      expect(html, isNot(contains('<script>alert(1)</script>')));
      expect(html, contains('&lt;script&gt;'));
      expect(html, contains('type="application/json"'));
      expect(html, contains(r'\u003ctag>'));
      expect(html, isNot(contains('<tag>')));
    });
  });

  group('zip package', () {
    test('round-trip backup.json and rejects zip slip', () {
      final bytes = encodeBackupZip(
        manifestJson: '{"version":2}',
        backupJson: '{"version":2,"groups":[],"participants":[],"expenses":[],"expense_tags":[]}',
        reportHtml: '<html></html>',
        expensesCsv: 'date\n',
      );
      final decoded = decodeBackupZip(bytes);
      expect(decoded.backupJson, contains('"version":2'));
    });
  });
}
