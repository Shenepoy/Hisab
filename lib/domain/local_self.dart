import 'group.dart';
import 'participant.dart';

/// The participant this device's user is in [group], or null when unknown.
///
/// Offline groups have no account, so "you" is the participant the app created
/// with the group, which keeps position 0. Nobody takes that role after the
/// participant is deleted. Groups that still carry an account owner come from
/// older hosted data, where position 0 can be somebody else.
String? localSelfParticipantId(Group group, List<Participant> participants) {
  if (group.ownerId != null) return null;
  for (final participant in participants) {
    if (participant.order == 0) return participant.id;
  }
  return null;
}
