class RoutePaths {
  static const String home = '/';
  static const String homeModeBase = '/home';
  static const String settings = '/settings';

  /// Query key for [settingsFocus]. Settings consumes it once, then strips it.
  static const String settingsFocusParam = 'focus';

  /// Open Settings and jump to [settingKey] with the search highlight.
  static String settingsFocus(String settingKey) => Uri(
    path: settings,
    queryParameters: {settingsFocusParam: settingKey},
  ).toString();
  static const String profile = '/profile';
  static const String profileExpenses = '/profile/expenses';
  static const String profilePaymentDestinations =
      '/profile/payment-destinations';
  static const String onboarding = '/onboarding';
  static const String onboardingWelcome = '/onboarding/welcome';
  static const String onboardingPreferences = '/onboarding/preferences';
  static const String onboardingPermissions = '/onboarding/permissions';
  static const String onboardingConnect = '/onboarding/connect';
  static const String privacyPolicy = '/privacy-policy';
  static const String privacyFromOnboardingParam = 'from';
  static const String privacyFromOnboardingValue = 'onboarding';

  /// Privacy opened from the onboarding wizard so back returns to Connect.
  static String privacyPolicyFromOnboarding() => Uri(
    path: privacyPolicy,
    queryParameters: {privacyFromOnboardingParam: privacyFromOnboardingValue},
  ).toString();

  static String privacyPolicyParentPath(Uri uri) {
    if (uri.queryParameters[privacyFromOnboardingParam] ==
        privacyFromOnboardingValue) {
      return onboardingConnect;
    }
    return settings;
  }

  // Transaction scanner pages are canonical app routes. Query parameters are
  // used for optional filters so the same page can be restored or shared
  // without passing live domain objects through Navigator.
  static const String scanner = '/scanner';
  static const String scannerSetup = '/scanner/setup';
  static const String scannerPending = '/scanner/pending';
  static const String scannerHistory = '/scanner/history';
  static const String scannerSenders = '/scanner/senders';
  static const String scannerPatterns = '/scanner/patterns';
  static const String scannerBlockRules = '/scanner/block-rules';
  static const String scannerBulkImport = '/scanner/bulk-import';

  static String scannerPendingForGroup(String groupId) => Uri(
    path: scannerPending,
    queryParameters: {'groupId': groupId},
  ).toString();

  static String scannerPendingParent({String? groupId}) =>
      groupId == null || groupId.isEmpty
      ? scannerPending
      : scannerPendingForGroup(groupId);

  static String scannerDraftDetail(String draftId, {String? groupId}) {
    final path = '$scannerPending/${Uri.encodeComponent(draftId)}';
    if (groupId == null || groupId.isEmpty) return path;
    return '$path?${Uri(queryParameters: {'groupId': groupId}).query}';
  }

  static String scannerHistoryForPackage(String packageName) => Uri(
    path: scannerHistory,
    queryParameters: {'package': packageName},
  ).toString();

  static String scannerHistoryParent({String? packageName}) =>
      packageName == null || packageName.isEmpty
      ? scannerHistory
      : scannerHistoryForPackage(packageName);

  static String scannerHistoryRule(String logId, {String? packageName}) {
    final path = '$scannerHistory/${Uri.encodeComponent(logId)}/rule';
    if (packageName == null || packageName.isEmpty) return path;
    return '$path?${Uri(queryParameters: {'package': packageName}).query}';
  }

  static String scannerSenderDetail(String packageName) =>
      '$scannerSenders/${Uri.encodeComponent(packageName)}';

  /// Template editor. [senderPackage] pre-binds a new template to one sender
  /// and [sampleText] pre-fills the live test field.
  static String scannerPatternEditor({
    String? patternId,
    String? senderPackage,
    String? sampleText,
  }) => Uri(
    path: '$scannerPatterns/edit',
    queryParameters: {
      if (patternId != null && patternId.isNotEmpty) 'id': patternId,
      if (senderPackage != null && senderPackage.isNotEmpty)
        'sender': senderPackage,
      if (sampleText != null && sampleText.isNotEmpty) 'sample': sampleText,
    },
  ).toString();

  /// Canonical group entry URL (expenses tab). Prefer this over bare `/groups/:id`
  /// so the address bar updates without relying on a redirect.
  static String groupDetail(String groupId) => groupExpenses(groupId);
  static String groupExpenses(String groupId) => '/groups/$groupId/expenses';
  static String groupPeople(String groupId) => '/groups/$groupId/people';
  static String groupExpenseAdd(String groupId) =>
      '/groups/$groupId/expenses/add';
  static String groupExpenseDetail(String groupId, String expenseId) =>
      '/groups/$groupId/expenses/$expenseId';
  static String groupExpenseEdit(String groupId, String expenseId) =>
      '/groups/$groupId/expenses/$expenseId/edit';
  static String groupBalance(String groupId) => '/groups/$groupId/balance';
  static String groupAnalytics(String groupId) => '/groups/$groupId/analytics';
  static String groupMap(String groupId) => '/groups/$groupId/map';
  static String groupParticipantEdit(String groupId, String participantId) =>
      '/groups/$groupId/participants/$participantId/edit';

  static const String groupCreate = '/groups/create';
  static const String groupCreatePersonal = '/groups/create-personal';
  static String groupCreatePersonalForResult() => Uri(
    path: groupCreatePersonal,
    queryParameters: {'returnCreatedId': 'true'},
  ).toString();
  static const String groupCreateDetails = '/groups/create/details';
  static const String groupCreateParticipants = '/groups/create/participants';
  static const String groupCreateStyle = '/groups/create/style';
  static const String groupCreateReview = '/groups/create/review';
  static const String groupCreatePersonalDetails =
      '/groups/create-personal/details';
  static const String groupCreatePersonalStyle =
      '/groups/create-personal/style';
  static const String groupCreatePersonalReview =
      '/groups/create-personal/review';
  static const String archivedGroups = '/archived';
  static String groupEdit(String groupId) => '/groups/$groupId/edit';
  static String groupSettings(String groupId) => '/groups/$groupId/settings';
  static String groupInvites(String groupId) => '/groups/$groupId/invites';
  static String groupCategories(String groupId) =>
      '/groups/$groupId/categories';

  static String inviteAccept(String token) => '/invite/$token';
  static String invitePreview(String token) => '/invite/$token/preview';
  static String invitePreviewExpenses(String token) =>
      '/invite/$token/preview/expenses';
  static String invitePreviewBalance(String token) =>
      '/invite/$token/preview/balance';
  static String invitePreviewPeople(String token) =>
      '/invite/$token/preview/people';
  static String invitePreviewExpenseDetail(String token, String expenseId) =>
      '/invite/$token/preview/expenses/$expenseId';
  static const String scanInvite = '/scan-invite';

  static String homeMode(String mode) => '$homeModeBase/$mode';
}
