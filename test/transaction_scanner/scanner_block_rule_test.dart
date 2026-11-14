import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/features/transaction_scanner/domain/scanner_filter_rule.dart';
import 'package:hisab/features/transaction_scanner/domain/sender_rule.dart';
import 'package:hisab/features/transaction_scanner/services/sender_filters.dart';
import 'package:hisab/features/transaction_scanner/utils/scanner_text.dart';
import 'package:hisab/features/transaction_scanner/utils/suggested_apps.dart';

void main() {
  final createdAt = DateTime(2026, 1, 1);

  group('ScannerFilterRule.matches', () {
    test('matches every message from the exact sender when no word is set', () {
      final rule = ScannerFilterRule(
        id: 'sender',
        senderPackage: 'com.bank.app',
        createdAt: createdAt,
      );

      expect(
        rule.matches(
          packageName: 'com.bank.app',
          text: 'Your balance is 100 SAR',
        ),
        isTrue,
      );
      expect(
        rule.matches(
          packageName: 'com.other.app',
          text: 'Your balance is 100 SAR',
        ),
        isFalse,
      );
      expect(rule.blocksEntireSender, isTrue);
    });

    test('matches a sender and word case-insensitively', () {
      final rule = ScannerFilterRule(
        id: 'word',
        senderPackage: 'com.bank.app',
        word: 'Promotional offer',
        createdAt: createdAt,
      );

      expect(
        rule.matches(
          packageName: 'com.bank.app',
          text: 'PROMOTIONAL OFFER: save 20%',
        ),
        isTrue,
      );
      expect(
        rule.matches(packageName: 'com.bank.app', text: 'Paid 20.00 SAR'),
        isFalse,
      );
      expect(rule.blocksEntireSender, isFalse);
    });

    test('blank words behave as sender-wide rules', () {
      final rule = ScannerFilterRule(
        id: 'blank',
        senderPackage: 'com.bank.app',
        word: '  ',
        createdAt: createdAt,
      );

      expect(rule.blocksEntireSender, isTrue);
      expect(
        rule.matches(packageName: 'com.bank.app', text: 'anything'),
        isTrue,
      );

      final cleared = rule.copyWith(clearWord: true);
      expect(cleared.blocksEntireSender, isTrue);
    });

    test('regex rules match patterns and never throw on bad input', () {
      final rule = ScannerFilterRule(
        id: 'regex',
        senderPackage: 'com.bank.app',
        word: r'OTP\s*\d{4,6}',
        isRegex: true,
        createdAt: createdAt,
      );
      expect(
        rule.matches(packageName: 'com.bank.app', text: 'Your otp 123456'),
        isTrue,
      );
      expect(
        rule.matches(packageName: 'com.bank.app', text: 'Paid 25 SAR'),
        isFalse,
      );

      final broken = rule.copyWith(word: '(unclosed');
      expect(broken.compiledRegex, isNull);
      expect(
        broken.matches(packageName: 'com.bank.app', text: '(unclosed'),
        isFalse,
      );
    });

    test('messaging allow rules match the sender title, not the body', () {
      final rule = ScannerFilterRule(
        id: 'bank',
        senderPackage: 'com.google.android.apps.messaging',
        kind: ScannerFilterKind.allow,
        word: 'Al Rajhi',
        createdAt: createdAt,
      );
      expect(rule.matchesSenderName, isTrue);
      expect(
        rule.matches(
          packageName: 'com.google.android.apps.messaging',
          text: 'Purchase of 20 SAR at Cafe',
          senderTitle: 'AlRajhiBank',
        ),
        isTrue,
      );
      expect(
        rule.matches(
          packageName: 'com.google.android.apps.messaging',
          text: 'Paid 20 SAR at Al Rajhi',
          senderTitle: 'Mom',
        ),
        isFalse,
      );
    });

    test('allow rules are not sender-wide blocks', () {
      final rule = ScannerFilterRule(
        id: 'allow',
        senderPackage: 'com.bank.app',
        kind: ScannerFilterKind.allow,
        word: 'purchase',
        createdAt: createdAt,
      );
      expect(rule.isAllow, isTrue);
      expect(rule.blocksEntireSender, isFalse);
      expect(ScannerFilterKind.fromStorage('allow'), ScannerFilterKind.allow);
      expect(ScannerFilterKind.fromStorage(null), ScannerFilterKind.block);
    });
  });

  group('evaluateSenderFilters', () {
    final sender = SenderRule(
      id: 's',
      packageName: 'com.bank.app',
      createdAt: createdAt,
    );

    test('allows when no rules apply', () {
      final decision = evaluateSenderFilters(
        packageName: 'com.bank.app',
        text: 'Paid 20 SAR',
        sender: sender,
        rules: const [],
      );
      expect(decision.allowed, isTrue);
      expect(decision.reason, isNull);
    });

    test('block word wins and reports the matched rule', () {
      final block = ScannerFilterRule(
        id: 'b',
        senderPackage: 'com.bank.app',
        word: 'promo',
        createdAt: createdAt,
      );
      final decision = evaluateSenderFilters(
        packageName: 'com.bank.app',
        text: 'PROMO: 50% off',
        sender: sender,
        rules: [block],
      );
      expect(decision.verdict, SenderFilterVerdict.blockedWord);
      expect(decision.matchedRule?.id, 'b');
      expect(decision.reason, 'blocked_word');
    });

    test('allow-list mode drops text that matches no allow rule', () {
      final allowSender = sender.copyWith(
        filterMode: SenderFilterMode.allowWords,
      );
      final allow = ScannerFilterRule(
        id: 'a',
        senderPackage: 'com.bank.app',
        kind: ScannerFilterKind.allow,
        word: 'purchase',
        createdAt: createdAt,
      );
      expect(
        evaluateSenderFilters(
          packageName: 'com.bank.app',
          text: 'Purchase of 20 SAR',
          sender: allowSender,
          rules: [allow],
        ).allowed,
        isTrue,
      );
      final dropped = evaluateSenderFilters(
        packageName: 'com.bank.app',
        text: 'Balance enquiry 20 SAR',
        sender: allowSender,
        rules: [allow],
      );
      expect(dropped.verdict, SenderFilterVerdict.notAllowed);
      expect(dropped.reason, 'not_in_allow_list');
    });

    test('allow-list mode with no allow rules behaves like all', () {
      final allowSender = sender.copyWith(
        filterMode: SenderFilterMode.allowWords,
      );
      expect(
        evaluateSenderFilters(
          packageName: 'com.bank.app',
          text: 'anything',
          sender: allowSender,
          rules: const [],
        ).allowed,
        isTrue,
      );
    });

    test('block rules beat allow rules', () {
      final allowSender = sender.copyWith(
        filterMode: SenderFilterMode.allowWords,
      );
      final rules = [
        ScannerFilterRule(
          id: 'a',
          senderPackage: 'com.bank.app',
          kind: ScannerFilterKind.allow,
          word: 'purchase',
          createdAt: createdAt,
        ),
        ScannerFilterRule(
          id: 'b',
          senderPackage: 'com.bank.app',
          word: 'declined',
          createdAt: createdAt,
        ),
      ];
      final decision = evaluateSenderFilters(
        packageName: 'com.bank.app',
        text: 'Purchase declined 20 SAR',
        sender: allowSender,
        rules: rules,
      );
      expect(decision.verdict, SenderFilterVerdict.blockedWord);
    });

    test('messaging allow-list ignores body mentions of a bank', () {
      final sms = SenderRule(
        id: 'sms',
        packageName: 'com.google.android.apps.messaging',
        filterMode: SenderFilterMode.allowWords,
        createdAt: createdAt,
      );
      final allow = ScannerFilterRule(
        id: 'a',
        senderPackage: 'com.google.android.apps.messaging',
        kind: ScannerFilterKind.allow,
        word: 'Al Rajhi',
        createdAt: createdAt,
      );
      expect(
        evaluateSenderFilters(
          packageName: 'com.google.android.apps.messaging',
          text: 'Paid 20 SAR at Al Rajhi',
          senderTitle: 'Mom',
          sender: sms,
          rules: [allow],
        ).verdict,
        SenderFilterVerdict.notAllowed,
      );
      expect(
        evaluateSenderFilters(
          packageName: 'com.google.android.apps.messaging',
          text: 'Purchase of 20 SAR',
          senderTitle: 'AL-RAJHI',
          sender: sms,
          rules: [allow],
        ).allowed,
        isTrue,
      );
    });
  });

  test('nativeBlockWordsByPackage exports only plain enabled block words', () {
    final rules = [
      ScannerFilterRule(
        id: '1',
        senderPackage: 'a',
        word: 'promo',
        createdAt: createdAt,
      ),
      ScannerFilterRule(
        id: '2',
        senderPackage: 'a',
        word: r'\d+',
        isRegex: true,
        createdAt: createdAt,
      ),
      ScannerFilterRule(
        id: '3',
        senderPackage: 'a',
        word: 'off',
        enabled: false,
        createdAt: createdAt,
      ),
      ScannerFilterRule(
        id: '4',
        senderPackage: 'b',
        kind: ScannerFilterKind.allow,
        word: 'purchase',
        createdAt: createdAt,
      ),
      ScannerFilterRule(id: '5', senderPackage: 'b', createdAt: createdAt),
    ];
    expect(nativeBlockWordsByPackage(rules), {
      'a': ['promo'],
    });
  });

  test('nativeAllowWordsByPackage exports messaging allow words only', () {
    final rules = [
      ScannerFilterRule(
        id: '1',
        senderPackage: 'com.google.android.apps.messaging',
        kind: ScannerFilterKind.allow,
        word: 'Al Rajhi',
        createdAt: createdAt,
      ),
      ScannerFilterRule(
        id: '2',
        senderPackage: 'com.bank.app',
        kind: ScannerFilterKind.allow,
        word: 'purchase',
        createdAt: createdAt,
      ),
      ScannerFilterRule(
        id: '3',
        senderPackage: 'com.google.android.apps.messaging',
        word: 'otp',
        createdAt: createdAt,
      ),
    ];
    expect(nativeAllowWordsByPackage(rules), {
      'com.google.android.apps.messaging': ['Al Rajhi'],
    });
  });

  test('normalized bank names ignore spaces and punctuation', () {
    expect(
      isMessagingScannerPackage('com.google.android.apps.messaging'),
      isTrue,
    );
    expect(isMessagingScannerPackage('com.alrajhibank.retail'), isFalse);
    expect(scannerNormalizedContains('AlRajhiBank', 'Al Rajhi'), isTrue);
    expect(scannerNormalizedContains('SNB AlAhli', 'SNB'), isTrue);
    expect(scannerNormalizedContains('Mom', 'Al Rajhi'), isFalse);
  });
}
