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

/// Cleans Gemini math output so no stray LaTeX delimiters, commands, or
/// Markdown markers reach the UI.
String sanitizeMathText(String raw) {
  String s = raw.replaceAll('\r\n', '\n').trim();
  if (s.isEmpty) return s;

  // Strip code fences / backticks and LaTeX math delimiters.
  s = s.replaceAll('```', '').replaceAll('`', '');
  s = s.replaceAll(r'$$', '').replaceAll(r'$', '');
  s = s.replaceAll(r'\(', '').replaceAll(r'\)', '');
  s = s.replaceAll(r'\[', '').replaceAll(r'\]', '');

  // Strip Markdown bold/underline markers and leading heading hashes.
  s = s.replaceAll('**', '').replaceAll('__', '');
  s = s.replaceAllMapped(
    RegExp(r'^[ \t]*#{1,6}[ \t]+', multiLine: true),
    (_) => '',
  );

  // Convert nested \frac{a}{b} -> (a)/(b) and \sqrt{...} -> √(...).
  s = _replaceLatexFrac(s);
  s = _replaceLatexSqrt(s);

  // Convert common LaTeX commands to clean Unicode math symbols.
  const tokenMap = <String, String>{
    r'\rightarrow': '→',
    r'\implies': '→',
    r'\infty': '∞',
    r'\approx': '≈',
    r'\theta': 'θ',
    r'\times': '×',
    r'\cdot': '·',
    r'\div': '÷',
    r'\leq': '≤',
    r'\geq': '≥',
    r'\neq': '≠',
    r'\int': '∫',
    r'\pm': '±',
    r'\pi': 'π',
    r'\le': '≤',
    r'\ge': '≥',
    r'\ne': '≠',
    r'\to': '→',
    r'\left': '',
    r'\right': '',
    r'\quad': ' ',
    r'\,': ' ',
    r'\;': ' ',
  };
  tokenMap.forEach((latex, unicode) {
    s = s.replaceAll(latex, unicode);
  });

  // Unwrap \text{...} / \mathrm{...} if emitted.
  s = s.replaceAllMapped(
    RegExp(r'\\(?:text|mathrm|mathbf)\{([^{}]*)\}'),
    (m) => m.group(1) ?? '',
  );

  // Convert exponents ^{2}/^2 and ^{3}/^3 to Unicode superscripts.
  s = s
      .replaceAll('^{2}', '²')
      .replaceAll('^{3}', '³')
      .replaceAllMapped(RegExp(r'\^2(?![0-9])'), (_) => '²')
      .replaceAllMapped(RegExp(r'\^3(?![0-9])'), (_) => '³');

  // Remove leftover plain braces.
  s = s.replaceAll('{', '').replaceAll('}', '');

  // Clean up extra spaces and collapse 3+ blank lines.
  s = s.replaceAll(RegExp(r'[ \t]{2,}'), ' ');
  s = s.replaceAll(RegExp(r'\n{3,}'), '\n\n');
  s = s.split('\n').map((line) => line.trimRight()).join('\n').trim();

  return s;
}

int _findClosingBrace(String s, int openIdx) {
  int depth = 0;
  for (int i = openIdx; i < s.length; i++) {
    if (s[i] == '{') {
      depth++;
    } else if (s[i] == '}') {
      depth--;
      if (depth == 0) return i;
    }
  }
  return -1;
}

String _replaceLatexFrac(String input) {
  String s = input;
  const cmd = r'\frac';
  int searchFrom = 0;
  while (true) {
    final idx = s.indexOf(cmd, searchFrom);
    if (idx == -1) break;
    int pos = idx + cmd.length;
    while (pos < s.length && s[pos] == ' ') {
      pos++;
    }
    if (pos >= s.length || s[pos] != '{') {
      searchFrom = idx + cmd.length;
      continue;
    }
    final numEnd = _findClosingBrace(s, pos);
    if (numEnd == -1) break;
    int denStart = numEnd + 1;
    while (denStart < s.length && s[denStart] == ' ') {
      denStart++;
    }
    if (denStart >= s.length || s[denStart] != '{') {
      searchFrom = numEnd + 1;
      continue;
    }
    final denEnd = _findClosingBrace(s, denStart);
    if (denEnd == -1) break;

    final numerator = _replaceLatexFrac(s.substring(pos + 1, numEnd));
    final denominator = _replaceLatexFrac(s.substring(denStart + 1, denEnd));
    final replacement = '($numerator)/($denominator)';
    s = s.replaceRange(idx, denEnd + 1, replacement);
    searchFrom = idx + replacement.length;
  }
  return s;
}

String _replaceLatexSqrt(String input) {
  String s = input;
  const cmd = r'\sqrt';
  int searchFrom = 0;
  while (true) {
    final idx = s.indexOf(cmd, searchFrom);
    if (idx == -1) break;
    int pos = idx + cmd.length;
    while (pos < s.length && s[pos] == ' ') {
      pos++;
    }
    if (pos >= s.length || s[pos] != '{') {
      searchFrom = idx + cmd.length;
      continue;
    }
    final end = _findClosingBrace(s, pos);
    if (end == -1) break;
    final inner = _replaceLatexSqrt(s.substring(pos + 1, end));
    final replacement = '√($inner)';
    s = s.replaceRange(idx, end + 1, replacement);
    searchFrom = idx + replacement.length;
  }
  return s;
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

  static const String _plainMathRule =
      r'Never use LaTeX, dollar signs ($ or $$), backslashes (\frac, \times, '
      r'\sqrt, etc.), or Markdown formatting (**, *, #, backticks). Write clean, '
      'human-readable math using standard Unicode symbols '
      '(×, ÷, −, ±, √, ², ³, π, ≤, ≥, ≠, ≈, ∫, →) and plain fractions like '
      '(a + b) / c. Format steps cleanly as numbered lines (1., 2., 3.).';

  static const String _answerOnlySystemInstruction =
      'Solve the math problem in the image. Return ONLY the final simplified '
      'answer in clean math notation. No steps, no explanations, no extra text. '
      "If unreadable, reply 'Could not read problem'. $_plainMathRule";

  static const String _stepsSystemInstruction =
      'Provide a concise, clean step-by-step solution for the math problem in '
      'the image. Keep each step brief. $_plainMathRule';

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
      final rawText = parts
          .whereType<Map<String, dynamic>>()
          .map((p) => (p['text'] as String?) ?? '')
          .join('\n')
          .trim();
      final text = sanitizeMathText(rawText);
      return text.isEmpty ? 'Could not read problem' : text;
    } catch (_) {
      throw const AiMathException('Could not parse response.');
    }
  }
}
