import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:pointycastle/export.dart'
    show
        AEADParameters,
        AESEngine,
        Argon2BytesGenerator,
        Argon2Parameters,
        GCMBlockCipher,
        InvalidCipherTextException,
        KeyParameter;

/// A versioned, password-encrypted backup container (`.syjbackup`).
///
/// Layout on disk (big endian):
///
/// ```text
/// magic            9 bytes   "SYJBACKUP"
/// format version   1 byte    0x01
/// header length    4 bytes
/// header           N bytes   UTF-8 JSON, authenticated but not secret
/// payload length   4 bytes
/// payload          M bytes   AES-256-GCM ciphertext || 16 byte tag
/// ```
///
/// Everything an attacker could profit from — record counts, body text, file
/// names, the couple space id, attachment bytes — lives inside the encrypted
/// payload. The cleartext header only carries the KDF/cipher parameters that a
/// decryptor needs *before* it can use the password, and the whole header is
/// passed to AES-GCM as additional authenticated data, so tampering with the
/// parameters fails authentication instead of silently weakening the file.

const String kSecureBackupMagic = 'SYJBACKUP';
const int kSecureBackupFormatVersion = 1;
const String kSecureBackupExtension = '.syjbackup';

/// Inner payload schema version, independent from the container version.
const int kSecureBackupPayloadVersion = 1;

const int _kSaltBytes = 16;
const int _kNonceBytes = 12;
const int _kTagBits = 128;
const int _kKeyBytes = 32;
const int _kMaxHeaderBytes = 64 * 1024;

/// Argon2id parameters used for new backups (OWASP 2024 baseline for 19 MiB).
///
/// 19 MiB / 2 passes / 1 lane is the smallest published Argon2id profile that
/// still costs an attacker real memory per guess while staying usable on a
/// mid-range phone. The parameters are stored in the header, so older backups
/// keep decrypting even if these defaults change later.
const int kDefaultArgon2MemoryKib = 19456;
const int kDefaultArgon2Iterations = 2;
const int kDefaultArgon2Parallelism = 1;

/// Password rules shown by the export UI. Deliberately about length, not about
/// symbol soup: a long passphrase is what makes Argon2id expensive to attack.
const int kMinBackupPasswordLength = 10;

enum SecureBackupError {
  emptyPassword,
  weakPassword,
  passwordMismatch,
  notABackup,
  unsupportedVersion,
  truncated,
  authenticationFailed,
  corruptPayload,
  checksumMismatch,
  missingAttachment,
}

class SecureBackupException implements Exception {
  SecureBackupException(this.error, [this.detail]);

  final SecureBackupError error;
  final String? detail;

  @override
  String toString() =>
      'SecureBackupException(${error.name}${detail == null ? '' : ': $detail'})';
}

/// Returns null when the password is acceptable, otherwise the reason.
SecureBackupError? validateBackupPassword(String password) {
  if (password.isEmpty || password.trim().isEmpty) {
    return SecureBackupError.emptyPassword;
  }
  if (password.runes.length < kMinBackupPasswordLength) {
    return SecureBackupError.weakPassword;
  }
  return null;
}

/// KDF parameters carried in the cleartext header.
class SecureBackupKdf {
  const SecureBackupKdf({
    this.name = 'argon2id',
    this.memoryKib = kDefaultArgon2MemoryKib,
    this.iterations = kDefaultArgon2Iterations,
    this.parallelism = kDefaultArgon2Parallelism,
    required this.salt,
  });

  final String name;
  final int memoryKib;
  final int iterations;
  final int parallelism;
  final Uint8List salt;

  Map<String, Object?> toJson() => {
    'name': name,
    'm': memoryKib,
    't': iterations,
    'p': parallelism,
    'salt': base64Encode(salt),
  };

  static SecureBackupKdf fromJson(Map<String, Object?> json) {
    final name = json['name'];
    if (name != 'argon2id') {
      throw SecureBackupException(
        SecureBackupError.unsupportedVersion,
        'unknown kdf $name',
      );
    }
    final salt = base64Decode('${json['salt']}');
    if (salt.length < 8) {
      throw SecureBackupException(
        SecureBackupError.corruptPayload,
        'salt too short',
      );
    }
    return SecureBackupKdf(
      memoryKib: (json['m'] as num).toInt(),
      iterations: (json['t'] as num).toInt(),
      parallelism: (json['p'] as num).toInt(),
      salt: salt,
    );
  }

  /// Cheap sanity bounds: refuse parameters that a hostile file could use to
  /// make decryption hang or allocate absurd amounts of memory.
  void assertSane() {
    if (memoryKib < 8 || memoryKib > 1024 * 1024) {
      throw SecureBackupException(
        SecureBackupError.corruptPayload,
        'argon2 memory out of range',
      );
    }
    if (iterations < 1 || iterations > 32) {
      throw SecureBackupException(
        SecureBackupError.corruptPayload,
        'argon2 iterations out of range',
      );
    }
    if (parallelism < 1 || parallelism > 16) {
      throw SecureBackupException(
        SecureBackupError.corruptPayload,
        'argon2 parallelism out of range',
      );
    }
  }
}

class SecureBackupCipher {
  const SecureBackupCipher({this.name = 'aes-256-gcm', required this.nonce});

  final String name;
  final Uint8List nonce;

  Map<String, Object?> toJson() => {
    'name': name,
    'nonce': base64Encode(nonce),
    'tagBits': _kTagBits,
  };

  static SecureBackupCipher fromJson(Map<String, Object?> json) {
    final name = json['name'];
    if (name != 'aes-256-gcm') {
      throw SecureBackupException(
        SecureBackupError.unsupportedVersion,
        'unknown cipher $name',
      );
    }
    final nonce = base64Decode('${json['nonce']}');
    if (nonce.length != _kNonceBytes) {
      throw SecureBackupException(
        SecureBackupError.corruptPayload,
        'nonce length ${nonce.length}',
      );
    }
    return SecureBackupCipher(nonce: nonce);
  }
}

/// One decrypted backup, plus the parameters it was written with.
class SecureBackupOpened {
  const SecureBackupOpened({
    required this.payload,
    required this.kdf,
    required this.cipher,
  });

  final Map<String, Object?> payload;
  final SecureBackupKdf kdf;
  final SecureBackupCipher cipher;
}

class SecureBackupCodec {
  SecureBackupCodec({Random? random, this.kdfFactory})
    : _random = random ?? Random.secure();

  final Random _random;

  /// Test hook: overrides the KDF cost parameters for fast round trips.
  final SecureBackupKdf? Function()? kdfFactory;

  Uint8List _randomBytes(int length) {
    final out = Uint8List(length);
    for (var i = 0; i < length; i++) {
      out[i] = _random.nextInt(256);
    }
    return out;
  }

  SecureBackupKdf newKdf() {
    final override = kdfFactory?.call();
    if (override != null) return override;
    return SecureBackupKdf(salt: _randomBytes(_kSaltBytes));
  }

  Uint8List deriveKey(String password, SecureBackupKdf kdf) {
    kdf.assertSane();
    final params = Argon2Parameters(
      Argon2Parameters.ARGON2_id,
      kdf.salt,
      desiredKeyLength: _kKeyBytes,
      iterations: kdf.iterations,
      memory: kdf.memoryKib,
      lanes: kdf.parallelism,
      version: Argon2Parameters.ARGON2_VERSION_13,
    );
    final generator = Argon2BytesGenerator()..init(params);
    return generator.process(Uint8List.fromList(utf8.encode(password)));
  }

  /// Encrypts [payload] and returns the complete `.syjbackup` bytes.
  Uint8List encrypt({
    required String password,
    required Map<String, Object?> payload,
  }) {
    final policyError = validateBackupPassword(password);
    if (policyError != null) {
      throw SecureBackupException(policyError);
    }

    final kdf = newKdf();
    final cipher = SecureBackupCipher(nonce: _randomBytes(_kNonceBytes));
    final header = <String, Object?>{
      'format': 'syjbackup',
      'version': kSecureBackupFormatVersion,
      'kdf': kdf.toJson(),
      'cipher': cipher.toJson(),
    };
    final headerBytes = Uint8List.fromList(utf8.encode(jsonEncode(header)));
    final aad = _aadBytes(headerBytes);

    final key = deriveKey(password, kdf);
    final gcm = GCMBlockCipher(AESEngine())
      ..init(
        true,
        AEADParameters(KeyParameter(key), _kTagBits, cipher.nonce, aad),
      );
    final plain = Uint8List.fromList(utf8.encode(jsonEncode(payload)));
    final sealed = gcm.process(plain);

    final builder = BytesBuilder(copy: false)
      ..add(utf8.encode(kSecureBackupMagic))
      ..addByte(kSecureBackupFormatVersion)
      ..add(_u32(headerBytes.length))
      ..add(headerBytes)
      ..add(_u32(sealed.length))
      ..add(sealed);
    return builder.takeBytes();
  }

  /// Parses and decrypts [bytes] with [password].
  SecureBackupOpened decrypt({
    required String password,
    required Uint8List bytes,
  }) {
    if (password.isEmpty) {
      throw SecureBackupException(SecureBackupError.emptyPassword);
    }
    final magic = utf8.encode(kSecureBackupMagic);
    if (bytes.length < magic.length + 1 + 8) {
      throw SecureBackupException(SecureBackupError.truncated);
    }
    for (var i = 0; i < magic.length; i++) {
      if (bytes[i] != magic[i]) {
        throw SecureBackupException(SecureBackupError.notABackup);
      }
    }
    final version = bytes[magic.length];
    if (version != kSecureBackupFormatVersion) {
      throw SecureBackupException(
        SecureBackupError.unsupportedVersion,
        'container $version',
      );
    }

    var offset = magic.length + 1;
    final headerLength = _readU32(bytes, offset);
    offset += 4;
    if (headerLength <= 0 || headerLength > _kMaxHeaderBytes) {
      throw SecureBackupException(
        SecureBackupError.corruptPayload,
        'header length $headerLength',
      );
    }
    if (offset + headerLength + 4 > bytes.length) {
      throw SecureBackupException(SecureBackupError.truncated);
    }
    final headerBytes = Uint8List.sublistView(
      bytes,
      offset,
      offset + headerLength,
    );
    offset += headerLength;
    final payloadLength = _readU32(bytes, offset);
    offset += 4;
    if (payloadLength <= 0 || offset + payloadLength > bytes.length) {
      throw SecureBackupException(SecureBackupError.truncated);
    }
    if (offset + payloadLength != bytes.length) {
      // Trailing bytes mean the file was concatenated or truncated mid-tag.
      throw SecureBackupException(
        SecureBackupError.truncated,
        'trailing ${bytes.length - offset - payloadLength} bytes',
      );
    }

    final Map<String, Object?> header;
    try {
      final decoded = jsonDecode(utf8.decode(headerBytes));
      if (decoded is! Map<String, Object?>) {
        throw const FormatException('header is not an object');
      }
      header = decoded;
    } on Object {
      throw SecureBackupException(SecureBackupError.corruptPayload, 'header');
    }
    if (header['format'] != 'syjbackup') {
      throw SecureBackupException(SecureBackupError.notABackup);
    }
    final kdf = SecureBackupKdf.fromJson(
      (header['kdf'] as Map).cast<String, Object?>(),
    );
    final cipher = SecureBackupCipher.fromJson(
      (header['cipher'] as Map).cast<String, Object?>(),
    );

    final key = deriveKey(password, kdf);
    final gcm = GCMBlockCipher(AESEngine())
      ..init(
        false,
        AEADParameters(
          KeyParameter(key),
          _kTagBits,
          cipher.nonce,
          _aadBytes(headerBytes),
        ),
      );
    final Uint8List plain;
    try {
      plain = gcm.process(Uint8List.sublistView(bytes, offset));
    } on InvalidCipherTextException catch (error) {
      // Wrong password and tampered ciphertext/AAD are indistinguishable by
      // design: AES-GCM authentication fails the same way for both.
      throw SecureBackupException(
        SecureBackupError.authenticationFailed,
        error.message,
      );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(plain));
    } on Object {
      throw SecureBackupException(SecureBackupError.corruptPayload, 'payload');
    }
    if (decoded is! Map<String, Object?>) {
      throw SecureBackupException(SecureBackupError.corruptPayload, 'payload');
    }
    return SecureBackupOpened(payload: decoded, kdf: kdf, cipher: cipher);
  }

  Uint8List _aadBytes(Uint8List headerBytes) {
    final builder = BytesBuilder(copy: false)
      ..add(utf8.encode(kSecureBackupMagic))
      ..addByte(kSecureBackupFormatVersion)
      ..add(_u32(headerBytes.length))
      ..add(headerBytes);
    return builder.takeBytes();
  }

  static Uint8List _u32(int value) {
    final out = Uint8List(4);
    out[0] = (value >> 24) & 0xff;
    out[1] = (value >> 16) & 0xff;
    out[2] = (value >> 8) & 0xff;
    out[3] = value & 0xff;
    return out;
  }

  static int _readU32(Uint8List bytes, int offset) =>
      (bytes[offset] << 24) |
      (bytes[offset + 1] << 16) |
      (bytes[offset + 2] << 8) |
      bytes[offset + 3];
}

/// The decrypted inner payload: the v2 export bundle, in one JSON document.
///
/// Attachments travel as base64 inside the encrypted payload so a second,
/// unencrypted container (zip or folder) is never needed.
class SecureBackupPayload {
  const SecureBackupPayload({
    required this.appVersion,
    required this.exportedAt,
    required this.spaceId,
    required this.manifest,
    required this.entries,
    required this.attachments,
    this.entriesJson,
  });

  final String appVersion;
  final DateTime exportedAt;
  final String spaceId;
  final Map<String, Object?> manifest;
  final List<Map<String, Object?>> entries;
  final List<SecureBackupAttachment> attachments;

  /// The exact `entries.json` text the manifest digest was computed over.
  /// Verifying a re-encoded copy would not be byte-identical (indentation), so
  /// the original text travels inside the encrypted payload.
  final String? entriesJson;

  Map<String, Object?> toJson() => {
    'format': 'syjbackup-inner',
    'version': kSecureBackupPayloadVersion,
    'app_version': appVersion,
    'exported_at': exportedAt.toUtc().toIso8601String(),
    'couple_space_id': spaceId,
    'manifest': manifest,
    'entries': entries,
    'attachments': [
      for (final attachment in attachments) attachment.toJson(),
    ],
    if (entriesJson != null) 'entries_json': entriesJson,
  };

  static SecureBackupPayload fromJson(Map<String, Object?> json) {
    if (json['format'] != 'syjbackup-inner') {
      throw SecureBackupException(
        SecureBackupError.corruptPayload,
        'inner format',
      );
    }
    final version = (json['version'] as num?)?.toInt();
    if (version != kSecureBackupPayloadVersion) {
      throw SecureBackupException(
        SecureBackupError.unsupportedVersion,
        'inner $version',
      );
    }
    final entries = (json['entries'] as List<Object?>? ?? const [])
        .map((entry) => (entry as Map).cast<String, Object?>())
        .toList(growable: false);
    final attachments = (json['attachments'] as List<Object?>? ?? const [])
        .map((attachment) => SecureBackupAttachment.fromJson(
          (attachment as Map).cast<String, Object?>(),
        ))
        .toList(growable: false);
    return SecureBackupPayload(
      appVersion: '${json['app_version']}',
      exportedAt:
          DateTime.tryParse('${json['exported_at']}')?.toUtc() ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      spaceId: '${json['couple_space_id']}',
      manifest: (json['manifest'] as Map?)?.cast<String, Object?>() ?? const {},
      entries: entries,
      attachments: attachments,
      entriesJson: json['entries_json'] as String?,
    );
  }

  /// Recomputes the `entries.json` digest the v2 manifest recorded and checks
  /// every attachment against its own digest.
  void verify() {
    final expected = (manifest['checksum'] as Map?)?['entries.json'];
    if (expected is String && expected.isNotEmpty) {
      final encoded = entriesJson ?? jsonEncode(entries);
      final digest = sha256.convert(utf8.encode(encoded)).toString();
      if (digest != expected) {
        throw SecureBackupException(
          SecureBackupError.checksumMismatch,
          'entries.json',
        );
      }
    }
    for (final attachment in attachments) {
      final digest = sha256.convert(attachment.bytes).toString();
      if (digest != attachment.sha256) {
        throw SecureBackupException(
          SecureBackupError.checksumMismatch,
          attachment.path,
        );
      }
    }
  }
}

class SecureBackupAttachment {
  const SecureBackupAttachment({
    required this.path,
    required this.sha256,
    required this.bytes,
  });

  final String path;
  final String sha256;
  final Uint8List bytes;

  Map<String, Object?> toJson() => {
    'path': path,
    'sha256': sha256,
    'bytes': base64Encode(bytes),
  };

  static SecureBackupAttachment fromJson(Map<String, Object?> json) {
    final encoded = json['bytes'];
    if (encoded is! String) {
      throw SecureBackupException(
        SecureBackupError.corruptPayload,
        'attachment bytes',
      );
    }
    return SecureBackupAttachment(
      path: '${json['path']}',
      sha256: '${json['sha256']}',
      bytes: base64Decode(encoded),
    );
  }
}
