import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Authenticated encryption service protecting all local user records and backups:
/// - Database records: AES-256-GCM with random 96-bit nonce per write.
/// - Record lookup keys: HMAC-SHA256 using the device master key (hides dates/names).
/// - Master key: 256-bit CSPRNG key stored in Android Keystore / iOS Keychain
///   via [FlutterSecureStorage] (RSA-OAEP + Tink AES-GCM on Android).
/// - Backups: AES-256-GCM with PBKDF2-HMAC-SHA256 (120,000 iterations) password derivation.
class EncryptionService {
  EncryptionService({
    FlutterSecureStorage? secureStorage,
    List<int>? inMemoryKeyBytes,
  }) : _secureStorage = secureStorage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(),
              iOptions: IOSOptions(
                accessibility: KeychainAccessibility.first_unlock_this_device,
              ),
            ),
       _inMemoryKeyBytes = inMemoryKeyBytes?.toList(growable: false);

  static const _masterKeyStorageKey = 'ritm_master_key_v1';
  static const _recordPrefix = 'ENC1:';
  static const _backupFormat = 'ritm-backup-enc';
  static const _backupIterations = 120000;

  final FlutterSecureStorage _secureStorage;
  final List<int>? _inMemoryKeyBytes;
  final AesGcm _aesGcm = AesGcm.with256bits();
  final Hmac _hmac = Hmac.sha256();
  final Random _csprng = Random.secure();

  SecretKey? _masterKey;

  Future<void> initialize() async {
    if (_masterKey != null) return;
    if (_inMemoryKeyBytes != null) {
      if (_inMemoryKeyBytes.length != 32) {
        throw ArgumentError('Master key must be exactly 32 bytes (256 bits).');
      }
      _masterKey = SecretKey(_inMemoryKeyBytes);
      return;
    }

    final existing = await _secureStorage.read(key: _masterKeyStorageKey);
    if (existing != null && existing.isNotEmpty) {
      final decoded = base64Decode(existing);
      if (decoded.length == 32) {
        _masterKey = SecretKey(decoded);
        return;
      }
    }

    final generated = Uint8List(32);
    for (var i = 0; i < generated.length; i++) {
      generated[i] = _csprng.nextInt(256);
    }
    await _secureStorage.write(
      key: _masterKeyStorageKey,
      value: base64Encode(generated),
    );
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

  /// Encrypts a UTF-8 JSON string using AES-256-GCM with a fresh random nonce.
  Future<String> encryptJson(Map<String, dynamic> map) async {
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
    );
    final combined = BytesBuilder(copy: false)
      ..add(box.nonce)
      ..add(box.cipherText)
      ..add(box.mac.bytes);
    return '$_recordPrefix${base64Encode(combined.toBytes())}';
  }

  /// Authenticates and decrypts an `ENC1:` payload produced by [encryptJson].
  Future<Map<String, dynamic>> decryptJson(String payload) async {
    await initialize();
    if (!payload.startsWith(_recordPrefix)) {
      throw const FormatException('Запись не зашифрована.');
    }
    final raw = base64Decode(payload.substring(_recordPrefix.length));
    if (raw.length < 12 + 16) {
      throw const FormatException('Повреждённые зашифрованные данные.');
    }
    final nonce = raw.sublist(0, 12);
    final macBytes = raw.sublist(raw.length - 16);
    final cipherText = raw.sublist(12, raw.length - 16);
    final box = SecretBox(cipherText, nonce: nonce, mac: Mac(macBytes));
    final plainBytes = await _aesGcm.decrypt(box, secretKey: _masterKey!);
    final decoded = jsonDecode(utf8.decode(plainBytes));
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Некорректный формат расшифрованной записи.');
    }
    return decoded;
  }

  /// Encrypts a full backup JSON string with a user-supplied password.
  Future<String> encryptBackup(String plainJson, String password) async {
    if (password.trim().length < 4) {
      throw const FormatException('Пароль должен содержать минимум 4 символа.');
    }
    final salt = Uint8List(16);
    for (var i = 0; i < salt.length; i++) {
      salt[i] = _csprng.nextInt(256);
    }
    final nonce = Uint8List(12);
    for (var i = 0; i < nonce.length; i++) {
      nonce[i] = _csprng.nextInt(256);
    }

    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: _backupIterations,
      bits: 256,
    );
    final derivedKey = await pbkdf2.deriveKeyFromPassword(
      password: password,
      nonce: salt,
    );
    final box = await _aesGcm.encrypt(
      utf8.encode(plainJson),
      secretKey: derivedKey,
      nonce: nonce,
    );

    return jsonEncode({
      'format': _backupFormat,
      'v': 1,
      'kdf': 'pbkdf2-hmac-sha256',
      'iter': _backupIterations,
      'salt': base64Encode(salt),
      'nonce': base64Encode(box.nonce),
      'ciphertext': base64Encode(box.cipherText),
      'mac': base64Encode(box.mac.bytes),
    });
  }

  /// Checks whether [rawBackup] is an encrypted backup envelope.
  bool isEncryptedBackup(String rawBackup) {
    try {
      final decoded = jsonDecode(rawBackup);
      return decoded is Map<String, dynamic> &&
          decoded['format'] == _backupFormat;
    } catch (_) {
      return false;
    }
  }

  /// Decrypts an encrypted backup envelope using [password], or returns plain
  /// JSON unchanged for legacy unencrypted backups.
  Future<String> decryptBackup(String rawBackup, {String? password}) async {
    final decoded = jsonDecode(rawBackup);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Неверный формат резервной копии.');
    }
    if (decoded['format'] != _backupFormat) {
      return rawBackup;
    }
    if (password == null || password.isEmpty) {
      throw const FormatException('Введите пароль для расшифровки копии.');
    }
    final iter = (decoded['iter'] as num?)?.toInt() ?? _backupIterations;
    final salt = base64Decode(decoded['salt'].toString());
    final nonce = base64Decode(decoded['nonce'].toString());
    final cipherText = base64Decode(decoded['ciphertext'].toString());
    final macBytes = base64Decode(decoded['mac'].toString());

    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: iter,
      bits: 256,
    );
    final derivedKey = await pbkdf2.deriveKeyFromPassword(
      password: password,
      nonce: salt,
    );
    final box = SecretBox(cipherText, nonce: nonce, mac: Mac(macBytes));
    try {
      final plainBytes = await _aesGcm.decrypt(box, secretKey: derivedKey);
      return utf8.decode(plainBytes);
    } on SecretBoxAuthenticationError {
      throw const FormatException('Неверный пароль или файл повреждён.');
    }
  }

  /// Generates a fresh random 256-bit key (useful in unit tests).
  static List<int> generateTestKey() {
    final r = Random.secure();
    return List<int>.generate(32, (_) => r.nextInt(256));
  }
}
