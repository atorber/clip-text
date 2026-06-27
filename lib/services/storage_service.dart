import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class StorageService {
  static const String _fileName = 'recordings.json';
  static const String _transcriptFileName = 'transcripts.json';
  static const String _aiChatHistoryFileName = 'ai_chat_history.json';

  // 插入一条录音记录
  static Future<void> insertRecording(Map<String, dynamic> rec) async {
    final file = await _getLocalFile();
    List<Map<String, dynamic>> recordings = await getAllRecordings();
    recordings.add(rec);
    await file.writeAsString(jsonEncode(recordings));
  }

  // 获取所有录音记录
  static Future<List<Map<String, dynamic>>> getAllRecordings() async {
    try {
      final file = await _getLocalFile();
      if (!await file.exists()) {
        return [];
      }
      String contents = await file.readAsString();
      List<dynamic> jsonList = jsonDecode(contents);
      return jsonList.cast<Map<String, dynamic>>();
    } catch (e) {
      return [];
    }
  }

  // 获取本地文件对象
  static Future<File> _getLocalFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/$_fileName');
  }

  // 插入一条转写任务
  static Future<void> insertTranscript(Map<String, dynamic> transcript) async {
    final file = await _getTranscriptFile();
    List<Map<String, dynamic>> transcripts = await getAllTranscripts();
    transcripts.add(transcript);
    await file.writeAsString(jsonEncode(transcripts));
  }

  // 获取所有转写任务
  static Future<List<Map<String, dynamic>>> getAllTranscripts() async {
    try {
      final file = await _getTranscriptFile();
      if (!await file.exists()) {
        return [];
      }
      String contents = await file.readAsString();
      List<dynamic> jsonList = jsonDecode(contents);
      return jsonList.cast<Map<String, dynamic>>();
    } catch (e) {
      return [];
    }
  }

  // 获取转写任务本地文件对象
  static Future<File> _getTranscriptFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/$_transcriptFileName');
  }

  static const String transcribeProviderIflytek = 'iflytek';
  static const String transcribeProviderQwen = 'qwen';

  // 保存转文字API配置
  static Future<void> saveTranscribeApiConfig({
    required String provider,
    String? appId,
    String? secretKey,
    String? qwenApiKey,
    String? qwenBaseUrl,
    String? qwenModel,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('transcribe_api_provider', provider);
    await prefs.setString('transcribe_api_appid', appId ?? '');
    await prefs.setString('transcribe_api_secret', secretKey ?? '');
    await prefs.setString('transcribe_api_qwen_key', qwenApiKey ?? '');
    await prefs.setString(
      'transcribe_api_qwen_base_url',
      qwenBaseUrl ?? 'https://dashscope.aliyuncs.com/api/v1',
    );
    await prefs.setString(
      'transcribe_api_qwen_model',
      qwenModel ?? 'qwen3-asr-flash',
    );
  }

  // 读取转文字API配置
  static Future<Map<String, String?>> getTranscribeApiConfig() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      'provider': prefs.getString('transcribe_api_provider') ?? transcribeProviderIflytek,
      'appId': prefs.getString('transcribe_api_appid'),
      'secretKey': prefs.getString('transcribe_api_secret'),
      'qwenApiKey': prefs.getString('transcribe_api_qwen_key'),
      'qwenBaseUrl': prefs.getString('transcribe_api_qwen_base_url'),
      'qwenModel': prefs.getString('transcribe_api_qwen_model'),
    };
  }

  // 保存ChatGPT API配置
  static Future<void> saveChatGptApiConfig({
    required String apiKey,
    String? baseUrl,
    String? model,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('chatgpt_api_key', apiKey);
    await prefs.setString('chatgpt_base_url', baseUrl ?? 'https://api.openai.com');
    await prefs.setString('chatgpt_model', model ?? 'gpt-3.5-turbo');
  }

  // 读取ChatGPT API配置
  static Future<Map<String, String?>> getChatGptApiConfig() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      'apiKey': prefs.getString('chatgpt_api_key'),
      'baseUrl': prefs.getString('chatgpt_base_url'),
      'model': prefs.getString('chatgpt_model'),
    };
  }

  // 保存 S3 存储配置
  static Future<void> saveS3Config({
    String? endpoint,
    String? bucket,
    String? region,
    String? accessKeyId,
    String? secretAccessKey,
    String? prefix,
    bool usePathStyle = true,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('s3_endpoint', endpoint ?? '');
    await prefs.setString('s3_bucket', bucket ?? '');
    await prefs.setString('s3_region', region ?? 'us-east-1');
    await prefs.setString('s3_access_key_id', accessKeyId ?? '');
    await prefs.setString('s3_secret_access_key', secretAccessKey ?? '');
    await prefs.setString('s3_prefix', prefix ?? '');
    await prefs.setBool('s3_use_path_style', usePathStyle);
  }

  // 读取 S3 存储配置
  static Future<Map<String, String?>> getS3Config() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      'endpoint': prefs.getString('s3_endpoint'),
      'bucket': prefs.getString('s3_bucket'),
      'region': prefs.getString('s3_region'),
      'accessKeyId': prefs.getString('s3_access_key_id'),
      'secretAccessKey': prefs.getString('s3_secret_access_key'),
      'prefix': prefs.getString('s3_prefix'),
      'usePathStyle': (prefs.getBool('s3_use_path_style') ?? true).toString(),
    };
  }

  static Future<Map<String, Map<String, String>>> getAllRecordingCloudMeta() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('recording_cloud_meta');
    if (raw == null || raw.isEmpty) {
      return {};
    }
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map((key, value) {
        final map = Map<String, dynamic>.from(value as Map);
        return MapEntry(
          key,
          map.map((k, v) => MapEntry(k, v.toString())),
        );
      });
    } catch (_) {
      return {};
    }
  }

  static Future<void> saveRecordingCloudMeta({
    required String localPath,
    required String objectKey,
    required String objectUrl,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final all = await getAllRecordingCloudMeta();
    all[localPath] = {
      'objectKey': objectKey,
      'objectUrl': objectUrl,
      'uploadedAt': DateTime.now().toIso8601String(),
    };
    await prefs.setString('recording_cloud_meta', jsonEncode(all));
  }

  static Future<void> removeRecordingCloudMeta(String localPath) async {
    final prefs = await SharedPreferences.getInstance();
    final all = await getAllRecordingCloudMeta();
    all.remove(localPath);
    await prefs.setString('recording_cloud_meta', jsonEncode(all));
  }

  // 根据orderId查找转写任务
  static Future<Map<String, dynamic>?> getTranscriptByOrderId(String orderId) async {
    final transcripts = await getAllTranscripts();
    try {
      return transcripts.firstWhere((e) => e['orderId'] == orderId);
    } catch (e) {
      return null;
    }
  }

  // 根据id删除转写任务
  static Future<void> deleteTranscriptById(String id) async {
    final file = await _getTranscriptFile();
    final list = await getAllTranscripts();
    for (final item in list) {
      if (item['id'] == id) {
        final orderId = item['orderId']?.toString();
        if (orderId != null && orderId.isNotEmpty) {
          await clearAiChatHistoryByTranscriptId(orderId);
        }
        break;
      }
    }
    list.removeWhere((e) => e['id'] == id);
    await file.writeAsString(jsonEncode(list));
  }

  // 根据录音路径删除关联转写任务及 AI 历史
  static Future<void> deleteTranscriptsByRecordingId(String recordingId) async {
    final file = await _getTranscriptFile();
    final list = await getAllTranscripts();
    final orderIds = list
        .where((e) => e['recordingId'] == recordingId)
        .map((e) => e['orderId']?.toString())
        .whereType<String>()
        .where((id) => id.isNotEmpty);
    for (final orderId in orderIds) {
      await clearAiChatHistoryByTranscriptId(orderId);
    }
    list.removeWhere((e) => e['recordingId'] == recordingId);
    await file.writeAsString(jsonEncode(list));
  }

  static Future<Map<String, dynamic>?> getTranscriptByRecordingId(String recordingId) async {
    final transcripts = await getAllTranscripts();
    try {
      return transcripts.firstWhere((e) => e['recordingId'] == recordingId);
    } catch (_) {
      return null;
    }
  }

  // 根据orderId更新转写任务内容
  static Future<void> updateTranscriptByOrderId(String orderId, Map<String, dynamic> updateFields) async {
    final file = await _getTranscriptFile();
    final list = await getAllTranscripts();
    final idx = list.indexWhere((e) => e['orderId'] == orderId);
    if (idx != -1) {
      list[idx].addAll(updateFields);
      await file.writeAsString(jsonEncode(list));
    }
  }

  // ==================== AI问答历史记录管理 ====================
  
  // 保存AI问答记录
  static Future<void> saveAiChatHistory({
    required String transcriptId,
    required String question,
    required String answer,
    required String transcriptText,
  }) async {
    final file = await _getAiChatHistoryFile();
    List<Map<String, dynamic>> history = await getAllAiChatHistory();
    
    final record = {
      'id': DateTime.now().millisecondsSinceEpoch.toString(),
      'transcriptId': transcriptId,
      'question': question,
      'answer': answer,
      'transcriptText': transcriptText,
      'timestamp': DateTime.now().toIso8601String(),
    };
    
    history.add(record);
    await file.writeAsString(jsonEncode(history));
  }

  // 获取所有AI问答历史记录
  static Future<List<Map<String, dynamic>>> getAllAiChatHistory() async {
    try {
      final file = await _getAiChatHistoryFile();
      if (!await file.exists()) {
        return [];
      }
      String contents = await file.readAsString();
      List<dynamic> jsonList = jsonDecode(contents);
      return jsonList.cast<Map<String, dynamic>>();
    } catch (e) {
      return [];
    }
  }

  // 根据转写ID获取相关的问答历史
  static Future<List<Map<String, dynamic>>> getAiChatHistoryByTranscriptId(String transcriptId) async {
    final allHistory = await getAllAiChatHistory();
    return allHistory.where((record) => record['transcriptId'] == transcriptId).toList();
  }

  // 获取AI问答历史文件对象
  static Future<File> _getAiChatHistoryFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/$_aiChatHistoryFileName');
  }

  // 根据ID删除问答记录
  static Future<void> deleteAiChatHistoryById(String id) async {
    final file = await _getAiChatHistoryFile();
    final list = await getAllAiChatHistory();
    list.removeWhere((e) => e['id'] == id);
    await file.writeAsString(jsonEncode(list));
  }

  // 清空某个转写任务的所有问答历史
  static Future<void> clearAiChatHistoryByTranscriptId(String transcriptId) async {
    final file = await _getAiChatHistoryFile();
    final list = await getAllAiChatHistory();
    list.removeWhere((e) => e['transcriptId'] == transcriptId);
    await file.writeAsString(jsonEncode(list));
  }
} 