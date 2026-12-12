/// Signed update manifest & hot-data asset update models.
library;

class UpdateSignature {
  const UpdateSignature({
    required this.alg,
    required this.key,
    required this.sig,
    required this.hash,
  });

  final String alg;
  final String key;
  final String sig;
  final String hash;

  static UpdateSignature? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final alg = (raw['alg'] ?? '').toString();
    final key = (raw['key'] ?? '').toString();
    final sig = (raw['sig'] ?? '').toString();
    final hash = (raw['hash'] ?? '').toString();
    if (alg.isEmpty || key.isEmpty || sig.isEmpty) return null;
    return UpdateSignature(alg: alg, key: key, sig: sig, hash: hash);
  }
}

class SignedUpdateManifest {
  const SignedUpdateManifest({
    required this.version,
    this.hash = '',
    this.parts = 0,
    this.total = 0,
    this.size = 0,
    this.date = '',
    this.releaseUrl = '',
    this.notes = '',
    this.hotAssetsUrl = '',
    this.hotAssetsVersion = '',
    this.rawJson = const <String, dynamic>{},
    this.signature,
  });

  final String version;
  final String hash;
  final int parts;
  final int total;
  final int size;
  final String date;
  final String releaseUrl;
  final String notes;
  final String hotAssetsUrl;
  final String hotAssetsVersion;
  final Map<String, dynamic> rawJson;
  final UpdateSignature? signature;

  /// Canonical payload string matching yitie's `sign.js` `signaturePayload(mf)`.
  String canonicalSignaturePayload() {
    final shell = rawJson['shell'] is Map ? rawJson['shell'] as Map<dynamic, dynamic> : null;
    final core = rawJson['core'] is Map ? rawJson['core'] as Map<dynamic, dynamic> : null;
    final shellLine = shell != null
        ? 'shell:${shell['version'] ?? ''}:${shell['hash'] ?? ''}:${shell['parts'] ?? ''}'
        : 'shell:none';
    final coreLine = core != null
        ? 'core:${core['version'] ?? ''}:${core['hash'] ?? ''}:${core['size'] ?? ''}:${core['parts'] ?? ''}'
        : 'core:none';
    String joinList(dynamic v) =>
        v is List ? v.map((e) => e.toString()).join(',') : '';

    return <String>[
      'classtool-update-v1',
      version,
      hash,
      rawJson.containsKey('parts') ? '${rawJson['parts'] ?? ''}' : '',
      rawJson.containsKey('total') ? '${rawJson['total'] ?? ''}' : '',
      rawJson.containsKey('size') ? '${rawJson['size'] ?? ''}' : '',
      shellLine,
      coreLine,
      'pageNames:${joinList(rawJson['pageNames'])}',
      'shellNames:${joinList(rawJson['shellNames'])}',
      'coreNames:${joinList(rawJson['coreNames'])}',
    ].join('\n');
  }

  factory SignedUpdateManifest.fromJson(Map<String, dynamic> json) {
    return SignedUpdateManifest(
      version: (json['version'] ?? '').toString(),
      hash: (json['hash'] ?? '').toString(),
      parts: (json['parts'] as num?)?.toInt() ?? 0,
      total: (json['total'] as num?)?.toInt() ?? 0,
      size: (json['size'] as num?)?.toInt() ?? 0,
      date: (json['date'] ?? '').toString(),
      releaseUrl: (json['releaseUrl'] ?? '').toString(),
      notes: (json['notes'] ?? '').toString(),
      hotAssetsUrl: (json['hotAssetsUrl'] ?? '').toString(),
      hotAssetsVersion: (json['hotAssetsVersion'] ?? '').toString(),
      rawJson: json,
      signature: UpdateSignature.fromJson(json['signature']),
    );
  }
}

class UpdateCheckResult {
  const UpdateCheckResult({
    required this.hasUpdate,
    required this.signatureVerified,
    required this.currentVersion,
    required this.latestVersion,
    required this.message,
    this.releaseUrl = '',
    this.hotAssetsUpdated = false,
  });

  final bool hasUpdate;
  final bool signatureVerified;
  final String currentVersion;
  final String latestVersion;
  final String message;
  final String releaseUrl;
  final bool hotAssetsUpdated;
}
