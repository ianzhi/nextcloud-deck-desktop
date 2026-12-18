// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dio/dio.dart';

import 'app_identity.dart';
import 'deck_client.dart';

/// 一次登录流程的会话。
class LoginFlowSession {
  const LoginFlowSession({
    required this.loginUrl,
    required this.pollEndpoint,
    required this.token,
  });

  /// 要在浏览器里打开的授权地址。
  final Uri loginUrl;

  /// 轮询换取凭据的地址。
  final Uri pollEndpoint;
  final String token;
}

/// 登录成功后拿到的凭据。appPassword 是 Nextcloud 自动创建的应用密码，
/// 长期有效（除非用户在「安全」里手动撤销），不需要用户自己去建。
class LoginFlowCredentials {
  const LoginFlowCredentials({
    required this.serverUrl,
    required this.loginName,
    required this.appPassword,
  });

  final String serverUrl;
  final String loginName;
  final String appPassword;
}

/// Nextcloud Login Flow v2（`POST /index.php/login/v2`）。
///
/// 流程：start() 拿到 loginUrl → 用户浏览器里登录并授权 → poll() 轮询，
/// 授权完成后返回 server / loginName / appPassword。
///
/// 轮询期间服务端返回 404 表示「还没授权」，不是错误。
class NextcloudLoginFlow {
  NextcloudLoginFlow({required String serverUrl, Dio? dio})
      : serverUrl = DeckClient.normalizeBaseUrl(serverUrl),
        _dio = dio ?? Dio() {
    _dio.options
      ..connectTimeout = const Duration(seconds: 15)
      ..receiveTimeout = const Duration(seconds: 15)
      ..sendTimeout = const Duration(seconds: 15)
      ..headers = {
        // 授权页与登录后生成的应用密码，都会以这个名字展示给用户。
        'User-Agent': appUserAgent,
        'OCS-APIRequest': 'true',
        'Accept': 'application/json',
      };
    // 404 是轮询中的正常状态，必须自己判断而不是当异常。
    _dio.options.validateStatus = (_) => true;
  }

  final String serverUrl;
  final Dio _dio;

  Future<LoginFlowSession> start() async {
    final res = await _request(() => _dio.postUri<dynamic>(
          Uri.parse('$serverUrl/index.php/login/v2'),
          data: const <String, String>{},
          options: Options(contentType: Headers.formUrlEncodedContentType),
        ));

    final data = res.data;
    if (res.statusCode != 200 || data is! Map) {
      throw DeckException(_describe(res, '这个地址没有返回登录流程，确认是 Nextcloud 且版本 ≥ 16。'));
    }
    final poll = data['poll'];
    final login = data['login'];
    if (poll is! Map || login is! String) {
      throw DeckException('登录流程响应不完整，检查服务器地址是否指到了 Nextcloud 根目录。');
    }
    return LoginFlowSession(
      loginUrl: Uri.parse(login),
      pollEndpoint: Uri.parse(poll['endpoint'] as String),
      token: poll['token'] as String,
    );
  }

  /// 返回 null 表示用户还没在浏览器里完成授权。
  Future<LoginFlowCredentials?> poll(LoginFlowSession session) async {
    final res = await _request(() => _dio.postUri<dynamic>(
          session.pollEndpoint,
          data: {'token': session.token},
          options: Options(contentType: Headers.formUrlEncodedContentType),
        ));

    if (res.statusCode == 404) return null;
    final data = res.data;
    if (res.statusCode != 200 || data is! Map) {
      throw DeckException(_describe(res, '授权失败，请重试。'));
    }
    final server = data['server'] as String?;
    final loginName = data['loginName'] as String?;
    final appPassword = data['appPassword'] as String?;
    if (server == null || loginName == null || appPassword == null) {
      throw DeckException('授权返回的数据不完整。');
    }
    return LoginFlowCredentials(
      serverUrl: server,
      loginName: loginName,
      appPassword: appPassword,
    );
  }

  Future<Response<dynamic>> _request(Future<Response<dynamic>> Function() call) async {
    try {
      return await call();
    } on DioException catch (e) {
      switch (e.type) {
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.receiveTimeout:
          throw DeckException('连接超时：$serverUrl');
        case DioExceptionType.connectionError:
          throw DeckException('连不上 $serverUrl，检查地址或反向代理。');
        default:
          throw DeckException('请求失败：${e.message ?? e.type.name}');
      }
    }
  }

  String _describe(Response<dynamic> res, String fallback) {
    final status = res.statusCode;
    if (status == 401) return '服务器要求认证，但这个接口不需要认证——检查地址是否被网关拦截。';
    if (status == 404) return '服务器上找不到登录流程接口（/index.php/login/v2），确认 Nextcloud 版本 ≥ 16。';
    return '$fallback（HTTP $status）';
  }
}
