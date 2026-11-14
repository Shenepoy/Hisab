import 'dart:convert';

enum PaymentDestinationType {
  bankTransfer('bank_transfer'),
  wallet('wallet'),
  paymentLink('payment_link');

  const PaymentDestinationType(this.value);

  final String value;

  static PaymentDestinationType fromValue(Object? value) {
    return PaymentDestinationType.values.firstWhere(
      (type) => type.value == value?.toString(),
      orElse: () => PaymentDestinationType.bankTransfer,
    );
  }
}

/// A non-sensitive copy of a payment destination stored on a transfer.
class PaymentDestinationSnapshot {
  const PaymentDestinationSnapshot({
    required this.destinationId,
    required this.type,
    required this.label,
    required this.maskedIdentifier,
    this.provider,
  });

  final String? destinationId;
  final PaymentDestinationType type;
  final String label;
  final String? provider;
  final String maskedIdentifier;

  Map<String, dynamic> toJson() => {
    'destinationId': destinationId,
    'type': type.value,
    'label': label,
    'provider': provider,
    'maskedIdentifier': maskedIdentifier,
  };

  String toJsonString() => jsonEncode(toJson());

  factory PaymentDestinationSnapshot.fromJson(Map<String, dynamic> json) {
    return PaymentDestinationSnapshot(
      destinationId: json['destinationId'] as String?,
      type: PaymentDestinationType.fromValue(json['type']),
      label: (json['label'] as String? ?? '').trim(),
      provider: (json['provider'] as String?)?.trim(),
      maskedIdentifier: (json['maskedIdentifier'] as String? ?? '').trim(),
    );
  }

  static PaymentDestinationSnapshot? fromJsonString(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(value);
      if (decoded is! Map) return null;
      return PaymentDestinationSnapshot.fromJson(
        Map<String, dynamic>.from(decoded),
      );
    } catch (_) {
      return null;
    }
  }
}

class PaymentDestination {
  const PaymentDestination({
    required this.id,
    required this.ownerUserId,
    required this.type,
    required this.label,
    required this.isActive,
    required this.isDefault,
    this.accountHolderName,
    this.bankName,
    this.iban,
    this.accountNumber,
    this.routingCode,
    this.branchCode,
    this.walletProvider,
    this.walletHandle,
    this.walletPhone,
    this.paymentUrl,
    this.instructions,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String ownerUserId;
  final PaymentDestinationType type;
  final String label;
  final bool isActive;
  final bool isDefault;

  final String? accountHolderName;
  final String? bankName;
  final String? iban;
  final String? accountNumber;
  final String? routingCode;
  final String? branchCode;

  final String? walletProvider;
  final String? walletHandle;
  final String? walletPhone;

  final String? paymentUrl;
  final String? instructions;
  final DateTime createdAt;
  final DateTime updatedAt;

  String? get provider {
    switch (type) {
      case PaymentDestinationType.bankTransfer:
        return _trimOrNull(bankName);
      case PaymentDestinationType.wallet:
        return _trimOrNull(walletProvider);
      case PaymentDestinationType.paymentLink:
        final url = Uri.tryParse(paymentUrl?.trim() ?? '');
        return url?.host.isNotEmpty == true ? url!.host : null;
    }
  }

  String get maskedIdentifier {
    switch (type) {
      case PaymentDestinationType.bankTransfer:
        final value = _compact(iban);
        return value.length <= 4
            ? '••••'
            : '•••• ${value.substring(value.length - 4)}';
      case PaymentDestinationType.wallet:
        final value = _trimOrNull(walletHandle) ?? _compact(walletPhone);
        return _mask(value);
      case PaymentDestinationType.paymentLink:
        return provider ?? '••••';
    }
  }

  String? get validationError {
    if (label.trim().isEmpty || label.trim().length > 100) {
      return 'label';
    }
    switch (type) {
      case PaymentDestinationType.bankTransfer:
        if (_trimOrNull(accountHolderName) == null ||
            _trimOrNull(bankName) == null ||
            !_isValidIban(iban)) {
          return 'bank';
        }
      case PaymentDestinationType.wallet:
        if (_trimOrNull(walletProvider) == null ||
            (_trimOrNull(walletHandle) == null &&
                _trimOrNull(walletPhone) == null)) {
          return 'wallet';
        }
      case PaymentDestinationType.paymentLink:
        final uri = Uri.tryParse(paymentUrl?.trim() ?? '');
        if (uri == null ||
            uri.scheme.toLowerCase() != 'https' ||
            uri.host.isEmpty ||
            uri.userInfo.isNotEmpty) {
          return 'link';
        }
    }
    return null;
  }

  bool get isValid => validationError == null;

  PaymentDestinationSnapshot toSnapshot() => PaymentDestinationSnapshot(
    destinationId: id.isEmpty ? null : id,
    type: type,
    label: label.trim(),
    provider: provider,
    maskedIdentifier: maskedIdentifier,
  );

  Map<String, dynamic> toRow({required String id, required DateTime now}) => {
    'id': id,
    'owner_user_id': ownerUserId,
    'destination_type': type.value,
    'label': label.trim(),
    'is_active': isActive,
    'is_default': isDefault,
    'account_holder_name': _trimOrNull(accountHolderName),
    'bank_name': _trimOrNull(bankName),
    'iban': _trimOrNull(_normalizedIban(iban)),
    'account_number': _trimOrNull(accountNumber),
    'routing_code': _trimOrNull(routingCode),
    'branch_code': _trimOrNull(branchCode),
    'wallet_provider': _trimOrNull(walletProvider),
    'wallet_handle': _trimOrNull(walletHandle),
    'wallet_phone': _trimOrNull(walletPhone),
    'payment_url': _trimOrNull(paymentUrl),
    'instructions': _trimOrNull(instructions),
    'created_at': createdAt.toUtc().toIso8601String(),
    'updated_at': now.toUtc().toIso8601String(),
  };

  PaymentDestination copyWith({
    String? id,
    String? ownerUserId,
    PaymentDestinationType? type,
    String? label,
    bool? isActive,
    bool? isDefault,
    String? accountHolderName,
    String? bankName,
    String? iban,
    String? accountNumber,
    String? routingCode,
    String? branchCode,
    String? walletProvider,
    String? walletHandle,
    String? walletPhone,
    String? paymentUrl,
    String? instructions,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => PaymentDestination(
    id: id ?? this.id,
    ownerUserId: ownerUserId ?? this.ownerUserId,
    type: type ?? this.type,
    label: label ?? this.label,
    isActive: isActive ?? this.isActive,
    isDefault: isDefault ?? this.isDefault,
    accountHolderName: accountHolderName ?? this.accountHolderName,
    bankName: bankName ?? this.bankName,
    iban: iban ?? this.iban,
    accountNumber: accountNumber ?? this.accountNumber,
    routingCode: routingCode ?? this.routingCode,
    branchCode: branchCode ?? this.branchCode,
    walletProvider: walletProvider ?? this.walletProvider,
    walletHandle: walletHandle ?? this.walletHandle,
    walletPhone: walletPhone ?? this.walletPhone,
    paymentUrl: paymentUrl ?? this.paymentUrl,
    instructions: instructions ?? this.instructions,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  factory PaymentDestination.fromRow(Map<String, dynamic> row) {
    return PaymentDestination(
      id: row['id'] as String,
      ownerUserId: row['owner_user_id'] as String? ?? '',
      type: PaymentDestinationType.fromValue(row['destination_type']),
      label: row['label'] as String? ?? '',
      isActive: _asBool(row['is_active'], fallback: true),
      isDefault: _asBool(row['is_default']),
      accountHolderName: row['account_holder_name'] as String?,
      bankName: row['bank_name'] as String?,
      iban: row['iban'] as String?,
      accountNumber: row['account_number'] as String?,
      routingCode: row['routing_code'] as String?,
      branchCode: row['branch_code'] as String?,
      walletProvider: row['wallet_provider'] as String?,
      walletHandle: row['wallet_handle'] as String?,
      walletPhone: row['wallet_phone'] as String?,
      paymentUrl: row['payment_url'] as String?,
      instructions: row['instructions'] as String?,
      createdAt: _parseDate(row['created_at']),
      updatedAt: _parseDate(row['updated_at']),
    );
  }

  static DateTime _parseDate(Object? value) =>
      DateTime.tryParse(value?.toString() ?? '') ?? DateTime.now().toUtc();

  static bool _asBool(Object? value, {bool fallback = false}) {
    if (value == null) return fallback;
    if (value is bool) return value;
    if (value is num) return value != 0;
    return value.toString() == 'true' || value.toString() == '1';
  }

  static String? _trimOrNull(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  static String _compact(String? value) =>
      value?.replaceAll(RegExp(r'\s+'), '').trim() ?? '';

  static String _normalizedIban(String? value) => _compact(value).toUpperCase();

  static bool _isValidIban(String? value) {
    final iban = _normalizedIban(value);
    if (!RegExp(r'^[A-Z]{2}[0-9]{2}[A-Z0-9]{11,30}$').hasMatch(iban)) {
      return false;
    }
    final rearranged = '${iban.substring(4)}${iban.substring(0, 4)}';
    var remainder = 0;
    for (final character in rearranged.split('')) {
      final digits = RegExp(r'[A-Z]').hasMatch(character)
          ? (character.codeUnitAt(0) - 55).toString()
          : character;
      for (final digit in digits.split('')) {
        remainder = (remainder * 10 + int.parse(digit)) % 97;
      }
    }
    return remainder == 1;
  }

  static String _mask(String? value) {
    final compact = _compact(value);
    if (compact.length <= 4) return '••••';
    if (compact.length <= 7) {
      return '${compact.substring(0, 1)}••••${compact.substring(compact.length - 2)}';
    }
    return '${compact.substring(0, 2)}••••${compact.substring(compact.length - 2)}';
  }
}
