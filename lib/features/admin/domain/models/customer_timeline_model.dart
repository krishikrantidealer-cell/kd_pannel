class TimelineItem {
  final String id;
  final String type;
  final String title;
  final String subtitle;
  final DateTime? timestamp;
  final String agentName;
  final String? status;
  final String? recordingUrl;
  final String? mediaUrl;
  final Map<String, dynamic> details;

  const TimelineItem({
    required this.id,
    required this.type,
    required this.title,
    required this.subtitle,
    this.timestamp,
    this.agentName = 'System',
    this.status,
    this.recordingUrl,
    this.mediaUrl,
    this.details = const {},
  });

  factory TimelineItem.fromJson(Map<String, dynamic> json) {
    final rawTs = json['timestamp'];
    return TimelineItem(
      id: (json['id'] ?? '').toString(),
      type: (json['type'] ?? 'other').toString(),
      title: (json['title'] ?? 'Activity').toString(),
      subtitle: (json['subtitle'] ?? '').toString(),
      timestamp: rawTs != null ? DateTime.tryParse(rawTs.toString())?.toLocal() : null,
      agentName: (json['agentName'] ?? 'System').toString(),
      status: json['status']?.toString(),
      recordingUrl: json['recordingUrl']?.toString(),
      mediaUrl: json['mediaUrl']?.toString(),
      details: json['details'] is Map<String, dynamic>
          ? json['details'] as Map<String, dynamic>
          : const {},
    );
  }

  bool matchesQuery(String query) {
    if (query.isEmpty) return true;
    final q = query.toLowerCase();
    return title.toLowerCase().contains(q) ||
        subtitle.toLowerCase().contains(q) ||
        agentName.toLowerCase().contains(q) ||
        (status ?? '').toLowerCase().contains(q) ||
        type.toLowerCase().contains(q);
  }
}

class TimelineSummary {
  final String currentStage;
  final String salesStatus;
  final String kycStatus;
  final String? assignedAgentName;
  final TimelineItem? latestActivity;
  final Map<String, int> counts;

  const TimelineSummary({
    this.currentStage = 'New',
    this.salesStatus = 'prospect',
    this.kycStatus = 'pending',
    this.assignedAgentName,
    this.latestActivity,
    this.counts = const {},
  });

  factory TimelineSummary.fromJson(Map<String, dynamic> json) {
    final rawCounts = json['counts'] as Map<String, dynamic>? ?? const {};
    final parsedCounts = <String, int>{};
    rawCounts.forEach((key, value) {
      if (value is num) {
        parsedCounts[key] = value.toInt();
      }
    });

    final rawLatest = json['latestActivity'];
    return TimelineSummary(
      currentStage: (json['currentStage'] ?? 'New').toString(),
      salesStatus: (json['salesStatus'] ?? 'prospect').toString(),
      kycStatus: (json['kycStatus'] ?? 'pending').toString(),
      assignedAgentName: json['assignedAgentName']?.toString(),
      latestActivity: rawLatest is Map<String, dynamic>
          ? TimelineItem.fromJson(rawLatest)
          : null,
      counts: parsedCounts,
    );
  }
}

class CustomerTimelineData {
  final TimelineSummary summary;
  final List<TimelineItem> items;

  const CustomerTimelineData({
    required this.summary,
    required this.items,
  });

  factory CustomerTimelineData.fromJson(Map<String, dynamic> data) {
    final rawTimeline = data['timeline'] as List<dynamic>? ?? const [];
    final items = rawTimeline
        .whereType<Map<String, dynamic>>()
        .map(TimelineItem.fromJson)
        .toList();

    final rawSummary = data['summary'] as Map<String, dynamic>? ?? const {};
    return CustomerTimelineData(
      summary: TimelineSummary.fromJson(rawSummary),
      items: items,
    );
  }
}
