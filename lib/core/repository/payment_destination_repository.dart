import '../../domain/domain.dart';

abstract class IPaymentDestinationRepository {
  String? get currentUserId;

  Future<List<PaymentDestination>> getMine();
  Stream<List<PaymentDestination>> watchMine();

  Future<List<PaymentDestination>> getForGroupRecipient(
    String groupId,
    String ownerUserId,
  );

  Stream<List<PaymentDestination>> watchForGroupRecipient(
    String groupId,
    String ownerUserId,
  );

  Future<Set<String>> getSharedGroupIds(String destinationId);

  Future<String> create(
    PaymentDestination destination, {
    Set<String> sharedGroupIds = const <String>{},
  });

  Future<void> update(
    PaymentDestination destination, {
    Set<String>? sharedGroupIds,
  });

  Future<void> setActive(String destinationId, bool isActive);
  Future<void> delete(String destinationId);
}
