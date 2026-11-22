import 'dart:convert';
import 'dart:typed_data';

import 'package:rust_core/rust_core.dart' as rust_api;

class VolcengineSignedRequest {
  const VolcengineSignedRequest({
    required this.uri,
    required this.headers,
    required this.bodyBytes,
    required this.xDate,
    required this.contentSha256,
    required this.canonicalRequest,
    required this.stringToSign,
    required this.signatureHex,
  });

  final Uri uri;
  final Map<String, String> headers;
  final Uint8List bodyBytes;
  final String xDate;
  final String contentSha256;
  final String canonicalRequest;
  final String stringToSign;
  final String signatureHex;
}

/// Volcengine OpenAPI v4 (`HMAC-SHA256`) request signer for Machine Translation (`TranslateText`).
/// Uses native Rust `sha2` (`sha256HexDigest` & `hmacSha256Digest`) via `flutter_rust_bridge`.
class VolcengineSigner {
  const VolcengineSigner({
    this.host = 'translate.volcengineapi.com',
    this.region = 'cn-north-1',
    this.service = 'translate',
  });

  final String host;
  final String region;
  final String service;

  static String formatUtcTimestamp(DateTime utcTime) {
    final u = utcTime.toUtc();
    String two(int n) => n.toString().padLeft(2, '0');
    final y = u.year.toString().padLeft(4, '0');
    return '$y${two(u.month)}${two(u.day)}T${two(u.hour)}${two(u.minute)}${two(u.second)}Z';
  }

  static String bytesToHex(List<int> bytes) {
    final sb = StringBuffer();
    for (final b in bytes) {
      sb.write((b & 0xFF).toRadixString(16).padLeft(2, '0'));
    }
    return sb.toString();
  }

  static String sha256Hex(List<int> input) =>
      rust_api.sha256HexDigest(data: input);

  static Uint8List hmacSha256(List<int> key, List<int> message) =>
      rust_api.hmacSha256Digest(key: key, message: message);

  VolcengineSignedRequest signTranslateTextRequest({
    required String accessKeyId,
    required String secretAccessKey,
    required Map<String, dynamic> jsonPayload,
    DateTime? timestampUtc,
    String action = 'TranslateText',
    String version = '2020-06-01',
  }) {
    final xDate = formatUtcTimestamp(timestampUtc ?? DateTime.now().toUtc());
    final shortDate = xDate.substring(0, 8);
    final bodyString = jsonEncode(jsonPayload);
    final bodyBytes = Uint8List.fromList(utf8.encode(bodyString));
    final contentSha256 = sha256Hex(bodyBytes);

    final queryMap = <String, String>{
      'Action': action,
      'Version': version,
    };
    final sortedKeys = queryMap.keys.toList()..sort();
    final canonicalQueryString = sortedKeys
        .map(
          (k) =>
              '${Uri.encodeQueryComponent(k)}=${Uri.encodeQueryComponent(queryMap[k]!)}',
        )
        .join('&');

    const contentType = 'application/json; charset=utf-8';
    const signedHeaders = 'content-type;host;x-content-sha256;x-date';
    final canonicalHeaders = 'content-type:$contentType\n'
        'host:$host\n'
        'x-content-sha256:$contentSha256\n'
        'x-date:$xDate\n';

    final canonicalRequest = [
      'POST',
      '/',
      canonicalQueryString,
      canonicalHeaders,
      signedHeaders,
      contentSha256,
    ].join('\n');

    final canonicalRequestHash = sha256Hex(utf8.encode(canonicalRequest));
    final credentialScope = '$shortDate/$region/$service/request';
    final stringToSign = [
      'HMAC-SHA256',
      xDate,
      credentialScope,
      canonicalRequestHash,
    ].join('\n');

    final kDate = hmacSha256(
      utf8.encode(secretAccessKey.trim()),
      utf8.encode(shortDate),
    );
    final kRegion = hmacSha256(kDate, utf8.encode(region));
    final kService = hmacSha256(kRegion, utf8.encode(service));
    final kSigning = hmacSha256(kService, utf8.encode('request'));
    final signatureHex = bytesToHex(
      hmacSha256(kSigning, utf8.encode(stringToSign)),
    );

    final authorization = 'HMAC-SHA256 '
        'Credential=${accessKeyId.trim()}/$credentialScope, '
        'SignedHeaders=$signedHeaders, '
        'Signature=$signatureHex';

    final uri = Uri.parse('https://$host/?$canonicalQueryString');
    final headers = <String, String>{
      'Content-Type': contentType,
      'Host': host,
      'X-Date': xDate,
      'X-Content-Sha256': contentSha256,
      'Authorization': authorization,
    };

    return VolcengineSignedRequest(
      uri: uri,
      headers: headers,
      bodyBytes: bodyBytes,
      xDate: xDate,
      contentSha256: contentSha256,
      canonicalRequest: canonicalRequest,
      stringToSign: stringToSign,
      signatureHex: signatureHex,
    );
  }
}
