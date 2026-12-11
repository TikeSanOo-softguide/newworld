import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/network/api_client.dart';
import '../../core/network/app_endpoints.dart';
import 'models/betting_report_models.dart';

class BettingReportRepository {
  BettingReportRepository({required this.api, required this.publicIpClient});

  final ApiClient api;
  final http.Client publicIpClient;

  Future<Map<String, dynamic>> getProfile(String token) {
    return api.getJson(AppEndpoints.memberProfile, token: token);
  }

  Future<BettingLedgerResponse> getLedger({
    required String token,
    required String startDate,
    required String endDate,
    required int page,
    required int limit,
  }) async {
    final response = await api.getJson(
      AppEndpoints.memberLedger,
      query: {
        'startDate': startDate,
        'endDate': endDate,
        'page': '$page',
        'limit': '$limit',
      },
      token: token,
    );
    if (response['success'] != true) {
      throw ApiException(
        statusCode: 400,
        message: response['message']?.toString() ?? '暂无投注记录',
      );
    }
    return BettingLedgerResponse.fromJson(response, fallbackPage: page);
  }

  Future<CommissionSettleResponse> settleCommission({
    required String token,
    required String csrfToken,
  }) async {
    final ipLocation = await getPublicIp();
    final response = await api.postJson(
      AppEndpoints.memberCommissionSettle,
      body: {'ip_location': ipLocation},
      token: token,
      csrfToken: csrfToken,
    );
    if (response['success'] != true) {
      throw ApiException(
        statusCode: 400,
        message: response['message']?.toString() ?? '结算失败',
      );
    }
    return CommissionSettleResponse.fromJson(response);
  }

  Future<String> getPublicIp() async {
    try {
      final response = await publicIpClient
          .get(Uri.parse('https://api.ipify.org?format=json'))
          .timeout(const Duration(seconds: 8));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return 'unknown';
      }
      final decoded = jsonDecode(response.body);
      if (decoded is Map && decoded['ip']?.toString().isNotEmpty == true) {
        return decoded['ip'].toString();
      }
    } catch (_) {
      return 'unknown';
    }
    return 'unknown';
  }
}
