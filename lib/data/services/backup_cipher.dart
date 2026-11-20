import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

class BackupCipherException implements Exception {
  const BackupCipherException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Шифрование облачного бэкапа паролем.
///
/// AES-256-GCM + PBKDF2-SHA256. В файле лежит только соль, nonce, MAC и
/// шифротекст — пароль и ключ на сервер не уходят.
class BackupCipher {
  const BackupCipher();

  static const String format = 'nefitness-encrypted';
  static const int version = 1;
  static const int iterations = 120000;

  Future<Uint8List> encrypt(Map<String, Object?> data, String password) async {
    if (password.trim().isEmpty) {
      throw const BackupCipherException('Пустой пароль шифрования');
    }
    final salt = _randomBytes(16);
    final nonce = _randomBytes(12);
    final key = await _deriveKey(password, salt);
    final box = await AesGcm.with256bits().encrypt(
      utf8.encode(jsonEncode(data)),
      secretKey: key,
      nonce: nonce,
    );
    final envelope = <String, Object?>{
      'format': format,
      'version': version,
      'kdf': 'pbkdf2-sha256',
      'iterations': iterations,
      'salt': base64Encode(salt),
      'nonce': base64Encode(box.nonce),
      'mac': base64Encode(box.mac.bytes),
      'ciphertext': base64Encode(box.cipherText),
    };
    return Uint8List.fromList(utf8.encode(jsonEncode(envelope)));
  }

  Future<Map<String, dynamic>> decrypt(Uint8List bytes, String password) async {
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! Map<String, dynamic> || !isEnvelope(decoded)) {
      throw const BackupCipherException('Это не зашифрованный бэкап neFitness');
    }
    if ((decoded['iterations'] as num?)?.toInt() != iterations) {
      throw const BackupCipherException('Неподдерживаемая версия шифрования');
    }
    try {
      final salt = base64Decode(decoded['salt'] as String);
      final nonce = base64Decode(decoded['nonce'] as String);
      final mac = base64Decode(decoded['mac'] as String);
      final ciphertext = base64Decode(decoded['ciphertext'] as String);
      final key = await _deriveKey(password, salt);
      final clear = await AesGcm.with256bits().decrypt(
        SecretBox(ciphertext, nonce: nonce, mac: Mac(mac)),
        secretKey: key,
      );
      final payload = jsonDecode(utf8.decode(clear));
      if (payload is! Map<String, dynamic>) {
        throw const BackupCipherException('Внутри бэкапа не JSON-объект');
      }
      return payload;
    } on BackupCipherException {
      rethrow;
    } catch (_) {
      throw const BackupCipherException(
        'Не удалось расшифровать бэкап. Проверьте пароль.',
      );
    }
  }

  static bool isEnvelope(Map<String, dynamic> data) =>
      data['format'] == format && (data['version'] as num?)?.toInt() == version;

  Future<SecretKey> _deriveKey(String password, List<int> salt) {
    return Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: iterations,
      bits: 256,
    ).deriveKeyFromPassword(password: password, nonce: salt);
  }

  Uint8List _randomBytes(int length) {
    final random = Random.secure();
    return Uint8List.fromList(
      List<int>.generate(length, (_) => random.nextInt(256)),
    );
  }
}
