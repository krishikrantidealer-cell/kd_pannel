import 'dart:convert';
import 'package:kd_pannel/core/network/api_client.dart';
import 'package:kd_pannel/features/admin/domain/models/customer_timeline_model.dart';

class TimelineRepository {
  final ApiClient _apiClient;

  TimelineRepository({ApiClient? apiClient})
      : _apiClient = apiClient ?? ApiClient();

  Future<CustomerTimelineData> fetchTimeline({
    String? phone,
    String? userId,
  }) async {
    final params = <String>[];
    if (phone != null && phone.isNotEmpty) {
      params.add('phone=${Uri.encodeComponent(phone)}');
    }
    if (userId != null && userId.isNotEmpty) {
      params.add('userId=${Uri.encodeComponent(userId)}');
    }

    if (params.isEmpty) {
      throw Exception('Phone number or User ID is required to load timeline.');
    }

    final res = await _apiClient.get('/timeline?${params.join('&')}');
    final body = jsonDecode(res.body) as Map<String, dynamic>;

    if (res.statusCode != 200 || body['success'] != true) {
      throw Exception(
        body['message']?.toString() ?? 'Failed to load customer timeline',
      );
    }

    final data = body['data'] as Map<String, dynamic>? ?? const {};
    return CustomerTimelineData.fromJson(data);
  }
}
