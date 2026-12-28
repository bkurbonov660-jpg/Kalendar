import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Authenticated encryption service protecting all local user records and backups:
/// - Database records: AES-256-GCM with random 96-bit nonce per write and AAD binding (`ENC2:`).
///   Legacy `ENC1:` records remain readable during migration when `allowLegacyV1` is true.
/// - Record lookup keys: HMAC-SHA256 using the device master key (hides dates/names).
/// - Master key: 256-bit CSPRNG key stored in Android Keystore / iOS Keychain
///   via [FlutterSecureStorage] (`resetOnError: false`, `migrateWithBackup: true`).
/// - Backups: AES-256-GCM with PBKDF2-HMAC-SHA256 (120,000 iterations) in a background isolate
///   and authenticated envelope metadata (AAD in `v: 2`; backward-compatible with `v: 1`).
class EncryptionService {
  EncryptionService({
    FlutterSecureStorage? secureStorage,
    List<int>? inMemoryKeyBytes,
  }) : _secureStorage = secureStorage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(
                resetOnError: false,
                migrateWithBackup: true,
              ),
              iOptions: IOSOptions(
                accessibility: KeychainAccessibility.first_unlock_this_device,
              ),
            ),
       _inMemoryKeyBytes = inMemoryKeyBytes?.toList(growable: false);

  static const _masterKeyStorageKey = 'ritm_master_key_v1';
  static const _legacyRecordPrefix = 'ENC1:';
  static const _recordPrefix = 'ENC2:';
  static const _backupFormat = 'ritm-backup-enc';
  static const _backupIterations = 120000;
  static const _minAllowedIterations = 10000;
  static const _maxAllowedIterations = 600000;
  static const _maxBackupBytes = 20 * 1024 * 1024;
  static const _backupTimeout = Duration(seconds: 30);

  final FlutterSecureStorage _secureStorage;
  final List<int>? _inMemoryKeyBytes;
  final AesGcm _aesGcm = AesGcm.with256bits();
  final Hmac _hmac = Hmac.sha256();
  final Random _csprng = Random.secure();

  SecretKey? _masterKey;
  Future<void>? _keyOpFuture;
  bool _initAllowsKeyGen = false;
  bool _lastKeyWasGenerated = false;

  Future<void> initialize({bool refuseKeyRegenIfMissing = false}) async {
    while (_keyOpFuture != null) {
      final inFlight = _keyOpFuture!;
      if (refuseKeyRegenIfMissing && _initAllowsKeyGen) {
        throw StateError(
          'Нельзя подтвердить наличие мастер-ключа, пока выполняется его инициализация.',
        );
      }
      await inFlight;
    }

    if (_masterKey != null) {
      if (refuseKeyRegenIfMissing && _lastKeyWasGenerated) {
        throw StateError(
          'В базе уже есть зашифрованные данные, но мастер-ключ отсутствует в защищённом хранилище.',
        );
      }
      return;
    }

    _initAllowsKeyGen = !refuseKeyRegenIfMissing;
    late final Future<void> op;
    op = _doInitialize(
      refuseKeyRegenIfMissing: refuseKeyRegenIfMissing,
    ).whenComplete(() {
      if (identical(_keyOpFuture, op)) {
        _keyOpFuture = null;
        _initAllowsKeyGen = false;
      }
    });
    _keyOpFuture = op;
    await op;
  }

  Future<void> _doInitialize({required bool refuseKeyRegenIfMissing}) async {
    if (_inMemoryKeyBytes != null) {
      if (_inMemoryKeyBytes.length != 32) {
        throw ArgumentError('Master key must be exactly 32 bytes (256 bits).');
      }
      _lastKeyWasGenerated = false;
      _masterKey = SecretKey(_inMemoryKeyBytes);
      return;
    }

    final existing = await _secureStorage.read(key: _masterKeyStorageKey);
    if (existing != null) {
      if (existing.isEmpty) {
        throw const FormatException(
          'Ключ шифрования пуст или повреждён. Восстановите данные из резервной копии.',
        );
      }
      final List<int> decoded;
      try {
        decoded = base64Decode(existing);
      } catch (_) {
        throw const FormatException(
          'Ключ шифрования в хранилище повреждён. Восстановите данные из резервной копии.',
        );
      }
      if (decoded.length != 32) {
        throw const FormatException(
          'Некорректная длина ключа шифрования в хранилище.',
        );
      }
      _lastKeyWasGenerated = false;
      _masterKey = SecretKey(decoded);
      return;
    }

    if (refuseKeyRegenIfMissing) {
      throw StateError(
        'В базе уже есть зашифрованные данные, но мастер-ключ отсутствует в защищённом хранилище.',
      );
    }

    final generated = Uint8List(32);
    for (var i = 0; i < generated.length; i++) {
      generated[i] = _csprng.nextInt(256);
    }
    await _secureStorage.write(
      key: _masterKeyStorageKey,
      value: base64Encode(generated),
    );
    _lastKeyWasGenerated = true;
    _masterKey = SecretKey(generated);
  }

  /// Replaces the persisted master key with a freshly generated 256-bit key.
  /// Should only be called after all encrypted database records have been wiped.
  /// Keeps an injected in-memory test key untouched.
  Future<void> rotateMasterKey() async {
    while (_keyOpFuture != null) {
      try {
        await _keyOpFuture;
      } catch (_) {
        // Proceed to regenerate key if caller already wiped the database.
      }
    }

    late final Future<void> op;
    op = _doRotateMasterKey().whenComplete(() {
      if (identical(_keyOpFuture, op)) {
        _keyOpFuture = null;
      }
    });
    _keyOpFuture = op;
    await op;
  }

  Future<void> _doRotateMasterKey() async {
    if (_inMemoryKeyBytes != null) {
      if (_masterKey == null) {
        await _doInitialize(refuseKeyRegenIfMissing: false);
      }
      return;
    }

    final generated = Uint8List(32);
    for (var i = 0; i < generated.length; i++) {
      generated[i] = _csprng.nextInt(256);
    }
    await _secureStorage.write(
      key: _masterKeyStorageKey,
      value: base64Encode(generated),
    );
    _lastKeyWasGenerated = false;
    _masterKey = SecretKey(generated);
  }

  /// Derives a deterministic opaque storage key so SQLite primary keys do not
  /// expose shift dates or setting names in plaintext.
  Future<String> opaqueKey(String bucket, String logicalId) async {
    await initialize();
    final mac = await _hmac.calculateMac(
      utf8.encode('$bucket:$logicalId'),
      secretKey: _masterKey!,
    );
    return mac.bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  /// Encrypts a JSON map using AES-256-GCM with a fresh random nonce and optional AAD.
  Future<String> encryptJson(
    Map<String, dynamic> map, {
    String? aad,
  }) async {
    await initialize();
    final plainBytes = utf8.encode(jsonEncode(map));
    final nonce = Uint8List(12);
    for (var i = 0; i < nonce.length; i++) {
      nonce[i] = _csprng.nextInt(256);
    }
    final box = await _aesGcm.encrypt(
      plainBytes,
      secretKey: _masterKey!,
      nonce: nonce,
      aad: aad == null ? const <int>[] : utf8.encode(aad),
    );
    final combined = BytesBuilder(copy: false)
      ..add(box.nonce)
      ..add(box.cipherText)
      ..add(box.mac.bytes);
    final prefix = aad == null ? _legacyRecordPrefix : _recordPrefix;
    return '$prefix${base64Encode(combined.toBytes())}';
  }

  /// Authenticates and decrypts an `ENC2:` (with AAD) or, when [allowLegacyV1]
  /// is true, a legacy `ENC1:` payload.
  Future<Map<String, dynamic>> decryptJson(
    String payload, {
    String? aad,
    bool allowLegacyV1 = true,
  }) async {
    await initialize();
    final bool isV2 = payload.startsWith(_recordPrefix);
    final bool isV1 = payload.startsWith(_legacyRecordPrefix);
    if (!isV2 && !isV1) {
      throw const FormatException('Запись не зашифрована.');
    }
    if (isV1 && !allowLegacyV1) {
      throw const FormatException(
        'Устаревший формат записи ENC1 запрещён после миграции.',
      );
    }
    final prefixLen = isV2 ? _recordPrefix.length : _legacyRecordPrefix.length;
    final raw = base64Decode(payload.substring(prefixLen));
    if (raw.length < 12 + 16) {
      throw const FormatException('Повреждённые зашифрованные данные.');
    }
    final nonce = raw.sublist(0, 12);
    final macBytes = raw.sublist(raw.length - 16);
    final cipherText = raw.sublist(12, raw.length - 16);
    final box = SecretBox(cipherText, nonce: nonce, mac: Mac(macBytes));
    final plainBytes = await _aesGcm.decrypt(
      box,
      secretKey: _masterKey!,
      aad: (isV2 && aad != null) ? utf8.encode(aad) : const <int>[],
    );
    final decoded = jsonDecode(utf8.decode(plainBytes));
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Некорректный формат расшифрованной записи.');
    }
    return decoded;
  }

  /// Encrypts a full backup JSON string with a user-supplied password (PBKDF2 runs in isolate on native).
  Future<String> encryptBackup(String plainJson, String password) async {
    if (password.trim().isEmpty) {
      throw const FormatException('Пароль не может состоять только из пробелов.');
    }
    if (password.length < 6) {
      throw const FormatException('Пароль должен содержать минимум 6 символов.');
    }
    final salt = Uint8List(16);
    final nonce = Uint8List(12);
    for (var i = 0; i < salt.length; i++) {
      salt[i] = _csprng.nextInt(256);
    }
    for (var i = 0; i < nonce.length; i++) {
      nonce[i] = _csprng.nextInt(256);
    }
    final saltB64 = base64Encode(salt);
    const version = 2;
    const kdf = 'pbkdf2-hmac-sha256';
    const iter = _backupIterations;
    final aadBytes = utf8.encode('$_backupFormat|$version|$kdf|$iter|$saltB64');

    Future<({String nonce, String ciphertext, String mac})> work() =>
        _encryptBackupWork(
          plainJson: plainJson,
          password: password,
          salt: salt,
          nonce: nonce,
          aadBytes: aadBytes,
          iter: iter,
        );

    try {
      final result = await (kIsWeb ? work() : Isolate.run(work)).timeout(
        _backupTimeout,
      );
      return jsonEncode({
        'format': _backupFormat,
        'v': version,
        'kdf': kdf,
        'iter': iter,
        'salt': saltB64,
        'nonce': result.nonce,
        'ciphertext': result.ciphertext,
        'mac': result.mac,
      });
    } on TimeoutException {
      throw const FormatException('Превышено время шифрования резервной копии.');
    }
  }

  static Future<({String nonce, String ciphertext, String mac})>
      _encryptBackupWork({
    required String plainJson,
    required String password,
    required Uint8List salt,
    required Uint8List nonce,
    required List<int> aadBytes,
    required int iter,
  }) async {
    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: iter,
      bits: 256,
    );
    final derivedKey = await pbkdf2.deriveKeyFromPassword(
      password: password,
      nonce: salt,
    );
    final aesGcm = AesGcm.with256bits();
    final box = await aesGcm.encrypt(
      utf8.encode(plainJson),
      secretKey: derivedKey,
      nonce: nonce,
      aad: aadBytes,
    );
    return (
      nonce: base64Encode(box.nonce),
      ciphertext: base64Encode(box.cipherText),
      mac: base64Encode(box.mac.bytes),
    );
  }

  /// Checks whether [rawBackup] is an encrypted backup envelope.
  bool isEncryptedBackup(String rawBackup) {
    if (rawBackup.isEmpty || rawBackup.length > _maxBackupBytes) {
      return false;
    }
    try {
      if (utf8.encode(rawBackup).length > _maxBackupBytes) {
        return false;
      }
      final decoded = jsonDecode(rawBackup);
      return decoded is Map<String, dynamic> &&
          decoded['format'] == _backupFormat;
    } catch (_) {
      return false;
    }
  }

  /// Decrypts an encrypted backup envelope (`v: 1` or `v: 2`) using [password].
  /// Returns raw JSON unchanged only for legacy unencrypted backups when
  /// [allowPlaintext] is true (and no password was supplied).
  Future<String> decryptBackup(
    String rawBackup, {
    String? password,
    bool allowPlaintext = true,
  }) async {
    if (rawBackup.isEmpty) {
      throw const FormatException('Файл резервной копии пуст.');
    }
    if (rawBackup.length > _maxBackupBytes) {
      throw const FormatException(
        'Файл резервной копии слишком большой (максимум 20 МБ).',
      );
    }

    Future<String> work() => _decryptBackupWork(
      rawBackup: rawBackup,
      password: password,
      allowPlaintext: allowPlaintext,
    );

    try {
      return await (kIsWeb ? work() : Isolate.run(work)).timeout(
        _backupTimeout,
      );
    } on TimeoutException {
      throw const FormatException('Превышено время расшифровки резервной копии.');
    } on SecretBoxAuthenticationError {
      throw const FormatException('Неверный пароль или файл повреждён.');
    }
  }

  static Future<String> _decryptBackupWork({
    required String rawBackup,
    required String? password,
    required bool allowPlaintext,
  }) async {
    if (utf8.encode(rawBackup).length > _maxBackupBytes) {
      throw const FormatException(
        'Файл резервной копии слишком большой (максимум 20 МБ).',
      );
    }
    final decoded = jsonDecode(rawBackup);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Неверный формат резервной копии.');
    }
    if (decoded['format'] != _backupFormat) {
      if (!allowPlaintext || (password != null && password.isNotEmpty)) {
        throw const FormatException(
          'Файл не является зашифрованной резервной копией Ritm.',
        );
      }
      return rawBackup;
    }
    if (password == null || password.isEmpty) {
      throw const FormatException('Введите пароль для расшифровки копии.');
    }

    final versionRaw = decoded['v'];
    if (versionRaw is! int || (versionRaw != 1 && versionRaw != 2)) {
      throw const FormatException('Неподдерживаемая версия зашифрованной копии.');
    }
    final kdfRaw = decoded['kdf'];
    if (kdfRaw is! String || kdfRaw != 'pbkdf2-hmac-sha256') {
      throw const FormatException('Неподдерживаемый алгоритм вывода ключа.');
    }
    final iterRaw = decoded['iter'];
    if (iterRaw is! int ||
        iterRaw < _minAllowedIterations ||
        iterRaw > _maxAllowedIterations) {
      throw const FormatException('Некорректные параметры защиты файла.');
    }

    Uint8List decodeStrict(
      String field, {
      int? exactLen,
      int? maxEncodedLen,
    }) {
      final raw = decoded[field];
      if (raw is! String || raw.isEmpty) {
        throw FormatException('Отсутствует поле «$field» в резервной копии.');
      }
      if (maxEncodedLen != null && raw.length > maxEncodedLen) {
        throw FormatException('Поле «$field» превышает допустимый размер.');
      }
      if (raw.length % 4 != 0) {
        throw FormatException('Некорректное кодирование поля «$field».');
      }
      final bytes = base64Decode(raw);
      if (exactLen != null && bytes.length != exactLen) {
        throw FormatException('Некорректная длина поля «$field».');
      }
      return bytes;
    }

    final salt = decodeStrict('salt', exactLen: 16, maxEncodedLen: 24);
    final nonce = decodeStrict('nonce', exactLen: 12, maxEncodedLen: 16);
    final cipherText = decodeStrict(
      'ciphertext',
      maxEncodedLen: _maxBackupBytes,
    );
    final macBytes = decodeStrict('mac', exactLen: 16, maxEncodedLen: 24);
    final saltB64 = decoded['salt'] as String;
    final aadBytes = versionRaw == 2
        ? utf8.encode('$_backupFormat|$versionRaw|$kdfRaw|$iterRaw|$saltB64')
        : const <int>[];

    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: iterRaw,
      bits: 256,
    );
    final derivedKey = await pbkdf2.deriveKeyFromPassword(
      password: password,
      nonce: salt,
    );
    final aesGcm = AesGcm.with256bits();
    final box = SecretBox(cipherText, nonce: nonce, mac: Mac(macBytes));
    final plainBytes = await aesGcm.decrypt(
      box,
      secretKey: derivedKey,
      aad: aadBytes,
    );
    return utf8.decode(plainBytes);
  }

  /// Generates a fresh random 256-bit key (useful in unit tests).
  static List<int> generateTestKey() {
    final r = Random.secure();
    return List<int>.generate(32, (_) => r.nextInt(256));
  }
}
