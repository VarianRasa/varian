import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../media/domain/content_collections.dart';

enum AtelierHostingProvider {
  cloudflarePages('cloudflare_pages', 'Cloudflare Pages'),
  vercel('vercel', 'Vercel');

  final String wireName;
  final String label;

  const AtelierHostingProvider(this.wireName, this.label);

  static AtelierHostingProvider? fromWireName(String? raw) =>
      switch (raw?.trim().toLowerCase()) {
        'cloudflare_pages' => AtelierHostingProvider.cloudflarePages,
        'vercel' => AtelierHostingProvider.vercel,
        _ => null,
      };
}

/// Non-secret hosting deployment configuration.
///
/// Credentials are NEVER persisted inside [AtelierHostingConfig]; pass a
/// runtime bearer token to [AtelierHostingDeployService.deploySite] and store
/// only an optional [VarianSecretRef] handle in project metadata.
class AtelierHostingConfig {
  final AtelierHostingProvider provider;
  final String projectName;
  final String? accountId;
  final String? teamId;
  final String? branch;
  final String? customDomain;
  final VarianSecretRef? tokenRef;

  const AtelierHostingConfig({
    required this.provider,
    required this.projectName,
    this.accountId,
    this.teamId,
    this.branch,
    this.customDomain,
    this.tokenRef,
  });

  List<String> validate() {
    final errors = <String>[];
    if (!RegExp(r'^[a-z0-9][a-z0-9_-]{0,62}$').hasMatch(projectName.trim())) {
      errors.add(
        'Project name must be lowercase alphanumeric/hyphen/underscore (1-63 chars).',
      );
    }
    if (provider == AtelierHostingProvider.cloudflarePages) {
      final acct = accountId?.trim() ?? '';
      if (!RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(acct)) {
        errors.add('Cloudflare accountId is required and must be valid.');
      }
    }
    if (customDomain != null && customDomain!.trim().isNotEmpty) {
      if (!AtelierHostingDeployService.isValidCustomDomain(customDomain!)) {
        errors.add('Custom domain is not a valid public hostname.');
      }
    }
    if (tokenRef != null) {
      errors.addAll(tokenRef!.validate());
    }
    return errors;
  }

  Map<String, dynamic> toJson() => {
    'provider': provider.wireName,
    'projectName': projectName,
    if (accountId != null) 'accountId': accountId,
    if (teamId != null) 'teamId': teamId,
    if (branch != null) 'branch': branch,
    if (customDomain != null) 'customDomain': customDomain,
    if (tokenRef != null) 'tokenRef': tokenRef!.toJson(),
  };

  factory AtelierHostingConfig.fromJson(Map<String, dynamic> json) {
    final rawRef = json['tokenRef'];
    return AtelierHostingConfig(
      provider:
          AtelierHostingProvider.fromWireName(json['provider']?.toString()) ??
          AtelierHostingProvider.cloudflarePages,
      projectName: json['projectName']?.toString() ?? '',
      accountId: json['accountId']?.toString(),
      teamId: json['teamId']?.toString(),
      branch: json['branch']?.toString(),
      customDomain: json['customDomain']?.toString(),
      tokenRef: rawRef is Map
          ? VarianSecretRef.fromJson(
              rawRef.map((k, v) => MapEntry(k.toString(), v)),
            )
          : null,
    );
  }
}

class AtelierDeployReceipt {
  final AtelierHostingProvider provider;
  final String deploymentId;
  final String deployUrl;
  final String? customDomain;
  final int fileCount;
  final int totalBytes;
  final DateTime deployedAt;
  final String status;

  const AtelierDeployReceipt({
    required this.provider,
    required this.deploymentId,
    required this.deployUrl,
    this.customDomain,
    required this.fileCount,
    required this.totalBytes,
    required this.deployedAt,
    this.status = 'ready',
  });

  Map<String, dynamic> toJson() => {
    'provider': provider.wireName,
    'deploymentId': deploymentId,
    'deployUrl': deployUrl,
    if (customDomain != null) 'customDomain': customDomain,
    'fileCount': fileCount,
    'totalBytes': totalBytes,
    'deployedAt': deployedAt.toUtc().toIso8601String(),
    'status': status,
  };

  factory AtelierDeployReceipt.fromJson(Map<String, dynamic> json) =>
      AtelierDeployReceipt(
        provider:
            AtelierHostingProvider.fromWireName(json['provider']?.toString()) ??
            AtelierHostingProvider.cloudflarePages,
        deploymentId: json['deploymentId']?.toString() ?? '',
        deployUrl: json['deployUrl']?.toString() ?? '',
        customDomain: json['customDomain']?.toString(),
        fileCount: (json['fileCount'] as num?)?.toInt() ?? 0,
        totalBytes: (json['totalBytes'] as num?)?.toInt() ?? 0,
        deployedAt:
            DateTime.tryParse(json['deployedAt']?.toString() ?? '')?.toUtc() ??
            DateTime.now().toUtc(),
        status: json['status']?.toString() ?? 'ready',
      );
}

class AtelierHostingDeployException implements Exception {
  final AtelierHostingProvider provider;
  final int? statusCode;
  final String message;

  const AtelierHostingDeployException({
    required this.provider,
    this.statusCode,
    required this.message,
  });

  @override
  String toString() =>
      'AtelierHostingDeployException(${provider.wireName}, status=$statusCode): $message';
}

/// Deploys compiled Atelier static sites to Cloudflare Pages (Direct Upload)
/// or Vercel (`/v13/deployments`) using an injectable [http.Client].
///
/// Bearer tokens are sent strictly via the `Authorization` header and are
/// never logged or echoed in error messages.
class AtelierHostingDeployService {
  static const String defaultCloudflareApiBase = 'https://api.cloudflare.com';
  static const String defaultVercelApiBase = 'https://api.vercel.com';

  static final RegExp _domainLabelPattern = RegExp(
    r'^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$',
  );
  static final RegExp _ipv4Pattern = RegExp(r'^\d{1,3}(?:\.\d{1,3}){3}$');

  final http.Client? httpClient;
  final String cloudflareApiBase;
  final String vercelApiBase;
  final Duration timeout;

  const AtelierHostingDeployService({
    this.httpClient,
    this.cloudflareApiBase = defaultCloudflareApiBase,
    this.vercelApiBase = defaultVercelApiBase,
    this.timeout = const Duration(seconds: 30),
  });

  /// Validates a public custom domain hostname (rejects schemes, paths,
  /// ports, whitespace, control characters, IP literals, and local hostnames).
  static bool isValidCustomDomain(String raw) {
    final trimmed = raw.trim().toLowerCase();
    if (trimmed.length < 3 || trimmed.length > 253) return false;
    if (RegExp(r'[\s:/\\\x00-\x1f\x7f]').hasMatch(trimmed)) return false;
    if (trimmed.contains('..') ||
        trimmed.startsWith('.') ||
        trimmed.endsWith('.')) {
      return false;
    }
    if (_ipv4Pattern.hasMatch(trimmed) || trimmed.contains(':')) return false;
    if (trimmed == 'localhost' ||
        trimmed.endsWith('.localhost') ||
        trimmed.endsWith('.local') ||
        trimmed.endsWith('.internal')) {
      return false;
    }
    final labels = trimmed.split('.');
    if (labels.length < 2) return false;
    if (labels.last.length < 2 ||
        !RegExp(r'^[a-z]{2,63}$').hasMatch(labels.last)) {
      return false;
    }
    return labels.every(_domainLabelPattern.hasMatch);
  }

  static String? normalizeCustomDomain(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final trimmed = raw.trim().toLowerCase();
    return isValidCustomDomain(trimmed) ? trimmed : null;
  }

  /// Deploys [files] (relative POSIX path -> bytes) to the configured hosting
  /// provider and returns a typed [AtelierDeployReceipt].
  Future<AtelierDeployReceipt> deploySite({
    required AtelierHostingConfig config,
    required Map<String, Uint8List> files,
    required String bearerToken,
  }) async {
    final token = bearerToken.trim();
    if (token.isEmpty) {
      throw AtelierHostingDeployException(
        provider: config.provider,
        message: 'A hosting API bearer token is required.',
      );
    }

    final configErrors = config.validate();
    if (configErrors.isNotEmpty) {
      throw AtelierHostingDeployException(
        provider: config.provider,
        message: configErrors.join(' '),
      );
    }

    if (files.isEmpty) {
      throw AtelierHostingDeployException(
        provider: config.provider,
        message: 'Cannot deploy an empty site bundle.',
      );
    }

    final normalizedFiles = _sanitizeBundlePaths(files, config.provider);
    final client = httpClient ?? http.Client();
    final ownsClient = httpClient == null;
    try {
      return switch (config.provider) {
        AtelierHostingProvider.cloudflarePages => await _deployCloudflarePages(
          client: client,
          config: config,
          files: normalizedFiles,
          bearerToken: token,
        ),
        AtelierHostingProvider.vercel => await _deployVercel(
          client: client,
          config: config,
          files: normalizedFiles,
          bearerToken: token,
        ),
      };
    } finally {
      if (ownsClient) {
        client.close();
      }
    }
  }

  Future<AtelierDeployReceipt> _deployCloudflarePages({
    required http.Client client,
    required AtelierHostingConfig config,
    required Map<String, Uint8List> files,
    required String bearerToken,
  }) async {
    final accountId = config.accountId!.trim();
    final projectName = config.projectName.trim();
    final endpoint = Uri.parse(
      '${cloudflareApiBase.replaceFirst(RegExp(r'/+$'), '')}'
      '/client/v4/accounts/$accountId/pages/projects/$projectName/deployments',
    );

    final manifest = <String, String>{};
    final uniqueBlobs = <String, ({String path, Uint8List bytes})>{};
    var totalBytes = 0;

    final sortedPaths = files.keys.toList()..sort();
    for (final relPath in sortedPaths) {
      final bytes = files[relPath]!;
      totalBytes += bytes.length;
      final hash = sha256.convert(bytes).toString().substring(0, 32);
      manifest['/$relPath'] = hash;
      uniqueBlobs.putIfAbsent(hash, () => (path: relPath, bytes: bytes));
    }

    final request = http.MultipartRequest('POST', endpoint)
      ..headers['Authorization'] = 'Bearer $bearerToken'
      ..fields['manifest'] = jsonEncode(manifest);

    final branch = config.branch?.trim();
    if (branch != null && branch.isNotEmpty) {
      request.fields['branch'] = branch;
    }

    for (final entry in uniqueBlobs.entries) {
      request.files.add(
        http.MultipartFile.fromBytes(
          entry.key,
          entry.value.bytes,
          filename: entry.value.path,
        ),
      );
    }

    final streamed = await client.send(request).timeout(timeout);
    final response = await http.Response.fromStream(streamed).timeout(timeout);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AtelierHostingDeployException(
        provider: AtelierHostingProvider.cloudflarePages,
        statusCode: response.statusCode,
        message: _sanitizeProviderError(
          'Cloudflare Pages deploy failed (HTTP ${response.statusCode}).',
          bearerToken,
        ),
      );
    }

    final decoded = _decodeJsonMap(
      response.body,
      AtelierHostingProvider.cloudflarePages,
    );
    if (decoded['success'] == false) {
      throw AtelierHostingDeployException(
        provider: AtelierHostingProvider.cloudflarePages,
        statusCode: response.statusCode,
        message: _sanitizeProviderError(
          'Cloudflare Pages reported deployment failure.',
          bearerToken,
        ),
      );
    }
    final result = decoded['result'] is Map
        ? Map<String, dynamic>.from(decoded['result'] as Map)
        : decoded;
    final deploymentId = result['id']?.toString().trim() ?? '';
    final rawUrl = result['url']?.toString().trim() ?? '';
    if (deploymentId.isEmpty || rawUrl.isEmpty) {
      throw const AtelierHostingDeployException(
        provider: AtelierHostingProvider.cloudflarePages,
        message: 'Cloudflare Pages response missing deployment id or url.',
      );
    }
    final normalizedUrl = _normalizeHttpsDeployUrl(
      rawUrl,
      AtelierHostingProvider.cloudflarePages,
    );
    final stageStatus =
        (result['latest_stage'] is Map
                ? (result['latest_stage'] as Map)['status']?.toString()
                : null)
            ?.trim() ??
        'ready';

    return AtelierDeployReceipt(
      provider: AtelierHostingProvider.cloudflarePages,
      deploymentId: deploymentId,
      deployUrl: normalizedUrl,
      customDomain: normalizeCustomDomain(config.customDomain),
      fileCount: files.length,
      totalBytes: totalBytes,
      deployedAt: DateTime.now().toUtc(),
      status: stageStatus.isEmpty ? 'ready' : stageStatus,
    );
  }

  Future<AtelierDeployReceipt> _deployVercel({
    required http.Client client,
    required AtelierHostingConfig config,
    required Map<String, Uint8List> files,
    required String bearerToken,
  }) async {
    final base = vercelApiBase.replaceFirst(RegExp(r'/+$'), '');
    final teamId = config.teamId?.trim();
    final endpoint = Uri.parse('$base/v13/deployments').replace(
      queryParameters: teamId != null && teamId.isNotEmpty
          ? {'teamId': teamId}
          : null,
    );

    var totalBytes = 0;
    final sortedPaths = files.keys.toList()..sort();
    final vercelFiles = <Map<String, String>>[];
    for (final relPath in sortedPaths) {
      final bytes = files[relPath]!;
      totalBytes += bytes.length;
      vercelFiles.add({
        'file': relPath,
        'data': base64Encode(bytes),
        'encoding': 'base64',
      });
    }

    final payload = <String, dynamic>{
      'name': config.projectName.trim(),
      'target': 'production',
      'files': vercelFiles,
      'projectSettings': {'framework': null},
    };

    final response = await client
        .post(
          endpoint,
          headers: {
            'Authorization': 'Bearer $bearerToken',
            'Content-Type': 'application/json; charset=utf-8',
          },
          body: jsonEncode(payload),
        )
        .timeout(timeout);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AtelierHostingDeployException(
        provider: AtelierHostingProvider.vercel,
        statusCode: response.statusCode,
        message: _sanitizeProviderError(
          'Vercel deploy failed (HTTP ${response.statusCode}).',
          bearerToken,
        ),
      );
    }

    final decoded = _decodeJsonMap(
      response.body,
      AtelierHostingProvider.vercel,
    );
    final deploymentId = decoded['id']?.toString().trim() ?? '';
    final rawUrl = decoded['url']?.toString().trim() ?? '';
    if (deploymentId.isEmpty || rawUrl.isEmpty) {
      throw const AtelierHostingDeployException(
        provider: AtelierHostingProvider.vercel,
        message: 'Vercel response missing deployment id or url.',
      );
    }
    final normalizedUrl = _normalizeHttpsDeployUrl(
      rawUrl,
      AtelierHostingProvider.vercel,
    );
    final status =
        decoded['readyState']?.toString().trim().toLowerCase() ?? 'ready';

    return AtelierDeployReceipt(
      provider: AtelierHostingProvider.vercel,
      deploymentId: deploymentId,
      deployUrl: normalizedUrl,
      customDomain: normalizeCustomDomain(config.customDomain),
      fileCount: files.length,
      totalBytes: totalBytes,
      deployedAt: DateTime.now().toUtc(),
      status: status.isEmpty ? 'ready' : status,
    );
  }

  Map<String, Uint8List> _sanitizeBundlePaths(
    Map<String, Uint8List> rawFiles,
    AtelierHostingProvider provider,
  ) {
    final cleaned = <String, Uint8List>{};
    for (final entry in rawFiles.entries) {
      var normalized = entry.key.replaceAll('\\', '/').trim();
      while (normalized.startsWith('/')) {
        normalized = normalized.substring(1);
      }
      if (normalized.isEmpty ||
          normalized.contains('..') ||
          RegExp(r'[\x00-\x1f\x7f]').hasMatch(normalized)) {
        throw AtelierHostingDeployException(
          provider: provider,
          message: 'Unsafe file path in deployment bundle: ${entry.key}',
        );
      }
      cleaned[normalized] = entry.value;
    }
    return cleaned;
  }

  Map<String, dynamic> _decodeJsonMap(
    String rawBody,
    AtelierHostingProvider provider,
  ) {
    try {
      final decoded = jsonDecode(rawBody);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {
      // Fall through to typed exception below.
    }
    throw AtelierHostingDeployException(
      provider: provider,
      message: 'Hosting provider returned a non-JSON response.',
    );
  }

  String _normalizeHttpsDeployUrl(
    String rawUrl,
    AtelierHostingProvider provider,
  ) {
    final candidate = rawUrl.startsWith('https://')
        ? rawUrl
        : (rawUrl.startsWith('http://') ? rawUrl : 'https://$rawUrl');
    final uri = Uri.tryParse(candidate);
    if (uri == null ||
        !uri.isAbsolute ||
        uri.scheme != 'https' ||
        uri.host.isEmpty) {
      throw AtelierHostingDeployException(
        provider: provider,
        message: 'Hosting provider returned an invalid deployment URL.',
      );
    }
    return uri.toString();
  }

  String _sanitizeProviderError(String message, String secretToken) {
    if (secretToken.isEmpty) return message;
    return message.replaceAll(secretToken, '[REDACTED]');
  }
}

final atelierHostingDeployServiceProvider =
    Provider<AtelierHostingDeployService>((ref) {
      return const AtelierHostingDeployService();
    });
