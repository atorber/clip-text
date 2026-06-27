import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'storage_service.dart';

class QwenAsrService {
  static const String defaultBaseUrl = 'https://dashscope.aliyuncs.com/api/v1';
  static const String defaultModel = 'qwen3-asr-flash';
  static const String filetransModel = 'qwen3-asr-flash-filetrans';
  static const int syncMaxAudioBytes = 10 * 1024 * 1024;
  static const Duration pollInterval = Duration(seconds: 5);
  static const int maxPollAttempts = 120;

  static const String defaultSystemPrompt =
      '请将音频完整转写为文字，忠实还原说话内容，不要总结、不要改写、不要添加或省略内容。';

  /// 使用通义千问 ASR 将本地音频文件转为文本。
  /// 小于等于 10MB 使用 qwen3-asr-flash 同步接口；更大文件自动切换 filetrans 异步接口。
  static Future<String> transcribeAudioFile({
    required String audioPath,
    String? apiKey,
    String? baseUrl,
    String? model,
    String? systemPrompt,
    void Function(String message)? onProgress,
  }) async {
    final config = await _resolveConfig(
      apiKey: apiKey,
      baseUrl: baseUrl,
      model: model,
    );

    final file = File(audioPath);
    if (!await file.exists()) {
      throw Exception('音频文件不存在: $audioPath');
    }

    final fileBytes = await file.length();
    if (fileBytes <= syncMaxAudioBytes) {
      onProgress?.call('正在转写音频...');
      return _transcribeSync(
        audioPath: audioPath,
        fileBytes: fileBytes,
        config: config,
        systemPrompt: systemPrompt,
      );
    }

    onProgress?.call(
      '音频超过 10MB，正在上传并使用大文件转写（${(fileBytes / (1024 * 1024)).toStringAsFixed(1)} MB）...',
    );
    return _transcribeAsyncFiletrans(
      audioPath: audioPath,
      config: config,
      onProgress: onProgress,
    );
  }

  static Future<_QwenConfig> _resolveConfig({
    String? apiKey,
    String? baseUrl,
    String? model,
  }) async {
    final stored = await StorageService.getTranscribeApiConfig();
    final resolvedApiKey = (apiKey ?? stored['qwenApiKey'])?.trim();
    final resolvedBaseUrl = (baseUrl ?? stored['qwenBaseUrl'] ?? defaultBaseUrl).trim();
    final resolvedModel = (model ?? stored['qwenModel'] ?? defaultModel).trim();

    if (resolvedApiKey == null || resolvedApiKey.isEmpty) {
      throw Exception('请先在设置中填写通义千问 API Key');
    }

    return _QwenConfig(
      apiKey: resolvedApiKey,
      baseUrl: resolvedBaseUrl,
      model: resolvedModel,
    );
  }

  static Future<String> _transcribeSync({
    required String audioPath,
    required int fileBytes,
    required _QwenConfig config,
    String? systemPrompt,
  }) async {
    final file = File(audioPath);
    final mimeType = _mimeTypeForPath(audioPath);
    final audioDataUrl =
        'data:$mimeType;base64,${base64Encode(await file.readAsBytes())}';

    final requestUrl =
        '${config.baseUrl}/services/aigc/multimodal-generation/generation';
    final requestBody = {
      'model': config.model,
      'input': {
        'messages': [
          {
            'role': 'system',
            'content': [
              {'text': systemPrompt ?? defaultSystemPrompt},
            ],
          },
          {
            'role': 'user',
            'content': [
              {'audio': audioDataUrl},
            ],
          },
        ],
      },
      'parameters': {
        'result_format': 'message',
        'asr_options': {
          'language': 'zh',
          'enable_itn': false,
        },
      },
    };

    print('[QwenASR] 同步转写 URL: $requestUrl');
    print('[QwenASR] 模型: ${config.model}, 音频大小: $fileBytes bytes');

    final response = await http.post(
      Uri.parse(requestUrl),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer ${config.apiKey}',
      },
      body: jsonEncode(requestBody),
    );

    return _parseSyncResponse(response);
  }

  static Future<String> _transcribeAsyncFiletrans({
    required String audioPath,
    required _QwenConfig config,
    void Function(String message)? onProgress,
  }) async {
    onProgress?.call('正在上传音频到百炼临时存储...');
    final ossUrl = await _uploadToTempStorage(
      apiKey: config.apiKey,
      baseUrl: config.baseUrl,
      model: filetransModel,
      audioPath: audioPath,
    );

    onProgress?.call('已上传，正在提交大文件转写任务...');
    final taskId = await _submitFiletransTask(
      config: config,
      fileUrl: ossUrl,
    );

    onProgress?.call('转写任务已提交，正在等待结果...');
    return _pollFiletransResult(
      config: config,
      taskId: taskId,
      onProgress: onProgress,
    );
  }

  static Future<String> _uploadToTempStorage({
    required String apiKey,
    required String baseUrl,
    required String model,
    required String audioPath,
  }) async {
    final policyUri = Uri.parse('$baseUrl/uploads').replace(
      queryParameters: {
        'action': 'getPolicy',
        'model': model,
      },
    );

    final policyResponse = await http.get(
      policyUri,
      headers: {
        'Authorization': 'Bearer $apiKey',
        'Content-Type': 'application/json',
      },
    );

    if (policyResponse.statusCode != 200) {
      throw Exception('获取上传凭证失败 (${policyResponse.statusCode}): ${policyResponse.body}');
    }

    final policyJson = jsonDecode(policyResponse.body) as Map<String, dynamic>;
    final policyData = policyJson['data'];
    if (policyData is! Map<String, dynamic>) {
      throw Exception('上传凭证响应格式错误');
    }

    final fileName = p.basename(audioPath);
    final key = '${policyData['upload_dir']}/$fileName';
    final uploadHost = policyData['upload_host'] as String;
    final fileBytes = await File(audioPath).readAsBytes();

    final fields = <String, String>{
      'OSSAccessKeyId': _stringValue(policyData['oss_access_key_id']),
      'Signature': _stringValue(policyData['signature']),
      'policy': _stringValue(policyData['policy']),
      'x-oss-object-acl': _stringValue(policyData['x_oss_object_acl']),
      'x-oss-forbid-overwrite': _stringValue(policyData['x_oss_forbid_overwrite']),
      'key': key,
      'success_action_status': '200',
    };

    final boundary = 'dashscope${DateTime.now().microsecondsSinceEpoch}';
    final body = _buildOssMultipartBody(
      boundary: boundary,
      fields: fields,
      fileName: fileName,
      fileBytes: fileBytes,
    );

    print('[QwenASR] 上传 OSS: $uploadHost, size=${fileBytes.length} bytes');

    final uploadResponse = await http.post(
      Uri.parse(uploadHost),
      headers: {
        'Content-Type': 'multipart/form-data; boundary=$boundary',
      },
      body: body,
    );
    final uploadBody = uploadResponse.body;
    if (uploadResponse.statusCode != 200) {
      throw Exception('上传音频失败 (${uploadResponse.statusCode}): $uploadBody');
    }

    return 'oss://$key';
  }

  static String _stringValue(Object? value) {
    if (value == null) return '';
    return value.toString();
  }

  /// 按 OSS POST 表单规范构造 multipart  body，file 字段必须放在最后。
  static List<int> _buildOssMultipartBody({
    required String boundary,
    required Map<String, String> fields,
    required String fileName,
    required List<int> fileBytes,
  }) {
    final body = BytesBuilder(copy: false);

    void writeString(String value) {
      body.add(utf8.encode(value));
    }

    for (final entry in fields.entries) {
      writeString('--$boundary\r\n');
      writeString('Content-Disposition: form-data; name="${entry.key}"\r\n\r\n');
      writeString('${entry.value}\r\n');
    }

    writeString('--$boundary\r\n');
    writeString(
      'Content-Disposition: form-data; name="file"; filename="$fileName"\r\n',
    );
    writeString('Content-Type: application/octet-stream\r\n\r\n');
    body.add(fileBytes);
    writeString('\r\n--$boundary--\r\n');

    return body.takeBytes();
  }

  static Future<String> _submitFiletransTask({
    required _QwenConfig config,
    required String fileUrl,
  }) async {
    final requestUrl = '${config.baseUrl}/services/audio/asr/transcription';
    final requestBody = {
      'model': filetransModel,
      'input': {
        'file_url': fileUrl,
      },
      'parameters': {
        'channel_id': [0],
        'language': 'zh',
        'enable_itn': false,
      },
    };

    final response = await http.post(
      Uri.parse(requestUrl),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer ${config.apiKey}',
        'X-DashScope-Async': 'enable',
        'X-DashScope-OssResourceResolve': 'enable',
      },
      body: jsonEncode(requestBody),
    );

    final responseData = _decodeJson(response.body);
    if (response.statusCode != 200) {
      final message = responseData['message'] ??
          responseData['code'] ??
          response.body;
      throw Exception('提交大文件转写任务失败 (${response.statusCode}): $message');
    }

    final output = responseData['output'];
    if (output is! Map<String, dynamic>) {
      throw Exception('提交大文件转写任务失败: 缺少 task_id');
    }

    final taskId = output['task_id'] as String?;
    if (taskId == null || taskId.isEmpty) {
      throw Exception('提交大文件转写任务失败: task_id 为空');
    }

    print('[QwenASR] filetrans task_id: $taskId');
    return taskId;
  }

  static Future<String> _pollFiletransResult({
    required _QwenConfig config,
    required String taskId,
    void Function(String message)? onProgress,
  }) async {
    for (var attempt = 0; attempt < maxPollAttempts; attempt++) {
      final response = await http.get(
        Uri.parse('${config.baseUrl}/tasks/$taskId'),
        headers: {
          'Authorization': 'Bearer ${config.apiKey}',
          'Content-Type': 'application/json',
        },
      );

      final responseData = _decodeJson(response.body);
      if (response.statusCode != 200) {
        final message = responseData['message'] ??
            responseData['code'] ??
            response.body;
        throw Exception('查询转写任务失败 (${response.statusCode}): $message');
      }

      final output = responseData['output'];
      if (output is! Map<String, dynamic>) {
        throw Exception('查询转写任务失败: 响应格式错误');
      }

      final status = output['task_status'] as String? ?? 'UNKNOWN';
      print('[QwenASR] filetrans task_status: $status');

      if (status == 'SUCCEEDED') {
        final result = output['result'];
        if (result is! Map<String, dynamic>) {
          throw Exception('转写成功但未返回结果');
        }
        final transcriptionUrl = result['transcription_url'] as String?;
        if (transcriptionUrl == null || transcriptionUrl.isEmpty) {
          throw Exception('转写成功但未返回 transcription_url');
        }
        return _fetchFiletransText(transcriptionUrl);
      }

      if (status == 'FAILED') {
        final message = output['message'] ?? output['code'] ?? '任务失败';
        throw Exception('大文件转写失败: $message');
      }

      onProgress?.call('转写处理中（${attempt + 1}/$maxPollAttempts）...');
      await Future.delayed(pollInterval);
    }

    throw Exception('大文件转写超时，请稍后重试');
  }

  static Future<String> _fetchFiletransText(String transcriptionUrl) async {
    final response = await http.get(Uri.parse(transcriptionUrl));
    if (response.statusCode != 200) {
      throw Exception('下载转写结果失败 (${response.statusCode})');
    }

    final data = _decodeJson(response.body);
    final transcripts = data['transcripts'];
    if (transcripts is! List || transcripts.isEmpty) {
      throw Exception('转写结果为空');
    }

    final buffer = StringBuffer();
    for (final item in transcripts) {
      if (item is Map<String, dynamic>) {
        final text = item['text'];
        if (text is String && text.trim().isNotEmpty) {
          if (buffer.isNotEmpty) {
            buffer.writeln();
          }
          buffer.write(text.trim());
        }
      }
    }

    final result = buffer.toString().trim();
    if (result.isEmpty) {
      throw Exception('转写结果未包含有效文本');
    }
    return result;
  }

  static String _parseSyncResponse(http.Response response) {
    print('[QwenASR] 响应状态码: ${response.statusCode}');

    final responseData = _decodeJson(response.body);
    if (response.statusCode != 200) {
      final message = responseData['message'] ??
          responseData['code'] ??
          response.body;
      throw Exception('通义千问 ASR 错误 (${response.statusCode}): $message');
    }

    final text = _extractSyncText(responseData);
    if (text.trim().isEmpty) {
      throw Exception('通义千问 ASR 未返回有效文本');
    }
    return text.trim();
  }

  static Map<String, dynamic> _decodeJson(String body) {
    try {
      return jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {
      throw Exception('通义千问 ASR 响应解析失败');
    }
  }

  static String _extractSyncText(Map<String, dynamic> responseData) {
    final output = responseData['output'];
    if (output is! Map<String, dynamic>) {
      throw Exception('通义千问 ASR 响应格式错误: 缺少 output');
    }

    final choices = output['choices'];
    if (choices is! List || choices.isEmpty) {
      throw Exception('通义千问 ASR 响应格式错误: 缺少 choices');
    }

    final message = choices.first['message'];
    if (message is! Map<String, dynamic>) {
      throw Exception('通义千问 ASR 响应格式错误: 缺少 message');
    }

    final content = message['content'];
    if (content is! List || content.isEmpty) {
      throw Exception('通义千问 ASR 响应格式错误: 缺少 content');
    }

    final first = content.first;
    if (first is Map<String, dynamic>) {
      final text = first['text'];
      if (text is String) {
        return text;
      }
    }

    throw Exception('通义千问 ASR 响应格式错误: 无法提取 text');
  }

  static String _mimeTypeForPath(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.wav')) return 'audio/wav';
    if (lower.endsWith('.mp3')) return 'audio/mpeg';
    if (lower.endsWith('.m4a')) return 'audio/mp4';
    if (lower.endsWith('.aac')) return 'audio/aac';
    if (lower.endsWith('.amr')) return 'audio/amr';
    if (lower.endsWith('.ogg')) return 'audio/ogg';
    if (lower.endsWith('.flac')) return 'audio/flac';
    return 'audio/wav';
  }
}

class _QwenConfig {
  final String apiKey;
  final String baseUrl;
  final String model;

  const _QwenConfig({
    required this.apiKey,
    required this.baseUrl,
    required this.model,
  });
}
