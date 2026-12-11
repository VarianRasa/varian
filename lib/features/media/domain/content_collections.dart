import '../../project_files/domain/canonical_json.dart';
import '../../project_files/domain/strict_project_file_parser.dart';

/// Collection + media-connection contracts (study §7 task 10).
///
/// ## One collection contract, many sources
///
/// A [VarianCollection] describes ONE kind of content (posts, products,
/// gallery…) with an ordered field schema. Its [VarianCollectionSource]
/// says where entries come from: bundled local files, a REST endpoint,
/// an RSS/Atom feed, or a hosted CMS. The entry contract
/// ([VarianCollectionEntry]) is identical for every source, so the
/// canvas and export layers never branch on provenance.
///
/// ## Secrets by reference ONLY
///
/// A connection references credentials; it never contains them. Every
/// credential a source or media connection needs is a
/// [VarianSecretRef] — `{provider}` + `{name}` — resolved at runtime by
/// the hosting environment (CI secret, OS keychain, Supabase vault).
/// Serializing a definition runs the shared secret-motif scan so a
/// credential VALUE smuggled into metadata is refused by name instead
/// of being persisted into a tracked file.
///
/// ## Draft-write semantics
///
/// Writes to hosted sources are drafts by contract:
/// [VarianCollectionWrite.draft] is the only write mode. Publishing
/// stays an explicit, separate act (the publishing destinations
/// surface), mirroring Stacki's "CMS writes land as drafts".

final RegExp _slugPattern = RegExp(r'^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$');
final RegExp _fieldNamePattern = RegExp(r'^[A-Za-z][A-Za-z0-9_]{0,63}$');

/// Maximum fields per collection schema.
const int varianCollectionMaxFields = 64;

/// Maximum entries materialized from one source read (bounded reads:
/// a hostile endpoint cannot flood the client).
const int varianCollectionMaxEntries = 10000;

/// Reference to a credential held OUTSIDE the project files.
///
/// [provider] names the resolver ('env', 'keychain', 'supabase-vault',
/// 'ci'), [name] is the opaque handle the resolver knows. Neither part
/// may look like a credential value itself; validation enforces the
/// shape.
class VarianSecretRef {
  final String provider;
  final String name;

  const VarianSecretRef({required this.provider, required this.name});

  static const List<String> knownProviders = [
    'env',
    'keychain',
    'supabase-vault',
    'ci',
  ];

  List<String> validate() {
    final errors = <String>[];
    if (!knownProviders.contains(provider)) {
      errors.add('Secret ref provider is not known: $provider');
    }
    if (!_slugPattern.hasMatch(name)) {
      errors.add('Secret ref name is invalid.');
    }
    // A ref NAME is a handle, never a value. The shared motif scan
    // matches substrings, which would also hit legitimate handles
    // ('cms-token' names the SLOT, not its content). The refusal
    // therefore targets only the value-shaped pattern: a motif glued
    // directly (no separator in the RAW name) to alphanumeric payload
    // — 'tokenabc12345' — while separator-delimited handles
    // ('cms-token', 'r2-secret') pass.
    final lowered = name.toLowerCase();
    const motifs = ['token', 'secret', 'password', 'apikey', 'credential'];
    final glued = motifs.any((motif) {
      var from = 0;
      while (true) {
        final at = lowered.indexOf(motif, from);
        if (at < 0) return false;
        final after = at + motif.length;
        final nextIsAlnum =
            after < lowered.length &&
            RegExp(r'[a-z0-9]').hasMatch(lowered[after]);
        final prevIsAlnum =
            at > 0 && RegExp(r'[a-z0-9]').hasMatch(lowered[at - 1]);
        if (nextIsAlnum || prevIsAlnum) return true;
        from = at + 1;
      }
    });
    if (glued) {
      errors.add('Secret ref name must not embed a credential value.');
    }
    return errors;
  }

  Map<String, dynamic> toJson() => {'provider': provider, 'name': name};

  factory VarianSecretRef.fromJson(Map<String, dynamic> json) =>
      VarianSecretRef(
        provider: json['provider']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
      );

  @override
  bool operator ==(Object other) =>
      other is VarianSecretRef &&
      other.provider == provider &&
      other.name == name;

  @override
  int get hashCode => Object.hash(provider, name);
}

/// Where collection entries come from.
enum VarianCollectionSourceKind { local, rest, feed, hosted }

extension VarianCollectionSourceKindName on VarianCollectionSourceKind {
  String get wireName => switch (this) {
    VarianCollectionSourceKind.local => 'local',
    VarianCollectionSourceKind.rest => 'rest',
    VarianCollectionSourceKind.feed => 'feed',
    VarianCollectionSourceKind.hosted => 'hosted',
  };

  static VarianCollectionSourceKind? fromWireName(String? value) =>
      switch (value) {
        'local' => VarianCollectionSourceKind.local,
        'rest' => VarianCollectionSourceKind.rest,
        'feed' => VarianCollectionSourceKind.feed,
        'hosted' => VarianCollectionSourceKind.hosted,
        _ => null,
      };
}

/// One entry field in a collection schema.
class VarianCollectionField {
  static const List<String> knownTypes = [
    'string',
    'richText',
    'number',
    'boolean',
    'date',
    'image',
    'reference',
  ];

  final String name;
  final String type;
  final bool required;

  const VarianCollectionField({
    required this.name,
    required this.type,
    this.required = false,
  });

  List<String> validate() {
    final errors = <String>[];
    if (!_fieldNamePattern.hasMatch(name)) {
      errors.add('Collection field name is invalid: $name');
    }
    if (!knownTypes.contains(type)) {
      errors.add('Collection field type is not known: $type');
    }
    return errors;
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'type': type,
    'required': required,
  };

  factory VarianCollectionField.fromJson(Map<String, dynamic> json) =>
      VarianCollectionField(
        name: json['name']?.toString() ?? '',
        type: json['type']?.toString() ?? '',
        required: json['required'] == true,
      );
}

/// Source description for a collection. [endpoint] is required for
/// rest/feed/hosted and must be absolute https (loopback http allowed
/// for local dev); [credential] is a REFERENCE, never a value.
class VarianCollectionSource {
  final VarianCollectionSourceKind kind;
  final String? endpoint;
  final VarianSecretRef? credential;

  const VarianCollectionSource({
    required this.kind,
    this.endpoint,
    this.credential,
  });

  bool get needsEndpoint => kind != VarianCollectionSourceKind.local;

  List<String> validate() {
    final errors = <String>[];
    if (needsEndpoint) {
      final value = endpoint?.trim() ?? '';
      if (value.isEmpty) {
        errors.add('Collection source endpoint is required.');
      } else {
        final uri = Uri.tryParse(value);
        final loopback = uri?.host == '127.0.0.1' || uri?.host == 'localhost';
        if (uri == null ||
            !(uri.isAbsolute) ||
            (uri.scheme != 'https' && !(uri.scheme == 'http' && loopback))) {
          errors.add(
            'Collection source endpoint must be absolute https '
            '(loopback http allowed).',
          );
        }
      }
    }
    errors.addAll(credential?.validate() ?? const []);
    return errors;
  }

  Map<String, dynamic> toJson() => {
    'kind': kind.wireName,
    if (endpoint != null) 'endpoint': endpoint,
    if (credential != null) 'credential': credential!.toJson(),
  };

  factory VarianCollectionSource.fromJson(Map<String, dynamic> json) {
    final credentialJson = json['credential'];
    return VarianCollectionSource(
      kind:
          VarianCollectionSourceKindName.fromWireName(
            json['kind']?.toString(),
          ) ??
          VarianCollectionSourceKind.local,
      endpoint: json['endpoint']?.toString(),
      credential: credentialJson is Map
          ? VarianSecretRef.fromJson(
              credentialJson.map((k, v) => MapEntry(k.toString(), v)),
            )
          : null,
    );
  }
}

/// Write mode for hosted sources. Draft-only by contract (see the
/// file header): there is deliberately no `publish` variant here.
enum VarianCollectionWrite { draft }

extension VarianCollectionWriteName on VarianCollectionWrite {
  String get wireName => 'draft';
}

/// A content collection: schema + source. [write] applies when hosted
/// writes are enabled; local sources are read-only by nature.
class VarianCollection {
  final String slug;
  final String title;
  final List<VarianCollectionField> fields;
  final VarianCollectionSource source;
  final VarianCollectionWrite write;
  final Map<String, dynamic> metadata;

  const VarianCollection({
    required this.slug,
    required this.title,
    required this.fields,
    required this.source,
    this.write = VarianCollectionWrite.draft,
    this.metadata = const {},
  });

  List<String> validate() {
    final errors = <String>[];
    if (!_slugPattern.hasMatch(slug)) {
      errors.add('Collection slug is invalid.');
    }
    if (title.trim().isEmpty || title.length > 200) {
      errors.add('Collection title must be 1-200 characters.');
    }
    if (fields.isEmpty) {
      errors.add('Collection needs at least one field.');
    }
    if (fields.length > varianCollectionMaxFields) {
      errors.add('Collection exceeds $varianCollectionMaxFields fields.');
    }
    final names = <String>{};
    for (final field in fields) {
      errors.addAll(field.validate());
      if (!names.add(field.name)) {
        errors.add('Collection field names must be unique: ${field.name}');
      }
    }
    errors.addAll(source.validate());
    // Secrets-by-reference: metadata must not smuggle credential values.
    final motif = _secretMotifPath(metadata, 'metadata');
    if (motif != null) {
      errors.add('Secret-shaped key refused: $motif');
    }
    return errors;
  }

  Map<String, dynamic> toJson() => {
    'slug': slug,
    'title': title,
    'fields': [for (final field in fields) field.toJson()],
    'source': source.toJson(),
    'write': write.wireName,
    'metadata': metadata,
  };

  factory VarianCollection.fromJson(Map<String, dynamic> json) {
    final sourceJson = json['source'];
    final fieldsJson = json['fields'];
    final metadataJson = json['metadata'];
    return VarianCollection(
      slug: json['slug']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      fields: [
        if (fieldsJson is List)
          for (final field in fieldsJson)
            if (field is Map)
              VarianCollectionField.fromJson(
                field.map((k, v) => MapEntry(k.toString(), v)),
              ),
      ],
      source: sourceJson is Map
          ? VarianCollectionSource.fromJson(
              sourceJson.map((k, v) => MapEntry(k.toString(), v)),
            )
          : const VarianCollectionSource(
              kind: VarianCollectionSourceKind.local,
            ),
      metadata: metadataJson is Map
          ? metadataJson.map((k, v) => MapEntry(k.toString(), v))
          : const {},
    );
  }
}

String? _secretMotifPath(Object? value, String path, {int depth = 0}) {
  if (depth > canonicalMaxDepth) return path;
  if (value is Map) {
    for (final entry in value.entries) {
      final key = entry.key.toString();
      if (projectFileKeyHasSecretMotif(key)) return '$path.$key';
      final nested = _secretMotifPath(
        entry.value,
        '$path.$key',
        depth: depth + 1,
      );
      if (nested != null) return nested;
    }
  } else if (value is List) {
    for (var i = 0; i < value.length; i++) {
      final nested = _secretMotifPath(value[i], '$path[$i]', depth: depth + 1);
      if (nested != null) return nested;
    }
  }
  return null;
}

/// One entry: the SAME shape regardless of source kind.
class VarianCollectionEntry {
  final String id;
  final Map<String, dynamic> values;
  final bool draft;

  const VarianCollectionEntry({
    required this.id,
    required this.values,
    this.draft = false,
  });

  Map<String, dynamic> toJson() => {'id': id, 'values': values, 'draft': draft};

  factory VarianCollectionEntry.fromJson(Map<String, dynamic> json) {
    final valuesJson = json['values'];
    return VarianCollectionEntry(
      id: json['id']?.toString() ?? '',
      values: valuesJson is Map
          ? valuesJson.map((k, v) => MapEntry(k.toString(), v))
          : const {},
      draft: json['draft'] == true,
    );
  }
}

/// Validates [entry] against [collection]'s schema: every required
/// field present and non-null, no keys outside the schema. Returns
/// named errors (empty = valid).
List<String> validateCollectionEntry(
  VarianCollection collection,
  VarianCollectionEntry entry,
) {
  final errors = <String>[];
  if (entry.id.trim().isEmpty) {
    errors.add('Entry id is required.');
  }
  final known = {for (final field in collection.fields) field.name};
  for (final key in entry.values.keys) {
    if (!known.contains(key)) {
      errors.add('Entry field is not in the collection schema: $key');
    }
  }
  for (final field in collection.fields) {
    if (field.required && entry.values[field.name] == null) {
      errors.add('Entry is missing required field: ${field.name}');
    }
  }
  return errors;
}

/// Bounded read result: a source read never materializes more than
/// [varianCollectionMaxEntries]; [truncated] is data, not an error —
/// the caller surfaces "showing first N of M".
class VarianCollectionRead {
  final List<VarianCollectionEntry> entries;
  final bool truncated;
  final int totalAvailable;

  const VarianCollectionRead({
    required this.entries,
    required this.truncated,
    required this.totalAvailable,
  });

  factory VarianCollectionRead.bounded(
    Iterable<VarianCollectionEntry> all, {
    int limit = varianCollectionMaxEntries,
  }) {
    final materialized = all.toList();
    final capped = materialized.length > limit
        ? materialized.sublist(0, limit)
        : materialized;
    return VarianCollectionRead(
      entries: capped,
      truncated: materialized.length > limit,
      totalAvailable: materialized.length,
    );
  }
}

// ---------------------------------------------------------------------------
// Media connections
// ---------------------------------------------------------------------------

/// Media hosting kinds (Stacki: R2 / Bunny / S3; Varian adds Supabase
/// Storage, its native asset library).
enum VarianMediaConnectionKind { r2, bunny, s3, supabaseStorage }

extension VarianMediaConnectionKindName on VarianMediaConnectionKind {
  String get wireName => switch (this) {
    VarianMediaConnectionKind.r2 => 'r2',
    VarianMediaConnectionKind.bunny => 'bunny',
    VarianMediaConnectionKind.s3 => 's3',
    VarianMediaConnectionKind.supabaseStorage => 'supabase-storage',
  };

  static VarianMediaConnectionKind? fromWireName(String? value) =>
      switch (value) {
        'r2' => VarianMediaConnectionKind.r2,
        'bunny' => VarianMediaConnectionKind.bunny,
        's3' => VarianMediaConnectionKind.s3,
        'supabase-storage' => VarianMediaConnectionKind.supabaseStorage,
        _ => null,
      };
}

/// One media-hosting connection. Same secrets-by-reference rule: the
/// [accessKey] and [secretKey] slots hold REFERENCES (or null when the
/// provider uses ambient credentials); a raw key value fails the
/// secret-motif name check or the ref-shape validation.
class VarianMediaConnection {
  final String slug;
  final VarianMediaConnectionKind kind;

  /// Public base URL assets are served from (stored in project files
  /// as asset URLs). Must be absolute https (loopback http allowed).
  final String publicBaseUrl;
  final VarianSecretRef? accessKey;
  final VarianSecretRef? secretKey;
  final Map<String, dynamic> metadata;

  const VarianMediaConnection({
    required this.slug,
    required this.kind,
    required this.publicBaseUrl,
    this.accessKey,
    this.secretKey,
    this.metadata = const {},
  });

  List<String> validate() {
    final errors = <String>[];
    if (!_slugPattern.hasMatch(slug)) {
      errors.add('Media connection slug is invalid.');
    }
    final uri = Uri.tryParse(publicBaseUrl.trim());
    final loopback = uri?.host == '127.0.0.1' || uri?.host == 'localhost';
    if (uri == null ||
        !uri.isAbsolute ||
        (uri.scheme != 'https' && !(uri.scheme == 'http' && loopback))) {
      errors.add(
        'Media connection public base URL must be absolute https '
        '(loopback http allowed).',
      );
    }
    errors.addAll(accessKey?.validate() ?? const []);
    errors.addAll(secretKey?.validate() ?? const []);
    final motif = _secretMotifPath(metadata, 'metadata');
    if (motif != null) {
      errors.add('Secret-shaped key refused: $motif');
    }
    return errors;
  }

  Map<String, dynamic> toJson() => {
    'slug': slug,
    'kind': kind.wireName,
    'publicBaseUrl': publicBaseUrl,
    if (accessKey != null) 'accessKey': accessKey!.toJson(),
    if (secretKey != null) 'secretKey': secretKey!.toJson(),
    'metadata': metadata,
  };

  factory VarianMediaConnection.fromJson(Map<String, dynamic> json) {
    final metadataJson = json['metadata'];
    VarianSecretRef? decodeRef(Object? raw) => raw is Map
        ? VarianSecretRef.fromJson(raw.map((k, v) => MapEntry(k.toString(), v)))
        : null;
    return VarianMediaConnection(
      slug: json['slug']?.toString() ?? '',
      kind:
          VarianMediaConnectionKindName.fromWireName(
            json['kind']?.toString(),
          ) ??
          VarianMediaConnectionKind.r2,
      publicBaseUrl: json['publicBaseUrl']?.toString() ?? '',
      accessKey: decodeRef(json['accessKey']),
      secretKey: decodeRef(json['secretKey']),
      metadata: metadataJson is Map
          ? metadataJson.map((k, v) => MapEntry(k.toString(), v))
          : const {},
    );
  }
}
