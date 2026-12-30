// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io' show HttpDate;
import 'package:dio/dio.dart';
import 'package:flutter_nc_deck/src/core/app_identity.dart';
import 'package:flutter_nc_deck/src/core/deck_client.dart';
import 'package:flutter_nc_deck/src/i18n/deck_strings.dart';
import 'package:xml/xml.dart';

/// 网盘里的一个条目（文件夹或文件）。
///
/// [path] 是相对用户根目录的路径，不带开头的 `/`：`Docs/报表.xlsx`。
class NcEntry {
  const NcEntry({
    required this.name,
    required this.path,
    required this.isFolder,
    this.size,
    this.mimeType,
    this.modifiedAt,
  });

  final String name;
  final String path;
  final bool isFolder;
  final int? size;
  final String? mimeType;
  final DateTime? modifiedAt;

  NcEntry get parent {
    final cut = path.lastIndexOf('/');
    return NcEntry(
      name: '',
      path: cut <= 0 ? '' : path.substring(0, cut),
      isFolder: true,
    );
  }
}

/// 用 WebDAV 读 Nextcloud 的文件树。
///
/// 这里只负责浏览：列目录需要 WebDAV，而真正把文件挂到卡片上是
/// 「建一个 share_type=12 的分享」（见 `DeckClient.shareFileWithCard`），
/// 所以不用把文件内容读下来。
class NextcloudFiles {
  NextcloudFiles({
    required String baseUrl,
    required this.username,
    required String appPassword,
    Dio? dio,
    Duration timeout = const Duration(seconds: 20),
  })  : baseUrl = DeckClientBase.normalizeBaseUrl(baseUrl),
        _dio = dio ?? Dio() {
    _dio.options
      ..connectTimeout = timeout
      ..receiveTimeout = timeout
      ..sendTimeout = timeout
      ..followRedirects = true
      ..headers = {
        'User-Agent': appUserAgent,
        'Authorization':
            'Basic ${base64Encode(utf8.encode('$username:$appPassword'))}',
      };
    _dio.options.validateStatus = (status) => status != null && status < 400;
  }

  final String baseUrl;
  final String username;
  final Dio _dio;

  /// 断开连接池：账号被移除 / 被 LRU 挤出去时调用。
  void close() => _dio.close(force: true);

  /// `path` 为空表示用户根目录。
  Uri uriFor(String path, {bool folder = false}) {
    final segments = path
        .split('/')
        .where((s) => s.isNotEmpty)
        .map(Uri.encodeComponent)
        .join('/');
    final tail = segments.isEmpty ? '' : '$segments${folder ? '/' : ''}';
    return Uri.parse(
      '$baseUrl/remote.php/dav/files/${Uri.encodeComponent(username)}/$tail',
    );
  }

  static const String _propfindBody = '<?xml version="1.0"?>'
      '<d:propfind xmlns:d="DAV:"><d:prop>'
      '<d:displayname/><d:getcontentlength/><d:getcontenttype/>'
      '<d:getlastmodified/><d:resourcetype/>'
      '</d:prop></d:propfind>';

  /// 列一层目录。文件夹在前、同类按名字排，避免每次都自己再排一遍。
  Future<List<NcEntry>> list(String path) async {
    final folder = path.startsWith('/') ? path.substring(1) : path;
    final Response<String> res;
    try {
      res = await _dio.request<String>(
        uriFor(folder, folder: true).toString(),
        data: _propfindBody,
        options: Options(
          method: 'PROPFIND',
          responseType: ResponseType.plain,
          headers: {
            'Depth': '1',
            'Content-Type': 'application/xml; charset=utf-8'
          },
        ),
      );
    } on DioException catch (e) {
      throw _mapError(e);
    }

    final body = res.data;
    if (body == null || body.trim().isEmpty) return const [];

    final XmlDocument doc;
    try {
      doc = XmlDocument.parse(body);
    } on XmlException {
      throw DeckException(DeckStrings.current.filesUnreadable);
    }

    final self = uriFor(folder, folder: true).path;
    final entries = <NcEntry>[];
    for (final node in doc.descendantElements) {
      if (node.name.local != 'response') continue;
      XmlElement? prop;
      for (final stat in node.childElements) {
        if (stat.name.local != 'propstat') continue;
        final status = stat.childElements
            .where((e) => e.name.local == 'status')
            .map((e) => e.innerText)
            .join(' ');
        // 有的属性没权限读，服务器会另起一个 404 的 propstat，跳过。
        if (status.isNotEmpty && !status.contains(' 200 ')) continue;
        prop = stat.childElements
            .where((e) => e.name.local == 'prop')
            .cast<XmlElement?>()
            .firstWhere((e) => e != null, orElse: () => null);
        if (prop != null) break;
      }
      final hrefText = node.childElements
          .where((e) => e.name.local == 'href')
          .map((e) => e.innerText)
          .join();
      final entry = _parseEntry(prop, hrefText);
      if (entry == null) continue;
      // PROPFIND Depth:1 会把自己也返回一次。
      if (entry.path == folder || '/${entry.path}' == self) continue;
      entries.add(entry);
    }

    entries.sort((a, b) {
      if (a.isFolder != b.isFolder) return a.isFolder ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return entries;
  }

  NcEntry? _parseEntry(XmlElement? prop, String href) {
    if (prop == null || href.isEmpty) return null;
    final node = prop;
    String text(String name) => node.childElements
        .where((e) => e.name.local == name)
        .map((e) => e.innerText.trim())
        .join();

    var isFolder = false;
    for (final e in prop.childElements) {
      if (e.name.local != 'resourcetype') continue;
      isFolder = e.childElements.any((c) => c.name.local == 'collection');
    }

    // href 是服务器返回的绝对路径，且已经做过百分号编码。
    var serverPath = href;
    try {
      serverPath = Uri.decodeFull(Uri.parse(href).path);
    } on Exception {
      // 保持原样
    }
    const marker = '/remote.php/dav/files/';
    final at = serverPath.indexOf(marker);
    var rel = at >= 0 ? serverPath.substring(at + marker.length) : serverPath;
    final slash = rel.indexOf('/');
    rel = slash >= 0 ? rel.substring(slash + 1) : '';
    rel = _stripTrailingSlash(rel);
    if (rel.isEmpty) return null;

    final name =
        text('displayname').isEmpty ? rel.split('/').last : text('displayname');
    final sizeText = text('getcontentlength');
    final size = int.tryParse(sizeText);
    final mime = text('getcontenttype');
    final modifiedText = text('getlastmodified');
    DateTime? modified;
    if (modifiedText.isNotEmpty) {
      try {
        modified = HttpDate.parse(modifiedText);
      } on Exception {
        modified = null;
      }
    }

    return NcEntry(
      name: name,
      path: rel,
      isFolder: isFolder,
      size: isFolder ? null : (size != null && size >= 0 ? size : null),
      mimeType: mime.isEmpty ? null : mime,
      modifiedAt: modified,
    );
  }

  static String _stripTrailingSlash(String value) =>
      value.endsWith('/') ? value.substring(0, value.length - 1) : value;

  String _normalizeDir(String path) {
    var p = path.trim();
    while (p.startsWith('/')) {
      p = p.substring(1);
    }
    return _stripTrailingSlash(p);
  }

  /// 创建单个目录。已经存在（405 Method Not Allowed）视为成功。
  Future<void> createFolder(String path) async {
    final dir = _normalizeDir(path);
    if (dir.isEmpty) return;
    try {
      await _dio.request<void>(
        uriFor(dir, folder: true).toString(),
        options: Options(method: 'MKCOL'),
      );
    } on DioException catch (e) {
      final code = e.response?.statusCode;
      if (code == 405) return;
      throw _mapError(e);
    }
  }

  /// 逐级创建整条目录（类似 `mkdir -p`）。
  Future<void> ensurePath(String path) async {
    final dir = _normalizeDir(path);
    if (dir.isEmpty) return;
    final segments = dir.split('/').where((s) => s.isNotEmpty).toList();
    var current = '';
    for (final seg in segments) {
      current = current.isEmpty ? seg : '$current/$seg';
      await createFolder(current);
    }
  }

  /// 上传文本文件（WebDAV PUT）。已存在则整体覆盖——番茄钟只覆盖本设备
  /// 自己的日期分片，所以不会盖掉其它设备的数据。
  Future<void> putText(String path, String content) async {
    final file = _normalizeDir(path);
    try {
      await _dio.put<void>(
        uriFor(file).toString(),
        data: content,
        options: Options(
          headers: {'Content-Type': 'application/x-ndjson; charset=utf-8'},
        ),
      );
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  /// 下载文本文件；不存在（404）返回 null。
  Future<String?> getText(String path) async {
    final file = _normalizeDir(path);
    try {
      final res = await _dio.get<String>(
        uriFor(file).toString(),
        options: Options(responseType: ResponseType.plain),
      );
      return res.data;
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return null;
      throw _mapError(e);
    }
  }

  DeckException _mapError(DioException e) {
    final status = e.response?.statusCode;
    if (status == 401 || status == 403) {
      return DeckException(DeckStrings.current.filesForbidden,
          statusCode: status);
    }
    if (status == 404) {
      return DeckException(DeckStrings.current.filesNotFound, statusCode: 404);
    }
    if (status != null) {
      return DeckException(DeckStrings.current.filesFailed('HTTP $status'),
          statusCode: status);
    }
    return DeckException(DeckStrings.current.errorOfflineLocalCache);
  }
}
