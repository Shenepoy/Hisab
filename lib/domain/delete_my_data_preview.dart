/// Result of [get_delete_my_data_preview] RPC for the Delete cloud data UI.
class DeleteMyDataPreview {
  final int groupsWhereOwner;
  final int groupMemberships;
  final int deviceTokensCount;
  final int inviteUsagesCount;
  final int userNotificationsCount;
  final int paymentDestinationsCount;
  final int paymentDestinationSharesCount;
  final int soleMemberGroupCount;

  const DeleteMyDataPreview({
    required this.groupsWhereOwner,
    required this.groupMemberships,
    required this.deviceTokensCount,
    required this.inviteUsagesCount,
    required this.userNotificationsCount,
    required this.paymentDestinationsCount,
    required this.paymentDestinationSharesCount,
    required this.soleMemberGroupCount,
  });

  factory DeleteMyDataPreview.fromJson(Map<String, dynamic> json) {
    return DeleteMyDataPreview(
      groupsWhereOwner: _parseInt(json['groups_where_owner']),
      groupMemberships: _parseInt(json['group_memberships']),
      deviceTokensCount: _parseInt(json['device_tokens_count']),
      inviteUsagesCount: _parseInt(json['invite_usages_count']),
      userNotificationsCount: _parseInt(json['user_notifications_count']),
      paymentDestinationsCount: _parseInt(json['payment_destinations_count']),
      paymentDestinationSharesCount: _parseInt(
        json['payment_destination_shares_count'],
      ),
      soleMemberGroupCount: _parseInt(json['sole_member_group_count']),
    );
  }

  static int _parseInt(dynamic v) {
    if (v == null) return 0;
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v.toString()) ?? 0;
  }
}
