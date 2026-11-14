import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// Extraction prompt shared by receipt scanning and the on-device Nano path.
const String receiptExtractionPrompt = '''
Extract receipt fields from this image.
Return ONLY a JSON object with keys:
- vendor: string (store / business name)
- date: string ISO datetime if time known (YYYY-MM-DDTHH:mm:ss) else YYYY-MM-DD
- total: number (amount due / grand total including tax)
- vat: number or null (tax amount)
- items: array of {description: string, amount: number} line items
- description: string or null (short notes, e.g. VAT summary)
Do not include markdown code fences or any text outside the JSON.
''';

/// Wire protocols supported by the universal AI adapter.
///
/// [openAiCompatible] is intentionally named after the wire format, not a
/// vendor. It works with OpenAI, OpenRouter, Groq, Together, DeepSeek,
/// Mistral, Ollama, LM Studio, vLLM, and other compatible endpoints.
enum AiApiProtocol { openAiCompatible, gemini, anthropic }

extension AiApiProtocolId on AiApiProtocol {
  String get id => switch (this) {
    AiApiProtocol.openAiCompatible => 'openai_compatible',
    AiApiProtocol.gemini => 'gemini',
    AiApiProtocol.anthropic => 'anthropic',
  };
}

AiApiProtocol aiApiProtocolFromId(String? value) {
  switch (value?.trim().toLowerCase()) {
    case 'gemini':
      return AiApiProtocol.gemini;
    case 'anthropic':
      return AiApiProtocol.anthropic;
    case 'openai':
    case 'openai_compatible':
    case 'openai-compatible':
    default:
      return AiApiProtocol.openAiCompatible;
  }
}

/// All information needed to invoke a multimodal or text AI endpoint.
///
/// The endpoint is a complete request URL. For Gemini URLs, `{model}` is
/// replaced before the request is sent. OpenAI-compatible endpoints may use
/// a local HTTP URL and may omit an API key for local servers.
class UniversalAiConfiguration {
  UniversalAiConfiguration({
    required this.protocol,
    required String apiKey,
    String? endpoint,
    String? model,
  }) : apiKey = apiKey.trim(),
       endpoint = _effectiveEndpoint(protocol, endpoint),
       model = _effectiveModel(protocol, model);

  final AiApiProtocol protocol;
  final String endpoint;
  final String model;
  final String apiKey;

  bool get isConfigured =>
      endpoint.trim().isNotEmpty && model.trim().isNotEmpty;

  static String defaultEndpoint(AiApiProtocol protocol) => switch (protocol) {
    AiApiProtocol.openAiCompatible =>
      'https://api.openai.com/v1/chat/completions',
    AiApiProtocol.gemini => 'https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent',
    AiApiProtocol.anthropic => 'https://api.anthropic.com/v1/messages',
  };

  static String defaultModel(AiApiProtocol protocol) => switch (protocol) {
    AiApiProtocol.openAiCompatible => 'gpt-4o-mini',
    AiApiProtocol.gemini => 'gemini-2.0-flash',
    AiApiProtocol.anthropic => 'claude-3-5-haiku-latest',
  };

  static String _effectiveEndpoint(AiApiProtocol protocol, String? endpoint) {
    final value = endpoint?.trim() ?? '';
    return value.isEmpty ? defaultEndpoint(protocol) : value;
  }

  static String _effectiveModel(AiApiProtocol protocol, String? model) {
    final value = model?.trim() ?? '';
    return value.isEmpty ? defaultModel(protocol) : value;
  }
}

/// Safe, provider-neutral error returned by the universal HTTP adapter.
class UniversalAiException implements Exception {
  const UniversalAiException({this.statusCode, required this.message});

  final int? statusCode;
  final String message;

  @override
  String toString() =>
      'UniversalAiException(statusCode: $statusCode, message: $message)';
}

/// Invoke any supported AI wire protocol through one small interface.
///
/// The caller may inject an [http.Client] in tests. When no client is
/// supplied, this function owns and closes a short-lived client. Response
/// bodies are parsed only for the provider's standard text fields; no raw
/// response, API key, image bytes, or prompt is written to logs.
Future<String> invokeUniversalAi({
  required UniversalAiConfiguration configuration,
  required String prompt,
  Uint8List? imageBytes,
  String imageMimeType = 'image/jpeg',
  http.Client? client,
}) async {
  if (!configuration.isConfigured) {
    throw const UniversalAiException(message: 'AI endpoint is not configured');
  }
  if (configuration.apiKey.isEmpty &&
      configuration.protocol != AiApiProtocol.openAiCompatible) {
    throw const UniversalAiException(message: 'AI API key is required');
  }

  final ownsClient = client == null;
  final requestClient = client ?? http.Client();
  try {
    final request = _buildRequest(
      configuration: configuration,
      prompt: prompt,
      imageBytes: imageBytes,
      imageMimeType: imageMimeType,
    );
    late final http.Response response;
    try {
      response = await requestClient.post(
        request.uri,
        headers: request.headers,
        body: jsonEncode(request.body),
      );
    } on UniversalAiException {
      rethrow;
    } catch (_) {
      throw const UniversalAiException(
        message: 'AI request could not be completed',
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw UniversalAiException(
        statusCode: response.statusCode,
        message: 'AI request failed with HTTP ${response.statusCode}',
      );
    }

    final text = _extractResponseText(response.body, configuration.protocol);
    if (text == null || text.trim().isEmpty) {
      throw const UniversalAiException(
        message: 'AI response did not contain text',
      );
    }
    return text.trim();
  } finally {
    if (ownsClient) requestClient.close();
  }
}

({Uri uri, Map<String, String> headers, Map<String, dynamic> body})
_buildRequest({
  required UniversalAiConfiguration configuration,
  required String prompt,
  required Uint8List? imageBytes,
  required String imageMimeType,
}) {
  final uri = _resolveEndpoint(configuration);
  final headers = <String, String>{
    'accept': 'application/json',
    'content-type': 'application/json',
  };
  final base64Image = imageBytes == null ? null : base64Encode(imageBytes);

  switch (configuration.protocol) {
    case AiApiProtocol.openAiCompatible:
      if (configuration.apiKey.isNotEmpty) {
        headers['authorization'] = 'Bearer ${configuration.apiKey}';
      }
      return (
        uri: uri,
        headers: headers,
        body: {
          'model': configuration.model,
          'temperature': 0,
          'messages': [
            {
              'role': 'user',
              'content': base64Image == null
                  ? prompt
                  : [
                      {'type': 'text', 'text': prompt},
                      {
                        'type': 'image_url',
                        'image_url': {
                          'url': 'data:$imageMimeType;base64,$base64Image',
                        },
                      },
                    ],
            },
          ],
        },
      );
    case AiApiProtocol.gemini:
      headers['x-goog-api-key'] = configuration.apiKey;
      return (
        uri: uri,
        headers: headers,
        body: {
          'contents': [
            {
              'role': 'user',
              'parts': [
                {'text': prompt},
                if (base64Image != null)
                  {
                    'inline_data': {
                      'mime_type': imageMimeType,
                      'data': base64Image,
                    },
                  },
              ],
            },
          ],
          'generationConfig': {'temperature': 0},
        },
      );
    case AiApiProtocol.anthropic:
      headers['anthropic-version'] = '2023-06-01';
      headers['x-api-key'] = configuration.apiKey;
      return (
        uri: uri,
        headers: headers,
        body: {
          'model': configuration.model,
          'max_tokens': 2048,
          'temperature': 0,
          'messages': [
            {
              'role': 'user',
              'content': [
                {'type': 'text', 'text': prompt},
                if (base64Image != null)
                  {
                    'type': 'image',
                    'source': {
                      'type': 'base64',
                      'media_type': imageMimeType,
                      'data': base64Image,
                    },
                  },
              ],
            },
          ],
        },
      );
  }
}

Uri _resolveEndpoint(UniversalAiConfiguration configuration) {
  final replaced = configuration.endpoint.replaceAll(
    '{model}',
    Uri.encodeComponent(configuration.model),
  );
  final uri = Uri.tryParse(replaced);
  if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
    throw const UniversalAiException(message: 'AI endpoint URL is invalid');
  }
  if (uri.scheme != 'https' && uri.scheme != 'http') {
    throw const UniversalAiException(
      message: 'AI endpoint must use HTTP or HTTPS',
    );
  }
  return uri;
}

String? _extractResponseText(String rawBody, AiApiProtocol protocol) {
  dynamic decoded;
  try {
    decoded = jsonDecode(rawBody);
  } catch (_) {
    return rawBody;
  }
  if (decoded is String) return decoded;
  if (decoded is! Map) return null;

  switch (protocol) {
    case AiApiProtocol.openAiCompatible:
      final outputText = _textValue(decoded['output_text']);
      if (outputText != null) return outputText;
      final choices = decoded['choices'];
      if (choices is List && choices.isNotEmpty && choices.first is Map) {
        final choice = choices.first as Map;
        final message = choice['message'];
        final content = message is Map ? message['content'] : null;
        return _textValue(content) ?? _textValue(choice['text']);
      }
      return _textValue(decoded['text']) ?? _textValue(decoded['response']);
    case AiApiProtocol.gemini:
      final candidates = decoded['candidates'];
      if (candidates is List &&
          candidates.isNotEmpty &&
          candidates.first is Map) {
        final content = (candidates.first as Map)['content'];
        if (content is Map) {
          return _textValue(content['parts']);
        }
      }
      return _textValue(decoded['text']);
    case AiApiProtocol.anthropic:
      return _textValue(decoded['content']) ?? _textValue(decoded['text']);
  }
}

String? _textValue(dynamic value) {
  if (value is String) return value;
  if (value is List) {
    final parts = <String>[];
    for (final item in value) {
      if (item is String) {
        parts.add(item);
      } else if (item is Map) {
        final text = item['text'];
        if (text is String && text.isNotEmpty) parts.add(text);
      }
    }
    if (parts.isNotEmpty) return parts.join();
  }
  return null;
}

/// Backward-compatible helper for callers that already pass a protocol id.
Future<String> extractReceiptFromImage(
  Uint8List imageBytes,
  String provider,
  String apiKey, {
  String? endpoint,
  String? model,
  String imageMimeType = 'image/jpeg',
  http.Client? client,
}) {
  final protocol = aiApiProtocolFromId(provider);
  return invokeUniversalAi(
    configuration: UniversalAiConfiguration(
      protocol: protocol,
      apiKey: apiKey,
      endpoint: endpoint,
      model: model,
    ),
    prompt: receiptExtractionPrompt,
    imageBytes: imageBytes,
    imageMimeType: imageMimeType,
    client: client,
  );
}

/// Backward-compatible text-only helper shared by the transaction scanner.
Future<String> extractReceiptTextOnly(
  String promptText,
  String provider,
  String apiKey, {
  String? endpoint,
  String? model,
  http.Client? client,
}) {
  return invokeUniversalAi(
    configuration: UniversalAiConfiguration(
      protocol: aiApiProtocolFromId(provider),
      apiKey: apiKey,
      endpoint: endpoint,
      model: model,
    ),
    prompt: promptText,
    client: client,
  );
}
