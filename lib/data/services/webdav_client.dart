import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:collection/collection.dart';
import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

import '../models/cloud_backup_file.dart';

class WebDavException implements Exception {
  const WebDavException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

/// Минимальный WebDAV-клиент для бэкапов.
///
/// Поддерживает Яндекс.Диск, Nextcloud, Synology, ownCloud и другие серверы,
/// где включён WebDAV и пользователь создал пароль приложения.
class WebDavClient {
  WebDavClient({
    required String baseUrl,
    required this.username,
    required this.password,
    http.Client? client,
  }) : _client = client ?? http.Client(),
       baseUri = _normalize(baseUrl);

  final http.Client _client;
  final String username;
  final String password;
  final Uri baseUri;

  static Uri _normalize(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) throw const WebDavException('Укажите URL WebDAV');
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      throw const WebDavException('Некорректный URL WebDAV');
    }
    final path = uri.path.endsWith('/') ? uri.path : '${uri.path}/';
    return uri.replace(path: path);
  }

  Map<String, String> get _headers => {
    'Authorization':
        'Basic ${base64Encode(utf8.encode('$username:$password'))}',
    'User-Agent': 'neFitness/1.0 (backup)',
  };

  /// Создаёт папку бэкапов, если её ещё нет. Ошибка 405 значит «уже есть».
  Future<void> ensureFolder() async {
    if (baseUri.path.isEmpty || baseUri.path == '/') return;
    final request = http.Request('MKCOL', baseUri)..headers.addAll(_headers);
    final response = await http.Response.fromStream(
      await _client.send(request),
    );
    if (response.statusCode == 409) {
      throw const WebDavException(
        'Папка для бэкапов не найдена. Укажите существующую папку в URL '
        'или создайте её в облаке.',
        statusCode: 409,
      );
    }
    if (![200, 201, 204, 301, 405].contains(response.statusCode)) {
      throw WebDavException(
        'WebDAV не разрешил создать папку (${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }
  }

  Future<void> test() async {
    await ensureFolder();
    await list();
  }

  Future<List<CloudBackupFile>> list() async {
    final request = http.Request('PROPFIND', baseUri)
      ..headers.addAll({
        ..._headers,
        'Depth': '1',
        'Content-Type': 'application/xml; charset=utf-8',
      })
      ..body = _propfindBody;
    final response = await http.Response.fromStream(
      await _client.send(request),
    );
    if (response.statusCode == 404) {
      throw const WebDavException(
        'Папка WebDAV не найдена (404). Проверьте URL.',
        statusCode: 404,
      );
    }
    if (response.statusCode == 401) {
      throw const WebDavException(
        'WebDAV отклонил логин или пароль (401).',
        statusCode: 401,
      );
    }
    if (response.statusCode != 207 && response.statusCode != 200) {
      throw WebDavException(
        'WebDAV вернул ${response.statusCode} вместо списка файлов.',
        statusCode: response.statusCode,
      );
    }

    final document = XmlDocument.parse(response.body);
    final files = <CloudBackupFile>[];
    for (final element in document.descendantElements) {
      if (element.localName != 'response') continue;
      final isCollection = element.descendantElements.any(
        (child) => child.localName == 'collection',
      );
      if (isCollection) continue;

      final href = element.descendantElements
          .where((child) => child.localName == 'href')
          .map((child) => child.innerText)
          .firstOrNull;
      if (href == null || href.isEmpty) continue;
      final name = Uri.decodeComponent(href).split('/').last;
      if (!name.startsWith('nefitness-backup')) continue;

      final size =
          int.tryParse(
            element.descendantElements
                    .where((child) => child.localName == 'getcontentlength')
                    .map((child) => child.innerText)
                    .firstOrNull ??
                '',
          ) ??
          0;
      DateTime? modified;
      final modifiedRaw = element.descendantElements
          .where((child) => child.localName == 'getlastmodified')
          .map((child) => child.innerText)
          .firstOrNull;
      if (modifiedRaw != null) {
        try {
          modified = HttpDate.parse(modifiedRaw);
        } catch (_) {
          modified = null;
        }
      }
      files.add(CloudBackupFile(name: name, size: size, modified: modified));
    }
    files.sort((a, b) {
      final byDate = (b.modified ?? DateTime(0)).compareTo(
        a.modified ?? DateTime(0),
      );
      return byDate != 0 ? byDate : b.name.compareTo(a.name);
    });
    return files;
  }

  Future<String> upload(String name, Uint8List bytes) async {
    await ensureFolder();
    final request = http.Request('PUT', _fileUri(name))
      ..headers.addAll({
        ..._headers,
        'Content-Type': 'application/octet-stream',
      })
      ..bodyBytes = bytes;
    final response = await http.Response.fromStream(
      await _client.send(request),
    );
    if (![200, 201, 204].contains(response.statusCode)) {
      throw WebDavException(
        'Не удалось загрузить бэкап (${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }
    return name;
  }

  Future<Uint8List> download(String name) async {
    final response = await _client.get(_fileUri(name), headers: _headers);
    if (response.statusCode != 200) {
      throw WebDavException(
        'Не удалось скачать бэкап (${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }
    return response.bodyBytes;
  }

  Future<void> delete(String name) async {
    final response = await _client.delete(_fileUri(name), headers: _headers);
    if (response.statusCode != 200 && response.statusCode != 204) {
      throw WebDavException(
        'Не удалось удалить старый бэкап (${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }
  }

  void close() => _client.close();

  Uri _fileUri(String name) {
    final basePath = baseUri.path.endsWith('/')
        ? baseUri.path
        : '${baseUri.path}/';
    return baseUri.replace(path: '$basePath${Uri.encodeComponent(name)}');
  }

  static const String _propfindBody =
      '<?xml version="1.0" encoding="utf-8"?>'
      '<d:propfind xmlns:d="DAV:">'
      '<d:prop>'
      '<d:displayname/>'
      '<d:getcontentlength/>'
      '<d:getlastmodified/>'
      '<d:resourcetype/>'
      '</d:prop>'
      '</d:propfind>';
}
