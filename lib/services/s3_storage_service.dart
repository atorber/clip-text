import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'storage_service.dart';

class S3UploadResult {
  final String objectKey;
  final String objectUrl;

  const S3UploadResult({
    required this.objectKey,
    required this.objectUrl,
  });
}

class S3StorageService {
  static bool isConfigured(Map<String, String?> config) {
    return (config['accessKeyId']?.trim().isNotEmpty ?? false) &&
        (config['secretAccessKey']?.trim().isNotEmpty ?? false) &&
        (config['bucket']?.trim().isNotEmpty ?? false);
  }

  /// 上传本地录音到 S3 兼容对象存储。
  static Future<S3UploadResult> uploadRecording(String localPath) async {
    final config = await StorageService.getS3Config();
    if (!isConfigured(config)) {
      throw Exception('请先在设置中配置 S3 存储');
    }

    final file = File(localPath);
    if (!await file.exists()) {
      throw Exception('录音文件不存在');
    }

    final accessKeyId = config['accessKeyId']!.trim();
    final secretAccessKey = config['secretAccessKey']!.trim();
    final bucket = config['bucket']!.trim();
    final region = (config['region']?.trim().isEmpty ?? true)
        ? 'us-east-1'
        : config['region']!.trim();
    final endpoint = config['endpoint']?.trim();
    final usePathStyle = config['usePathStyle'] != 'false';
    final prefix = config['prefix']?.trim() ?? '';

    final fileName = p.basename(localPath);
    final objectKey = prefix.isEmpty
        ? fileName
        : '${prefix.replaceAll(RegExp(r'^/+|/+$'), '')}/$fileName';

    final body = await file.readAsBytes();
    final contentType = _mimeTypeForPath(localPath);
    final uri = _buildPutUri(
      bucket: bucket,
      region: region,
      endpoint: endpoint,
      objectKey: objectKey,
      usePathStyle: usePathStyle,
    );

    await _putObject(
      uri: uri,
      body: body,
      contentType: contentType,
      accessKeyId: accessKeyId,
      secretAccessKey: secretAccessKey,
      region: region,
    );

    final objectUrl = uri.toString();
    await StorageService.saveRecordingCloudMeta(
      localPath: localPath,
      objectKey: objectKey,
      objectUrl: objectUrl,
    );

    return S3UploadResult(objectKey: objectKey, objectUrl: objectUrl);
  }

  static Uri _buildPutUri({
    required String bucket,
    required String region,
    required String objectKey,
    required bool usePathStyle,
    String? endpoint,
  }) {
    final encodedKey = _encodeObjectKey(objectKey);

    if (endpoint != null && endpoint.isNotEmpty) {
      final base = Uri.parse(endpoint);
      if (usePathStyle) {
        return base.replace(
          path: '${_normalizePath(base.path)}/$bucket/$encodedKey',
        );
      }
      return base.replace(path: '${_normalizePath(base.path)}/$encodedKey');
    }

    if (usePathStyle) {
      return Uri.https('s3.$region.amazonaws.com', '/$bucket/$encodedKey');
    }
    return Uri.https('$bucket.s3.$region.amazonaws.com', '/$encodedKey');
  }

  static String _normalizePath(String path) {
    if (path.isEmpty || path == '/') return '';
    return path.endsWith('/') ? path.substring(0, path.length - 1) : path;
  }

  static String _encodeObjectKey(String objectKey) {
    return objectKey
        .split('/')
        .map((segment) => Uri.encodeComponent(segment))
        .join('/');
  }

  static Future<void> _putObject({
    required Uri uri,
    required List<int> body,
    required String contentType,
    required String accessKeyId,
    required String secretAccessKey,
    required String region,
  }) async {
    final now = DateTime.now().toUtc();
    final amzDate = _formatAmzDate(now);
    final dateStamp = amzDate.substring(0, 8);
    final payloadHash = sha256.convert(body).toString();
    final host = uri.host + (uri.hasPort ? ':${uri.port}' : '');

    final headers = <String, String>{
      'host': host,
      'content-type': contentType,
      'content-length': body.length.toString(),
      'x-amz-content-sha256': payloadHash,
      'x-amz-date': amzDate,
    };

    final authorization = _buildAuthorizationHeader(
      method: 'PUT',
      uri: uri,
      headers: headers,
      payloadHash: payloadHash,
      accessKeyId: accessKeyId,
      secretAccessKey: secretAccessKey,
      region: region,
      dateStamp: dateStamp,
      amzDate: amzDate,
    );

    final requestHeaders = Map<String, String>.from(headers)
      ..remove('host')
      ..['Authorization'] = authorization;

    final response = await http.put(uri, headers: requestHeaders, body: body);
    if (response.statusCode != 200 && response.statusCode != 204) {
      throw Exception('S3 上传失败 (${response.statusCode}): ${response.body}');
    }
  }

  static String _buildAuthorizationHeader({
    required String method,
    required Uri uri,
    required Map<String, String> headers,
    required String payloadHash,
    required String accessKeyId,
    required String secretAccessKey,
    required String region,
    required String dateStamp,
    required String amzDate,
  }) {
    final sortedHeaderKeys = headers.keys.map((k) => k.toLowerCase()).toList()
      ..sort();
    final canonicalHeaders = sortedHeaderKeys
        .map((key) {
          final originalKey = headers.keys.firstWhere((k) => k.toLowerCase() == key);
          return '$key:${headers[originalKey]!.trim()}';
        })
        .join('\n');
    final signedHeaders = sortedHeaderKeys.join(';');

    final canonicalRequest = [
      method,
      uri.path.isEmpty ? '/' : uri.path,
      uri.hasQuery ? uri.query : '',
      '$canonicalHeaders\n',
      signedHeaders,
      payloadHash,
    ].join('\n');

    final credentialScope = '$dateStamp/$region/s3/aws4_request';
    final stringToSign = [
      'AWS4-HMAC-SHA256',
      amzDate,
      credentialScope,
      sha256.convert(utf8.encode(canonicalRequest)).toString(),
    ].join('\n');

    final signingKey = _deriveSigningKey(
      secretAccessKey: secretAccessKey,
      dateStamp: dateStamp,
      region: region,
      service: 's3',
    );
    final signature = Hmac(sha256, signingKey)
        .convert(utf8.encode(stringToSign))
        .bytes
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();

    return 'AWS4-HMAC-SHA256 Credential=$accessKeyId/$credentialScope, '
        'SignedHeaders=$signedHeaders, Signature=$signature';
  }

  static List<int> _deriveSigningKey({
    required String secretAccessKey,
    required String dateStamp,
    required String region,
    required String service,
  }) {
    final kDate = Hmac(sha256, utf8.encode('AWS4$secretAccessKey'))
        .convert(utf8.encode(dateStamp))
        .bytes;
    final kRegion = Hmac(sha256, kDate).convert(utf8.encode(region)).bytes;
    final kService = Hmac(sha256, kRegion).convert(utf8.encode(service)).bytes;
    return Hmac(sha256, kService).convert(utf8.encode('aws4_request')).bytes;
  }

  static String _formatAmzDate(DateTime utc) {
    final y = utc.year.toString().padLeft(4, '0');
    final m = utc.month.toString().padLeft(2, '0');
    final d = utc.day.toString().padLeft(2, '0');
    final h = utc.hour.toString().padLeft(2, '0');
    final min = utc.minute.toString().padLeft(2, '0');
    final s = utc.second.toString().padLeft(2, '0');
    return '$y$m$d' 'T' '$h$min$s' 'Z';
  }

  static String _mimeTypeForPath(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.wav')) return 'audio/wav';
    if (lower.endsWith('.mp3')) return 'audio/mpeg';
    if (lower.endsWith('.m4a')) return 'audio/mp4';
    return 'application/octet-stream';
  }
}
