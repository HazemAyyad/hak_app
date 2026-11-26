import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_facebook_auth/flutter_facebook_auth.dart';

class FacebookCredential {
  const FacebookCredential(this.token, this.nonce);
  final String token;
  final String? nonce;
}

abstract final class HaqFacebookAccount {
  static const appId = String.fromEnvironment('HAQ_FACEBOOK_APP_ID');
  static const clientToken = String.fromEnvironment(
    'HAQ_FACEBOOK_CLIENT_TOKEN',
  );
  static bool get configured =>
      !kIsWeb &&
      appId.isNotEmpty &&
      clientToken.isNotEmpty &&
      [
        TargetPlatform.android,
        TargetPlatform.iOS,
      ].contains(defaultTargetPlatform);

  static Future<FacebookCredential?> credential(
    Dio dio, {
    bool fresh = false,
  }) async {
    if (!configured) throw StateError('Facebook is not configured');
    final nonceResponse = await dio.post<Map<String, dynamic>>(
      '/religious/account/facebook/nonce',
    );
    final nonce = nonceResponse.data!['data']['nonce'] as String;
    if (fresh) await FacebookAuth.instance.logOut();
    final result = await FacebookAuth.instance.login(
      permissions: ['public_profile', 'email'],
      loginTracking: LoginTracking.limited,
      nonce: nonce,
    );
    if (result.status == LoginStatus.cancelled) return null;
    final token = result.accessToken;
    if (result.status != LoginStatus.success || token == null)
      throw StateError('Facebook login failed');
    return FacebookCredential(
      token.tokenString,
      token.type == AccessTokenType.limited ? nonce : null,
    );
  }
}
