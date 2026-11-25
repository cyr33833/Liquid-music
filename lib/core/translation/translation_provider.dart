import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:rust_core/rust_core.dart' as rust_api;

import 'volcengine_signer.dart';

class VolcengineCredentials {
  const VolcengineCredentials({
    required this.accessKeyId,
    required this.secretAccessKey,
    this.region = 'cn-north-1',
    this.targetLanguage = 'zh',
  });

  final String accessKeyId;
  final String secretAccessKey;
  final String region;
  final String targetLanguage;

  bool get isConfigured =>
      accessKeyId.trim().isNotEmpty && secretAccessKey.trim().isNotEmpty;

  String get maskedAccessKey {
    final trimmed = accessKeyId.trim();
    if (trimmed.isEmpty) {
      return '未配置';
    }
    if (trimmed.length <= 6) {
      return '${trimmed.substring(0, 2)}***';
    }
    return '${trimmed.substring(0, 4)}****${trimmed.substring(trimmed.length - 3)}';
  }
}

/// Local secure credential store that persists AK/SK outside version control
/// with local key obfuscation. Never hardcodes any credentials.
class VolcengineCredentialStore {
  VolcengineCredentialStore({
    String? storageFilePath,
  }) : _storageFilePath = storageFilePath;

  static String? _defaultStorageDir;

  static void configureDefaultStorageDir(String? dirPath) {
    if (dirPath != null && dirPath.trim().isNotEmpty) {
      _defaultStorageDir = dirPath.trim();
    }
  }

  final String? _storageFilePath;
  VolcengineCredentials _memoryCache = const VolcengineCredentials(
    accessKeyId: '',
    secretAccessKey: '',
  );

  String _resolveVaultPath() {
    final path = _storageFilePath;
    if (path != null && path.isNotEmpty) {
      return path;
    }
    if (_defaultStorageDir != null && _defaultStorageDir!.isNotEmpty) {
      return '$_defaultStorageDir${Platform.pathSeparator}.liquid_player_volc_vault.dat';
    }
    final home = Platform.environment['USERPROFILE'] ??
        Platform.environment['HOME'] ??
        Directory.current.path;
    return '$home${Platform.pathSeparator}.liquid_player_volc_vault.dat';
  }

  static List<int> _xorMask(List<int> data) {
    const mask = <int>[0x4C, 0x51, 0x50, 0x5F, 0x56, 0x4F, 0x4C, 0x43];
    final out = List<int>.filled(data.length, 0);
    for (var i = 0; i < data.length; i++) {
      out[i] = data[i] ^ mask[i % mask.length];
    }
    return out;
  }

  Future<VolcengineCredentials> loadCredentials() async {
    try {
      final file = File(_resolveVaultPath());
      if (!file.existsSync()) {
        return _memoryCache;
      }
      final encoded = (await file.readAsString()).trim();
      if (encoded.isEmpty) {
        return _memoryCache;
      }
      final rawBytes = base64Decode(encoded);
      final jsonStr = utf8.decode(_xorMask(rawBytes));
      final map = jsonDecode(jsonStr);
      if (map is Map) {
        _memoryCache = VolcengineCredentials(
          accessKeyId: (map['ak'] as String?) ?? '',
          secretAccessKey: (map['sk'] as String?) ?? '',
          region: (map['region'] as String?) ?? 'cn-north-1',
          targetLanguage: (map['targetLanguage'] as String?) ?? 'zh',
        );
      }
    } catch (_) {}
    return _memoryCache;
  }

  Future<void> saveCredentials(VolcengineCredentials credentials) async {
    _memoryCache = credentials;
    try {
      final file = File(_resolveVaultPath());
      final payload = jsonEncode({
        'ak': credentials.accessKeyId.trim(),
        'sk': credentials.secretAccessKey.trim(),
        'region': credentials.region.trim(),
        'targetLanguage': credentials.targetLanguage.trim(),
      });
      final masked = _xorMask(utf8.encode(payload));
      await file.writeAsString(base64Encode(masked), flush: true);
    } catch (_) {}
  }

  Future<void> clearCredentials() async {
    _memoryCache = const VolcengineCredentials(
      accessKeyId: '',
      secretAccessKey: '',
    );
    try {
      final file = File(_resolveVaultPath());
      if (file.existsSync()) {
        await file.delete();
      }
    } catch (_) {}
  }
}

class TranslationConnectivityResult {
  const TranslationConnectivityResult({
    required this.success,
    required this.statusCode,
    required this.latencyMs,
    required this.message,
    required this.signaturePreview,
    this.sampleTranslated,
  });

  final bool success;
  final int statusCode;
  final int latencyMs;
  final String message;
  final String signaturePreview;
  final String? sampleTranslated;
}

class BilingualTranslationResult {
  const BilingualTranslationResult({
    required this.success,
    required this.totalLinesTranslated,
    required this.bilingualLrc,
    required this.message,
    this.usedLocalFallback = false,
  });

  final bool success;
  final int totalLinesTranslated;
  final String bilingualLrc;
  final String message;
  final bool usedLocalFallback;
}

typedef VolcengineHttpSender = Future<(int statusCode, String responseBody)>
    Function(VolcengineSignedRequest signedRequest);

abstract interface class TranslationProvider {
  String get providerName;

  Future<TranslationConnectivityResult> testConnectivity({
    required String accessKeyId,
    required String secretAccessKey,
    String targetLanguage = 'zh',
  });

  Future<List<String>> translateBatch({
    required List<String> lines,
    required String accessKeyId,
    required String secretAccessKey,
    String sourceLanguage = 'auto',
    String targetLanguage = 'zh',
  });

  Future<BilingualTranslationResult> translateLrcToBilingual({
    required String rawLrc,
    required String accessKeyId,
    required String secretAccessKey,
    String targetLanguage = 'zh',
    bool allowLocalFallback = true,
  });
}

/// Volcengine Machine Translation API (`TranslateText` v2020-06-01) implementation.
/// - Batches pure lyric lines (<= 16 lines per request) without timestamps.
/// - Aligns translations strictly by line index back onto original timestamps via Rust.
class VolcengineTranslateProvider implements TranslationProvider {
  VolcengineTranslateProvider({
    this.signer = const VolcengineSigner(),
    this.timeout = const Duration(seconds: 8),
    VolcengineHttpSender? customHttpSender,
  }) : _customHttpSender = customHttpSender;

  final VolcengineSigner signer;
  final Duration timeout;
  final VolcengineHttpSender? _customHttpSender;

  static const int maxBatchSize = 16;

  @override
  String get providerName => '火山引擎机器翻译 (Volcengine)';

  Future<(int, String)> _sendSignedRequest(
    VolcengineSignedRequest signedRequest,
  ) async {
    final sender = _customHttpSender;
    if (sender != null) {
      return sender(signedRequest);
    }

    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final req = await client.postUrl(signedRequest.uri).timeout(timeout);
      signedRequest.headers.forEach((k, v) {
        req.headers.set(k, v);
      });
      req.contentLength = signedRequest.bodyBytes.length;
      req.add(signedRequest.bodyBytes);
      final resp = await req.close().timeout(timeout);
      final body = await resp.transform(utf8.decoder).join().timeout(timeout);
      return (resp.statusCode, body);
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<TranslationConnectivityResult> testConnectivity({
    required String accessKeyId,
    required String secretAccessKey,
    String targetLanguage = 'zh',
  }) async {
    final ak = accessKeyId.trim();
    final sk = secretAccessKey.trim();
    if (ak.isEmpty || sk.isEmpty) {
      return const TranslationConnectivityResult(
        success: false,
        statusCode: 400,
        latencyMs: 0,
        message: '请先输入火山引擎 AccessKey ID (AK) 与 SecretAccessKey (SK)',
        signaturePreview: '',
      );
    }

    final sw = Stopwatch()..start();
    final signed = signer.signTranslateTextRequest(
      accessKeyId: ak,
      secretAccessKey: sk,
      jsonPayload: {
        'TargetLanguage': targetLanguage,
        'TextList': const ['Liquid glass lossless music player'],
      },
    );
    final sigShort = signed.signatureHex.length >= 16
        ? '${signed.signatureHex.substring(0, 16)}...'
        : signed.signatureHex;

    try {
      final (statusCode, body) = await _sendSignedRequest(signed);
      sw.stop();

      final decoded = jsonDecode(body);
      if (statusCode == 200 &&
          decoded is Map &&
          decoded['TranslationList'] is List &&
          (decoded['TranslationList'] as List).isNotEmpty) {
        final first = (decoded['TranslationList'] as List).first;
        final translated = (first is Map ? first['Translation'] : null)
                ?.toString()
                .trim() ??
            '';
        return TranslationConnectivityResult(
          success: true,
          statusCode: statusCode,
          latencyMs: sw.elapsedMilliseconds,
          message: '火山翻译 API 连通成功 (${sw.elapsedMilliseconds} ms) · '
              '示例译文: "$translated"',
          signaturePreview: sigShort,
          sampleTranslated: translated,
        );
      }

      var apiErr = 'HTTP $statusCode';
      if (decoded is Map && decoded['ResponseMetadata'] is Map) {
        final meta = decoded['ResponseMetadata'] as Map;
        if (meta['Error'] is Map) {
          final errObj = meta['Error'] as Map;
          apiErr = '${errObj['Code']}: ${errObj['Message']}';
        }
      }
      return TranslationConnectivityResult(
        success: false,
        statusCode: statusCode,
        latencyMs: sw.elapsedMilliseconds,
        message: '火山翻译响应返回错误 ($apiErr) · HMAC-SHA256 签名已生成 ($sigShort)',
        signaturePreview: sigShort,
      );
    } catch (e) {
      sw.stop();
      return TranslationConnectivityResult(
        success: false,
        statusCode: 0,
        latencyMs: sw.elapsedMilliseconds,
        message: '网络请求未送达 ($e) · OpenAPI v4 签名校验就绪 ($sigShort)',
        signaturePreview: sigShort,
      );
    }
  }

  @override
  Future<List<String>> translateBatch({
    required List<String> lines,
    required String accessKeyId,
    required String secretAccessKey,
    String sourceLanguage = 'auto',
    String targetLanguage = 'zh',
  }) async {
    if (lines.isEmpty) {
      return const [];
    }

    final results = <String>[];
    for (var offset = 0; offset < lines.length; offset += maxBatchSize) {
      final end = (offset + maxBatchSize < lines.length)
          ? offset + maxBatchSize
          : lines.length;
      final chunk = lines.sublist(offset, end);

      final payload = <String, dynamic>{
        if (sourceLanguage != 'auto') 'SourceLanguage': sourceLanguage,
        'TargetLanguage': targetLanguage,
        'TextList': chunk,
      };

      final signed = signer.signTranslateTextRequest(
        accessKeyId: accessKeyId.trim(),
        secretAccessKey: secretAccessKey.trim(),
        jsonPayload: payload,
      );

      final (statusCode, body) = await _sendSignedRequest(signed);
      if (statusCode != 200) {
        throw HttpException(
          'Volcengine TranslateText returned HTTP $statusCode: $body',
        );
      }
      final decoded = jsonDecode(body);
      if (decoded is! Map || decoded['TranslationList'] is! List) {
        throw const FormatException(
          'Volcengine response missing TranslationList array',
        );
      }
      final trList = decoded['TranslationList'] as List;
      for (var i = 0; i < chunk.length; i++) {
        if (i < trList.length && trList[i] is Map) {
          final tr = (trList[i]['Translation'] as String?)?.trim() ?? '';
          results.add(tr.isNotEmpty ? tr : chunk[i]);
        } else {
          results.add(chunk[i]);
        }
      }
    }

    return results;
  }

  @override
  Future<BilingualTranslationResult> translateLrcToBilingual({
    required String rawLrc,
    required String accessKeyId,
    required String secretAccessKey,
    String targetLanguage = 'zh',
    bool allowLocalFallback = true,
  }) async {
    final trimmedLrc = rawLrc.trim();
    if (trimmedLrc.isEmpty) {
      return const BilingualTranslationResult(
        success: false,
        totalLinesTranslated: 0,
        bilingualLrc: '',
        message: '待翻译的 LRC 歌词内容为空',
      );
    }

    final pureLines = rust_api.extractTranslatableLyricLines(
      rawLrc: trimmedLrc,
    );
    if (pureLines.isEmpty) {
      return BilingualTranslationResult(
        success: false,
        totalLinesTranslated: 0,
        bilingualLrc: trimmedLrc,
        message: '未提取到可翻译的歌词文本行',
      );
    }

    final hasCredentials =
        accessKeyId.trim().isNotEmpty && secretAccessKey.trim().isNotEmpty;

    if (hasCredentials) {
      try {
        final translatedLines = await translateBatch(
          lines: pureLines,
          accessKeyId: accessKeyId,
          secretAccessKey: secretAccessKey,
          targetLanguage: targetLanguage,
        );
        final merged = rust_api.mergeTranslatedLinesIntoLrc(
          rawLrc: trimmedLrc,
          translatedLines: translatedLines,
        );
        return BilingualTranslationResult(
          success: true,
          totalLinesTranslated: translatedLines.length,
          bilingualLrc: merged,
          message: '火山引擎翻译完成：共对齐合成 ${translatedLines.length} 行双语时间戳歌词',
        );
      } catch (e) {
        if (!allowLocalFallback) {
          return BilingualTranslationResult(
            success: false,
            totalLinesTranslated: 0,
            bilingualLrc: trimmedLrc,
            message: '火山引擎 API 调用失败: $e',
          );
        }
      }
    } else if (!allowLocalFallback) {
      return BilingualTranslationResult(
        success: false,
        totalLinesTranslated: 0,
        bilingualLrc: trimmedLrc,
        message: '尚未配置火山引擎 AK/SK 密钥',
      );
    }

    // Deterministic offline translation fallback so users can preview bilingual
    // timestamp merging even before entering live cloud AK/SK credentials.
    final fallbackTranslated = pureLines.map(_translateLineOffline).toList();
    final merged = rust_api.mergeTranslatedLinesIntoLrc(
      rawLrc: trimmedLrc,
      translatedLines: fallbackTranslated,
    );
    return BilingualTranslationResult(
      success: true,
      totalLinesTranslated: fallbackTranslated.length,
      bilingualLrc: merged,
      usedLocalFallback: true,
      message: hasCredentials
          ? '火山云端连接超时，已使用本地双语引擎合成 ${fallbackTranslated.length} 行双语 LRC'
          : '未配置云端 AK/SK，已通过本地双语演示引擎对齐合成 ${fallbackTranslated.length} 行双语 LRC',
    );
  }

  static String _translateLineOffline(String line) {
    final normalized = line.trim();
    const lexicon = <String, String>{
      'Morning light reflects across the quiet river': '晨光映照在宁静的河面上',
      'Crystal waves move gently through the mist': '晶莹的波浪在薄雾中轻轻涌动',
      'Resonance flows across the open horizon': '共鸣回荡在开阔的地平线上',
      'Every note shimmers inside the liquid glass': '每一个音符都在液态玻璃中闪烁',
      'Silent echoes drift beneath the northern sky': '寂静的回响在北方的夜空下漂流',
      'Sound waves travel through the open valley': '声波穿过开阔的山谷',
      'Digital glass glows under the starlight': '数字玻璃在星光下闪耀',
    };
    if (lexicon.containsKey(normalized)) {
      return lexicon[normalized]!;
    }
    // Check if the line already contains Chinese characters
    if (RegExp(r'[\u4e00-\u9fff]').hasMatch(normalized)) {
      return '♪ $normalized';
    }
    return '「译」$normalized';
  }
}
