import 'dart:convert';
import 'dart:typed_data';

import 'package:collection/collection.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;

import '../models/cloud_backup_file.dart';

class GoogleDriveException implements Exception {
  const GoogleDriveException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Google Drive С‡РµСЂРµР· OAuth Рё Drive REST API.
///
/// Р¤Р°Р№Р»С‹ Р»РµР¶Р°С‚ РІ РІРёРґРёРјРѕР№ РїР°РїРєРµ `neFitness` РЅР° РњРѕС‘Рј РґРёСЃРєРµ. РСЃРїРѕР»СЊР·СѓРµС‚СЃСЏ
/// РјРёРЅРёРјР°Р»СЊРЅС‹Р№ scope `drive.file`: РїСЂРёР»РѕР¶РµРЅРёРµ РІРёРґРёС‚ С‚РѕР»СЊРєРѕ СЃРѕР·РґР°РЅРЅС‹Рµ РёРј С„Р°Р№Р»С‹.
class GoogleDriveService {
  GoogleDriveService({http.Client? client}) : _client = client ?? http.Client();

  /// Web OAuth client ID РїСЂРѕРµРєС‚Р° neFitness (РЅРµ СЃРµРєСЂРµС‚).
  static const String serverClientId =
      '638792229797-on1jqtmspj2auebcpck2ulpka70sulot.apps.googleusercontent.com';

  static const String _scope = 'https://www.googleapis.com/auth/drive.file';
  static const String _folderName = 'neFitness';

  final http.Client _client;
  bool _initialized = false;
  String? _folderId;
  String? _lastToken;

  Future<void> _ensureInitialized() async {
    if (_initialized) return;
    await GoogleSignIn.instance.initialize(serverClientId: serverClientId);
    _initialized = true;
  }

  /// РўРёС…РёР№ С‚РѕРєРµРЅ РґР»СЏ Р°РІС‚РѕР±СЌРєР°РїР°: Р±РµР· UI, РµСЃР»Рё СЃРµСЃСЃРёСЏ РµС‰С‘ Р¶РёРІР°.
  Future<String?> silentToken() async {
    await _ensureInitialized();
    try {
      final future = GoogleSignIn.instance.attemptLightweightAuthentication();
      if (future == null) return null;
      final account = await future;
      if (account == null) return null;
      final auth = await account.authorizationClient.authorizationForScopes([
        _scope,
      ]);
      _lastToken = auth?.accessToken;
      return _lastToken;
    } catch (_) {
      return null;
    }
  }

  /// РЇРІРЅС‹Р№ РІС…РѕРґ РїРѕ РєРЅРѕРїРєРµ. Р’РѕР·РІСЂР°С‰Р°РµС‚ email Р°РєРєР°СѓРЅС‚Р°.
  Future<String> connect() async {
    await _ensureInitialized();
    if (!GoogleSignIn.instance.supportsAuthenticate()) {
      throw const GoogleDriveException(
        'РќР° СЌС‚РѕРј СѓСЃС‚СЂРѕР№СЃС‚РІРµ Google Sign-In РЅРµРґРѕСЃС‚СѓРїРµРЅ',
      );
    }
    try {
      final account = await GoogleSignIn.instance.authenticate();
      final auth = await account.authorizationClient.authorizeScopes([_scope]);
      _lastToken = auth.accessToken;
      return account.email;
    } on GoogleSignInException catch (error) {
      throw GoogleDriveException(
        error.code == GoogleSignInExceptionCode.canceled
            ? 'Р’С…РѕРґ РІ Google РѕС‚РјРµРЅС‘РЅ'
            : 'Google Sign-In: ${error.description ?? error.code.name}',
      );
    }
  }

  Future<void> disconnect() async {
    await _ensureInitialized();
    await GoogleSignIn.instance.disconnect();
    _lastToken = null;
  }

  Future<bool> isConnected() async => (await silentToken()) != null;

  Future<String> _token({required bool interactive}) async {
    if (interactive) {
      await connect();
      final token = _lastToken;
      if (token == null || token.isEmpty) {
        throw const GoogleDriveException('Google РЅРµ РІС‹РґР°Р» access token');
      }
      return token;
    }
    final token = await silentToken();
    if (token == null) {
      throw const GoogleDriveException(
        'РќРµС‚ Р°РєС‚РёРІРЅРѕР№ СЃРµСЃСЃРёРё Google Drive. РќР°Р¶РјРёС‚Рµ В«РџРѕРґРєР»СЋС‡РёС‚СЊ Google DriveВ».',
      );
    }
    return token;
  }

  Future<List<CloudBackupFile>> list({required bool interactive}) async {
    if (!interactive && _lastToken == null && !await isConnected()) {
      return const [];
    }
    final token = await _token(interactive: interactive);
    final folder = await _resolveFolder(token, create: false);
    if (folder == null) return const [];
    final query =
        "'$folder' in parents and name contains 'nefitness-backup' "
        'and trashed = false';
    final uri = Uri.https('www.googleapis.com', '/drive/v3/files', {
      'q': query,
      'fields': 'files(id,name,size,modifiedTime)',
      'orderBy': 'modifiedTime desc',
      'pageSize': '100',
      'spaces': 'drive',
    });
    final response = await _client.get(uri, headers: _auth(token));
    _check(response);
    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final files = decoded['files'] as List<dynamic>? ?? const [];
    return files
        .whereType<Map<String, dynamic>>()
        .map(
          (item) => CloudBackupFile(
            remoteId: item['id']?.toString(),
            name: item['name']?.toString() ?? 'backup',
            size: int.tryParse(item['size']?.toString() ?? '') ?? 0,
            modified: DateTime.tryParse(item['modifiedTime']?.toString() ?? ''),
          ),
        )
        .toList(growable: false);
  }

  Future<CloudBackupFile> upload(
    String name,
    Uint8List bytes, {
    required bool interactive,
  }) async {
    final token = await _token(interactive: interactive);
    final folder = await _resolveFolder(token, create: true);
    final boundary = 'nefitness_${DateTime.now().microsecondsSinceEpoch}';
    final metadata = jsonEncode({
      'name': name,
      'parents': [folder],
    });
    final body = BytesBuilder();
    body.add(
      utf8.encode(
        '--$boundary\r\n'
        'Content-Type: application/json; charset=UTF-8\r\n\r\n'
        '$metadata\r\n'
        '--$boundary\r\n'
        'Content-Type: application/octet-stream\r\n\r\n',
      ),
    );
    body.add(bytes);
    body.add(utf8.encode('\r\n--$boundary--\r\n'));

    final uri = Uri.https('www.googleapis.com', '/upload/drive/v3/files', {
      'uploadType': 'multipart',
      'fields': 'id,name,size,modifiedTime',
    });
    final request = http.Request('POST', uri)
      ..headers.addAll({
        ..._auth(token),
        'Content-Type': 'multipart/related; boundary=$boundary',
      })
      ..bodyBytes = body.toBytes();
    final response = await http.Response.fromStream(
      await _client.send(request),
    );
    _check(response);
    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    return CloudBackupFile(
      remoteId: decoded['id']?.toString(),
      name: decoded['name']?.toString() ?? name,
      size: int.tryParse(decoded['size']?.toString() ?? '') ?? bytes.length,
      modified: DateTime.tryParse(decoded['modifiedTime']?.toString() ?? ''),
    );
  }

  Future<Uint8List> download(
    CloudBackupFile file, {
    required bool interactive,
  }) async {
    final token = await _token(interactive: interactive);
    var id = file.remoteId;
    if (id == null || id.isEmpty) {
      final found = await list(interactive: interactive);
      id = found
          .where((item) => item.name == file.name)
          .map((item) => item.remoteId)
          .firstOrNull;
    }
    if (id == null) {
      throw const GoogleDriveException('Р¤Р°Р№Р» РЅРµ РЅР°Р№РґРµРЅ РІ Google Drive');
    }
    final uri = Uri.https('www.googleapis.com', '/drive/v3/files/$id', {
      'alt': 'media',
    });
    final response = await _client.get(uri, headers: _auth(token));
    _check(response);
    return response.bodyBytes;
  }

  Future<void> delete(String id, {required bool interactive}) async {
    final token = await _token(interactive: interactive);
    final uri = Uri.https('www.googleapis.com', '/drive/v3/files/$id');
    final response = await _client.delete(uri, headers: _auth(token));
    if (response.statusCode != 204 && response.statusCode != 200) {
      throw GoogleDriveException(
        'РќРµ СѓРґР°Р»РѕСЃСЊ СѓРґР°Р»РёС‚СЊ С„Р°Р№Р» Drive (${response.statusCode})',
      );
    }
  }

  Future<CloudBackupFile?> latest({required bool interactive}) async {
    final files = await list(interactive: interactive);
    return files.firstOrNull;
  }

  Future<String?> _resolveFolder(String token, {required bool create}) async {
    if (_folderId != null) return _folderId;
    final query =
        "name = '$_folderName' and "
        "mimeType = 'application/vnd.google-apps.folder' and trashed = false";
    final uri = Uri.https('www.googleapis.com', '/drive/v3/files', {
      'q': query,
      'fields': 'files(id,name)',
      'pageSize': '1',
      'spaces': 'drive',
    });
    final response = await _client.get(uri, headers: _auth(token));
    _check(response);
    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final files = decoded['files'] as List<dynamic>? ?? const [];
    if (files.isNotEmpty && files.first is Map) {
      _folderId = (files.first as Map)['id']?.toString();
      return _folderId;
    }
    if (!create) return null;

    final createUri = Uri.https('www.googleapis.com', '/drive/v3/files', {
      'fields': 'id',
    });
    final createResponse = await _client.post(
      createUri,
      headers: {
        ..._auth(token),
        'Content-Type': 'application/json; charset=UTF-8',
      },
      body: jsonEncode({
        'name': _folderName,
        'mimeType': 'application/vnd.google-apps.folder',
        'parents': ['root'],
      }),
    );
    _check(createResponse);
    final created = jsonDecode(createResponse.body) as Map<String, dynamic>;
    _folderId = created['id']?.toString();
    if (_folderId == null || _folderId!.isEmpty) {
      throw const GoogleDriveException('РќРµ СѓРґР°Р»РѕСЃСЊ СЃРѕР·РґР°С‚СЊ РїР°РїРєСѓ neFitness');
    }
    return _folderId;
  }

  Map<String, String> _auth(String token) => {
    'Authorization': 'Bearer $token',
    'Accept': 'application/json',
  };

  void _check(http.Response response) {
    if (response.statusCode >= 200 && response.statusCode < 300) return;
    var message = 'Google Drive РІРµСЂРЅСѓР» ${response.statusCode}';
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map && decoded['error'] is Map) {
        final error = decoded['error'] as Map;
        message = error['message']?.toString() ?? message;
      }
    } catch (_) {
      // РћСЃС‚Р°РІР»СЏРµРј СЃС‚Р°С‚СѓСЃ.
    }
    if (response.statusCode == 401) {
      throw GoogleDriveException(
        'РЎРµСЃСЃРёСЏ Google РёСЃС‚РµРєР»Р°. РџРѕРґРєР»СЋС‡РёС‚Рµ Google Drive Р·Р°РЅРѕРІРѕ.',
      );
    }
    throw GoogleDriveException(message);
  }

  void close() => _client.close();
}

