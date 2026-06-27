import 'dart:convert';
import 'package:http/http.dart' as http;
import 'storage_service.dart';

class ChatHistoryMessage {
  final String role;
  final String content;

  const ChatHistoryMessage({required this.role, required this.content});
}

class ChatGptService {
  static Future<String> chatWithTranscript({
    required String transcriptText,
    required String userPrompt,
    List<ChatHistoryMessage> priorMessages = const [],
  }) async {
    print('[ChatGPT] 开始AI对话请求');
    print('[ChatGPT] 转写文本长度: ${transcriptText.length}');
    print('[ChatGPT] 用户提示词: $userPrompt');
    print('[ChatGPT] 历史消息数: ${priorMessages.length}');

    try {
      final config = await StorageService.getChatGptApiConfig();
      final apiKey = config['apiKey']?.trim();
      final baseUrl = config['baseUrl']?.trim() ?? 'https://api.openai.com';
      final model = config['model']?.trim() ?? 'gpt-3.5-turbo';

      if (apiKey == null || apiKey.isEmpty) {
        throw Exception('请先在设置中配置OpenAI API Key');
      }

      const systemPrompt =
          '你是一个专业的AI助手。用户会提供一段语音转写的文本内容，然后对这段内容提出问题或要求进行处理。请根据用户的要求对文本内容进行分析、总结、问答或其他处理。';

      final messages = <Map<String, String>>[
        {'role': 'system', 'content': systemPrompt},
        {
          'role': 'user',
          'content': '以下是语音转写文本：\n\n$transcriptText',
        },
        {
          'role': 'assistant',
          'content': '好的，我已阅读转写文本。请告诉我您需要什么帮助。',
        },
        ...priorMessages.map((m) => {'role': m.role, 'content': m.content}),
        {'role': 'user', 'content': userPrompt},
      ];

      final requestBody = {
        'model': model,
        'messages': messages,
        'temperature': 0.7,
        'max_tokens': 2000,
      };

      final requestUrl = '$baseUrl/v1/chat/completions';

      final response = await http.post(
        Uri.parse(requestUrl),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $apiKey',
        },
        body: jsonEncode(requestBody),
      );

      if (response.statusCode == 200) {
        final responseData = jsonDecode(response.body);
        final choices = responseData['choices'] as List;

        if (choices.isNotEmpty) {
          return choices[0]['message']['content'] as String;
        }
        throw Exception('API返回数据格式错误');
      }

      try {
        final errorData = jsonDecode(response.body);
        final errorMessage = errorData['error']['message'] ?? 'API调用失败';
        throw Exception('OpenAI API错误 (${response.statusCode}): $errorMessage');
      } catch (_) {
        throw Exception('OpenAI API错误 (${response.statusCode}): 无法解析错误信息');
      }
    } catch (e) {
      print('[ChatGPT] 异常: $e');
      rethrow;
    }
  }
}
