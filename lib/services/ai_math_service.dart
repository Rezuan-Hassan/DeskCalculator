import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'api_key_service.dart';

class MissingApiKeyException implements Exception {
  const MissingApiKeyException();
  @override
  String toString() => 'No Gemini API key is saved.';
}

class AiMathException implements Exception {
  const AiMathException(this.message);
  final String message;
  @override
  String toString() => message;
}

class AiMathService {
  AiMathService({
    ApiKeyService? apiKeyService,
    http.Client? client,
  })  : _apiKeyService = apiKeyService ?? const ApiKeyService(),
        _client = client ?? http.Client();

  final ApiKeyService _apiKeyService;
  final http.Client _client;

  static const String model = 'gemini-3.5-flash-lite';
  static const String _baseUrl =
      'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent';

  static const String _answerOnlySystemInstruction =
      'Solve the math problem in the image. Return ONLY the final simplified '
      'answer in clean math notation. No steps, no explanations, no extra text. '
      "If unreadable, reply 'Could not read problem'.";

  static const String _stepsSystemInstruction =
      'Provide a concise, clean step-by-step solution for the math problem in '
      'the image. Use clean plain math notation and keep each step brief.';

  /// Lightweight live verification call to Gemini using either [candidateKey]
  /// (when unsaved) or the encrypted locally stored key.
  /// Never logs or returns the key value.
  Future<bool> testApiKey({String? candidateKey}) async {
    final trimmedCandidate = candidateKey?.trim();
    final key = (trimmedCandidate != null && trimmedCandidate.isNotEmpty)
        ? trimmedCandidate
        : await _apiKeyService.readKeyForRequest();

    if (key == null || key.isEmpty) return false;

    try {
      final response = await _client
          .post(
            Uri.parse(_baseUrl),
            headers: {
              'Content-Type': 'application/json',
              'x-goog-api-key': key,
            },
            body: jsonEncode({
              'contents': [
                {
                  'parts': [
                    {'text': 'OK'}
                  ]
                }
              ],
              'generationConfig': {
                'maxOutputTokens': 4,
              },
            }),
          )
          .timeout(const Duration(seconds: 12));

      if (response.statusCode != 200) return false;
      final decoded = jsonDecode(response.body);
      return decoded is Map<String, dynamic> && decoded.containsKey('candidates');
    } catch (_) {
      return false;
    }
  }

  /// Sends a cropped JPEG image to Gemini and returns only the final answer.
  Future<String> solveImage(Uint8List jpegBytes) async {
    final key = await _apiKeyService.readKeyForRequest();
    if (key == null || key.isEmpty) {
      throw const MissingApiKeyException();
    }

    final payload = {
      'systemInstruction': {
        'parts': [
          {'text': _answerOnlySystemInstruction}
        ]
      },
      'contents': [
        {
          'parts': [
            {
              'inlineData': {
                'mimeType': 'image/jpeg',
                'data': base64Encode(jpegBytes),
              }
            },
            {'text': 'Solve this math problem.'}
          ]
        }
      ],
      'generationConfig': {
        'temperature': 0.0,
        'maxOutputTokens': 128,
      },
    };

    return _sendGenerateRequest(key: key, payload: payload);
  }

  /// Optional second request invoked only when the user explicitly taps "Show steps".
  Future<String> explainSteps(Uint8List jpegBytes, String answer) async {
    final key = await _apiKeyService.readKeyForRequest();
    if (key == null || key.isEmpty) {
      throw const MissingApiKeyException();
    }

    final payload = {
      'systemInstruction': {
        'parts': [
          {'text': _stepsSystemInstruction}
        ]
      },
      'contents': [
        {
          'parts': [
            {
              'inlineData': {
                'mimeType': 'image/jpeg',
                'data': base64Encode(jpegBytes),
              }
            },
            {'text': 'Show the concise steps leading to the answer: $answer'}
          ]
        }
      ],
      'generationConfig': {
        'temperature': 0.1,
        'maxOutputTokens': 512,
      },
    };

    return _sendGenerateRequest(key: key, payload: payload);
  }

  Future<String> _sendGenerateRequest({
    required String key,
    required Map<String, dynamic> payload,
  }) async {
    http.Response response;
    try {
      response = await _client
          .post(
            Uri.parse(_baseUrl),
            headers: {
              'Content-Type': 'application/json',
              'x-goog-api-key': key,
            },
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 25));
    } catch (_) {
      throw const AiMathException('Network error. Check your connection and try again.');
    }

    if (response.statusCode == 400 ||
        response.statusCode == 401 ||
        response.statusCode == 403) {
      throw const AiMathException('API key was rejected. Please check it in Settings.');
    }
    if (response.statusCode == 429) {
      throw const AiMathException('Rate limit reached. Please wait a moment and retry.');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AiMathException('Service unavailable (${response.statusCode}).');
    }

    try {
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final candidates = decoded['candidates'] as List<dynamic>?;
      if (candidates == null || candidates.isEmpty) {
        return 'Could not read problem';
      }
      final content = (candidates.first as Map<String, dynamic>)['content']
          as Map<String, dynamic>?;
      final parts = content?['parts'] as List<dynamic>?;
      if (parts == null || parts.isEmpty) {
        return 'Could not read problem';
      }
      final text = parts
          .whereType<Map<String, dynamic>>()
          .map((p) => (p['text'] as String?) ?? '')
          .join('\n')
          .trim();
      return text.isEmpty ? 'Could not read problem' : text;
    } catch (_) {
      throw const AiMathException('Could not parse response.');
    }
  }
}
