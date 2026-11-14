import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/receipt/receipt_llm_service.dart';

void main() {
  test('invokes an OpenAI-compatible text endpoint', () async {
    late http.Request request;
    final client = MockClient((incoming) async {
      request = incoming;
      return http.Response(
        jsonEncode({
          'choices': [
            {
              'message': {'content': '{"total": 12.5}'},
            },
          ],
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });

    final result = await invokeUniversalAi(
      configuration: UniversalAiConfiguration(
        protocol: AiApiProtocol.openAiCompatible,
        endpoint: 'https://example.test/v1/chat/completions',
        model: 'local-model',
        apiKey: 'secret',
      ),
      prompt: 'Extract this receipt',
      client: client,
    );

    expect(result, '{"total": 12.5}');
    expect(request.url.toString(), 'https://example.test/v1/chat/completions');
    expect(request.headers['authorization'], 'Bearer secret');
    final body = jsonDecode(request.body) as Map<String, dynamic>;
    expect(body['model'], 'local-model');
    expect(body['messages'], isA<List<dynamic>>());
    expect(
      ((body['messages'] as List).single as Map)['content'],
      'Extract this receipt',
    );
  });

  test(
    'supports multimodal OpenAI-compatible requests without a key',
    () async {
      late http.Request request;
      final client = MockClient((incoming) async {
        request = incoming;
        return http.Response(jsonEncode({'output_text': '{"ok":true}'}), 200);
      });

      await invokeUniversalAi(
        configuration: UniversalAiConfiguration(
          protocol: AiApiProtocol.openAiCompatible,
          endpoint: 'http://127.0.0.1:11434/v1/chat/completions',
          model: 'llava',
          apiKey: '',
        ),
        prompt: 'Read the image',
        imageBytes: Uint8List.fromList([1, 2, 3]),
        client: client,
      );

      expect(request.headers.containsKey('authorization'), isFalse);
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final content =
          ((body['messages'] as List).single as Map)['content'] as List;
      expect(content, hasLength(2));
      expect((content[1] as Map)['type'], 'image_url');
      expect(
        ((content[1] as Map)['image_url'] as Map)['url'],
        startsWith('data:image/jpeg;base64,'),
      );
    },
  );

  test('builds a Gemini request and extracts candidate text', () async {
    late http.Request request;
    final client = MockClient((incoming) async {
      request = incoming;
      return http.Response(
        jsonEncode({
          'candidates': [
            {
              'content': {
                'parts': [
                  {'text': '{"vendor":"Cafe"}'},
                ],
              },
            },
          ],
        }),
        200,
      );
    });

    final result = await invokeUniversalAi(
      configuration: UniversalAiConfiguration(
        protocol: AiApiProtocol.gemini,
        endpoint: 'https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent',
        model: 'gemini-test',
        apiKey: 'gemini-secret',
      ),
      prompt: 'Extract',
      client: client,
    );

    expect(result, '{"vendor":"Cafe"}');
    expect(request.url.path, contains('gemini-test:generateContent'));
    expect(request.url.queryParameters.containsKey('key'), isFalse);
    expect(request.headers['x-goog-api-key'], 'gemini-secret');
    final body = jsonDecode(request.body) as Map<String, dynamic>;
    expect(body['contents'], isA<List<dynamic>>());
  });

  test('builds an Anthropic request and extracts content text', () async {
    late http.Request request;
    final client = MockClient((incoming) async {
      request = incoming;
      return http.Response(
        jsonEncode({
          'content': [
            {'type': 'text', 'text': '{"vendor":"Market"}'},
          ],
        }),
        200,
      );
    });

    final result = await invokeUniversalAi(
      configuration: UniversalAiConfiguration(
        protocol: AiApiProtocol.anthropic,
        model: 'claude-test',
        apiKey: 'anthropic-secret',
      ),
      prompt: 'Extract',
      client: client,
    );

    expect(result, '{"vendor":"Market"}');
    expect(request.headers['x-api-key'], 'anthropic-secret');
    expect(request.headers['anthropic-version'], '2023-06-01');
    final body = jsonDecode(request.body) as Map<String, dynamic>;
    expect(body['model'], 'claude-test');
  });

  test('rejects a failed response without exposing its body', () async {
    final client = MockClient(
      (_) async => http.Response('secret provider diagnostic', 401),
    );

    expect(
      () => invokeUniversalAi(
        configuration: UniversalAiConfiguration(
          protocol: AiApiProtocol.openAiCompatible,
          apiKey: 'secret',
        ),
        prompt: 'Extract',
        client: client,
      ),
      throwsA(
        isA<UniversalAiException>()
            .having((error) => error.statusCode, 'status', 401)
            .having(
              (error) => error.message,
              'message',
              isNot(contains('secret provider diagnostic')),
            ),
      ),
    );
  });

  test('sanitizes transport failures', () async {
    final client = MockClient(
      (_) async => throw http.ClientException('secret transport detail'),
    );

    expect(
      () => invokeUniversalAi(
        configuration: UniversalAiConfiguration(
          protocol: AiApiProtocol.openAiCompatible,
          apiKey: 'secret',
        ),
        prompt: 'Extract',
        client: client,
      ),
      throwsA(
        isA<UniversalAiException>().having(
          (error) => error.message,
          'message',
          isNot(contains('secret transport detail')),
        ),
      ),
    );
  });
}
