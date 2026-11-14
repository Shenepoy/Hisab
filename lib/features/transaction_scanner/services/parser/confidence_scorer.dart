/// Which fields the parser managed to extract, and how.
class ConfidenceSignals {
  final bool hasCurrency;
  final bool hasMerchant;
  final bool hasCard;
  final bool hasDate;
  final bool hasPlace;

  /// An intent keyword was found, or the template fixes the intent.
  final bool hasIntentEvidence;

  /// The result came from a template bound to this sender rather than a
  /// global template or the generic parser.
  final bool fromSenderTemplate;

  const ConfidenceSignals({
    this.hasCurrency = false,
    this.hasMerchant = false,
    this.hasCard = false,
    this.hasDate = false,
    this.hasPlace = false,
    this.hasIntentEvidence = false,
    this.fromSenderTemplate = false,
  });

  bool get amountOnly =>
      !hasCurrency && !hasMerchant && !hasCard && !hasDate && !hasPlace;
}

/// Turns extraction signals into a 0..1 confidence used by the review UI and
/// auto-confirm gate.
///
/// Weights are additive so a user can reason about them: an amount alone is
/// weak, each corroborating field adds a fixed amount, and a template taught
/// for this exact sender is trusted more than a generic guess.
class ConfidenceScorer {
  ConfidenceScorer._();

  static const amountBase = 0.35;
  static const currencyWeight = 0.15;
  static const merchantWeight = 0.20;
  static const cardWeight = 0.10;
  static const dateWeight = 0.10;
  static const placeWeight = 0.05;
  static const intentWeight = 0.05;
  static const senderTemplateBonus = 0.10;

  /// A bare number with no corroborating field is more likely a balance,
  /// reference id, or OTP than a transaction amount.
  static const amountOnlyPenalty = 0.10;

  static double score(ConfidenceSignals s) {
    var conf = amountBase;
    if (s.hasCurrency) conf += currencyWeight;
    if (s.hasMerchant) conf += merchantWeight;
    if (s.hasCard) conf += cardWeight;
    if (s.hasDate) conf += dateWeight;
    if (s.hasPlace) conf += placeWeight;
    if (s.hasIntentEvidence) conf += intentWeight;
    if (s.fromSenderTemplate) conf += senderTemplateBonus;
    if (s.amountOnly) conf -= amountOnlyPenalty;
    return conf.clamp(0.0, 1.0);
  }
}
