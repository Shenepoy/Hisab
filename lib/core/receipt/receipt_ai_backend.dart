import 'dart:typed_data';

import 'package:hisab_backend/hisab_backend.dart';

import 'receipt_llm_service.dart';

export 'receipt_llm_service.dart'
    show
        AiApiProtocol,
        UniversalAiConfiguration,
        UniversalAiException,
        aiApiProtocolFromId,
        invokeUniversalAi;

/// Stable seam used by receipt scanning regardless of the AI vendor.
abstract class ReceiptAiBackend {
  Future<String> extractRawJson(
    Uint8List imageBytes, {
    String? ocrText,
    String? imagePath,
  });
}

/// Hosted Hisab backend. Keys and model choice stay on the server.
class HisabCloudReceiptAiBackend implements ReceiptAiBackend {
  HisabCloudReceiptAiBackend(this._ai);

  final CloudAi _ai;

  @override
  Future<String> extractRawJson(
    Uint8List imageBytes, {
    String? ocrText,
    String? imagePath,
  }) {
    return _ai.extractReceipt(imageBytes: imageBytes, ocrText: ocrText);
  }
}

/// The registered hosted adapter, or null in an offline / unsigned session.
ReceiptAiBackend? hostedReceiptAiBackend() {
  final backend = cloudBackend;
  if (backend == null) return null;
  return HisabCloudReceiptAiBackend(backend.ai);
}

/// Universal HTTP adapter for OpenAI-compatible, Gemini, and Anthropic APIs.
class UniversalReceiptAiBackend implements ReceiptAiBackend {
  final UniversalAiConfiguration configuration;

  UniversalReceiptAiBackend(this.configuration);

  @override
  Future<String> extractRawJson(
    Uint8List imageBytes, {
    String? ocrText,
    String? imagePath,
  }) {
    final prompt = ocrText != null && ocrText.trim().isNotEmpty
        ? '$receiptExtractionPrompt\n\nOCR text:\n${ocrText.trim()}'
        : receiptExtractionPrompt;
    return invokeUniversalAi(
      configuration: configuration,
      prompt: prompt,
      imageBytes: imageBytes,
    );
  }
}

/// Build the configured universal adapter, or null when no endpoint is ready.
ReceiptAiBackend? receiptAiBackendForConfiguration(
  UniversalAiConfiguration configuration,
) {
  if (!configuration.isConfigured) return null;
  return UniversalReceiptAiBackend(configuration);
}

/// Compatibility helper for callers still holding the old provider fields.
/// New code should create [UniversalAiConfiguration] directly.
ReceiptAiBackend? receiptAiBackendForProvider(
  String provider,
  String geminiKey,
  String openaiKey,
) {
  final protocol = aiApiProtocolFromId(provider);
  final apiKey = protocol == AiApiProtocol.gemini ? geminiKey : openaiKey;
  if (apiKey.trim().isEmpty && protocol != AiApiProtocol.openAiCompatible) {
    return null;
  }
  return UniversalReceiptAiBackend(
    UniversalAiConfiguration(protocol: protocol, apiKey: apiKey),
  );
}
