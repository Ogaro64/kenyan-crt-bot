import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/crt_models.dart';

class MetaApiService {
  static const String _provBase = 'https://mt-provisioning-api-v1.agiliumtrade.agiliumtrade.ai';
  static const String _clientBase = 'https://mt-client-api-v1.agiliumtrade.agiliumtrade.ai';
  static const String _dataBase = 'https://mt-market-data-client-api-v1.agiliumtrade.agiliumtrade.ai';

  Map<String, String> _headers(String token) => {
        'auth-token': token,
        'Content-Type': 'application/json',
      };

  Future<String> provisionAndConnect(BrokerCredentials creds) async {
    String accountId;
    if (creds.metaApiAccountId != null && creds.metaApiAccountId!.isNotEmpty) {
      accountId = creds.metaApiAccountId!;
      await _deployAccount(creds.metaApiToken, accountId);
    } else {
      final res = await http.post(
        Uri.parse('$_provBase/users/current/accounts'),
        headers: {
          ..._headers(creds.metaApiToken),
          'transaction-id': DateTime.now().millisecondsSinceEpoch.toString(),
        },
        body: jsonEncode({
          'name': 'CRT_${creds.serverName}_${creds.accountNumber}',
          'type': 'cloud',
          'login': creds.accountNumber,
          'password': creds.password,
          'server': creds.serverName,
          'platform': creds.platformString,
          'magic': 202607,
        }),
      );
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw Exception('MetaApi provision failed (${res.statusCode}): ${res.body}');
      }
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      accountId = data['id'] as String;
      await _deployAccount(creds.metaApiToken, accountId);
    }

    await _waitUntilConnected(creds.metaApiToken, accountId);
    return accountId;
  }

  Future<void> _deployAccount(String token, String accountId) async {
    final res = await http.post(
      Uri.parse('$_provBase/users/current/accounts/$accountId/deploy'),
      headers: _headers(token),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Deploy failed (${res.statusCode}): ${res.body}');
    }
  }

  Future<void> _waitUntilConnected(String token, String accountId) async {
    for (int i = 0; i < 15; i++) {
      final res = await http.get(
        Uri.parse('$_provBase/users/current/accounts/$accountId'),
        headers: _headers(token),
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        if (data['connectionStatus'] == 'CONNECTED') return;
      }
      await Future.delayed(const Duration(seconds: 2));
    }
  }

  Future<Map<String, dynamic>> getAccountInformation(String token, String accountId) async {
    final res = await http.get(
      Uri.parse('$_clientBase/users/current/accounts/$accountId/account-information'),
      headers: _headers(token),
    );
    if (res.statusCode != 200) throw Exception('Account info failed: ${res.body}');
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  Future<List<String>> getMarketWatchSymbols(String token, String accountId) async {
    final res = await http.get(
      Uri.parse('$_clientBase/users/current/accounts/$accountId/symbols'),
      headers: _headers(token),
    );
    if (res.statusCode != 200) throw Exception('Symbols fetch failed: ${res.body}');
    final list = jsonDecode(res.body) as List<dynamic>;
    return list.map((e) => e.toString()).toList();
  }

  Future<Map<String, dynamic>> getSymbolSpecification(String token, String accountId, String symbol) async {
    final res = await http.get(
      Uri.parse('$_clientBase/users/current/accounts/$accountId/symbols/${Uri.encodeComponent(symbol)}/specification'),
      headers: _headers(token),
    );
    if (res.statusCode != 200) throw Exception('Spec failed for $symbol: ${res.body}');
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  Future<List<Candle>> getHistoricalCandles(
    String token,
    String accountId,
    String symbol,
    String timeframe, {
    int limit = 10,
  }) async {
    final res = await http.get(
      Uri.parse('$_dataBase/users/current/accounts/$accountId/historical-market-data/symbols/${Uri.encodeComponent(symbol)}/timeframes/$timeframe/candles?limit=$limit'),
      headers: _headers(token),
    );
    if (res.statusCode != 200) throw Exception('Candles failed for $symbol: ${res.body}');
    final raw = jsonDecode(res.body) as List<dynamic>;
    final candles = raw.map((e) => Candle.fromMetaApiJson(e as Map<String, dynamic>)).toList();
    candles.sort((a, b) => a.time.compareTo(b.time));
    return candles;
  }

  Future<List<Map<String, dynamic>>> getOpenPositions(String token, String accountId) async {
    final res = await http.get(
      Uri.parse('$_clientBase/users/current/accounts/$accountId/positions'),
      headers: _headers(token),
    );
    if (res.statusCode != 200) return [];
    final raw = jsonDecode(res.body) as List<dynamic>;
    return raw.cast<Map<String, dynamic>>();
  }

  Future<void> placeMarketOrder({
    required String token,
    required String accountId,
    required String brokerSymbol,
    required CrtDirection direction,
    required double volume,
    required double stopLoss,
    required double takeProfit,
  }) async {
    final res = await http.post(
      Uri.parse('$_clientBase/users/current/accounts/$accountId/trade'),
      headers: _headers(token),
      body: jsonEncode({
        'actionType': direction == CrtDirection.bullish ? 'ORDER_TYPE_BUY' : 'ORDER_TYPE_SELL',
        'symbol': brokerSymbol,
        'volume': volume,
        'stopLoss': stopLoss,
        'takeProfit': takeProfit,
        'comment': 'CRT_ANDROID_BOT',
      }),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Order failed: ${res.body}');
    }
  }

  Future<void> modifyPositionSlTp({
    required String token,
    required String accountId,
    required String positionId,
    required double stopLoss,
    required double takeProfit,
  }) async {
    await http.post(
      Uri.parse('$_clientBase/users/current/accounts/$accountId/trade'),
      headers: _headers(token),
      body: jsonEncode({
        'actionType': 'POSITION_MODIFY',
        'positionId': positionId,
        'stopLoss': stopLoss,
        'takeProfit': takeProfit,
      }),
    );
  }

  Future<void> closePosition({
    required String token,
    required String accountId,
    required String positionId,
  }) async {
    await http.post(
      Uri.parse('$_clientBase/users/current/accounts/$accountId/trade'),
      headers: _headers(token),
      body: jsonEncode({
        'actionType': 'POSITION_CLOSE_ID',
        'positionId': positionId,
      }),
    );
  }
}
