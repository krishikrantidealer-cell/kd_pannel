import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:kd_pannel/app_theme.dart';
import 'package:kd_pannel/features/admin/domain/models/customer_timeline_model.dart';
import 'package:kd_pannel/features/admin/presentation/bloc/timeline_bloc.dart';
import 'package:kd_pannel/features/admin/presentation/bloc/timeline_event.dart';
import 'package:kd_pannel/features/admin/presentation/bloc/timeline_state.dart';

class CustomerTimelineWidget extends StatefulWidget {
  final String? phone;
  final String? userId;
  final String? customerName;
  final VoidCallback? onTriggerCall;

  const CustomerTimelineWidget({
    super.key,
    this.phone,
    this.userId,
    this.customerName,
    this.onTriggerCall,
  });

  @override
  State<CustomerTimelineWidget> createState() => _CustomerTimelineWidgetState();
}

class _CustomerTimelineWidgetState extends State<CustomerTimelineWidget> {
  late final TimelineBloc _bloc;
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _bloc = TimelineBloc()
      ..add(FetchTimelineEvent(phone: widget.phone, userId: widget.userId));
  }

  @override
  void didUpdateWidget(covariant CustomerTimelineWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.phone != widget.phone || oldWidget.userId != widget.userId) {
      _searchController.clear();
      _bloc.add(FetchTimelineEvent(phone: widget.phone, userId: widget.userId));
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _bloc.close();
    super.dispose();
  }

  Future<void> _openExternalUrl(String url) async {
    if (url.isEmpty) return;
    final uri = Uri.tryParse(url);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Color _getItemColor(String type) {
    switch (type) {
      case 'stage':
      case 'lifecycle':
        return const Color(0xFF16A34A); // Green
      case 'status_change':
        return const Color(0xFFD97706); // Amber-Orange
      case 'assignment':
        return const Color(0xFF4F46E5); // Indigo
      case 'call':
        return const Color(0xFF2563EB); // Blue
      case 'whatsapp':
        return const Color(0xFF008069); // WhatsApp Green
      case 'order':
        return const Color(0xFF9333EA); // Purple
      case 'estimate':
        return const Color(0xFF0D9488); // Teal
      case 'note':
        return const Color(0xFFF59E0B); // Amber
      case 'telemetry':
        return const Color(0xFF06B6D4); // Cyan
      default:
        return const Color(0xFF64748B);
    }
  }

  IconData _getItemIcon(String type) {
    switch (type) {
      case 'stage':
        return Icons.flag_rounded;
      case 'lifecycle':
        return Icons.person_add_alt_1_rounded;
      case 'status_change':
        return Icons.sync_alt_rounded;
      case 'assignment':
        return Icons.support_agent_rounded;
      case 'call':
        return Icons.phone_in_talk_rounded;
      case 'whatsapp':
        return Icons.chat_rounded;
      case 'order':
        return Icons.shopping_bag_rounded;
      case 'estimate':
        return Icons.request_quote_rounded;
      case 'note':
        return Icons.edit_note_rounded;
      case 'telemetry':
        return Icons.touch_app_rounded;
      default:
        return Icons.event_note_rounded;
    }
  }

  String _typeLabel(String type) {
    switch (type) {
      case 'stage':
        return 'STAGE';
      case 'lifecycle':
        return 'CREATED';
      case 'status_change':
        return 'STATUS';
      case 'assignment':
        return 'AGENT';
      case 'call':
        return 'CALL';
      case 'whatsapp':
        return 'WHATSAPP';
      case 'order':
        return 'ORDER';
      case 'estimate':
        return 'ESTIMATE';
      case 'note':
        return 'NOTE';
      case 'telemetry':
        return 'APP';
      default:
        return type.toUpperCase();
    }
  }

  String _formatRelative(DateTime? dt) {
    if (dt == null) return '';
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return DateFormat('dd MMM yyyy').format(dt);
  }

  String _dateBucketLabel(DateTime? dt) {
    if (dt == null) return 'Earlier';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final itemDay = DateTime(dt.year, dt.month, dt.day);
    final diffDays = today.difference(itemDay).inDays;
    if (diffDays == 0) return 'Today';
    if (diffDays == 1) return 'Yesterday';
    return DateFormat('dd MMM yyyy').format(dt);
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider.value(
      value: _bloc,
      child: BlocBuilder<TimelineBloc, TimelineState>(
        builder: (context, state) {
          if (state is TimelineInitial || state is TimelineLoading) {
            return const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: CircularProgressIndicator()),
            );
          }

          if (state is TimelineError) {
            return Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.red.shade200),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.error_outline_rounded, size: 36, color: Colors.red.shade400),
                  const SizedBox(height: 8),
                  Text(
                    'Unable to load 360° Timeline',
                    style: GoogleFonts.outfit(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: Colors.red.shade900,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    state.message,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.outfit(fontSize: 12, color: Colors.red.shade700),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: () => _bloc.add(
                      FetchTimelineEvent(phone: widget.phone, userId: widget.userId),
                    ),
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text('Retry'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red.shade600,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ],
              ),
            );
          }

          final loaded = state as TimelineLoaded;
          final items = loaded.filteredItems;
          final summary = loaded.data.summary;

          return Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.grey.shade200),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildExecutiveSnapshot(summary, loaded.isRefreshing),
                const Divider(height: 1),
                _buildSearchAndFilters(summary, loaded),
                const Divider(height: 1),
                if (items.isEmpty)
                  _buildEmptyState(loaded)
                else
                  _buildGroupedTimelineList(items),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildExecutiveSnapshot(TimelineSummary summary, bool isRefreshing) {
    final latest = summary.latestActivity;
    final latestColor = latest != null ? _getItemColor(latest.type) : AppTheme.primaryColor;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.primaryColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.timeline_rounded, color: AppTheme.primaryColor, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '360° Lifecycle & Activity Timeline',
                      style: GoogleFonts.outfit(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    Text(
                      'Real-time trace of stage milestones, status changes, calls, WhatsApp & orders',
                      style: GoogleFonts.outfit(fontSize: 12, color: AppTheme.textSecondary),
                    ),
                  ],
                ),
              ),
              if (widget.onTriggerCall != null) ...[
                OutlinedButton.icon(
                  onPressed: widget.onTriggerCall,
                  icon: const Icon(Icons.call_outlined, size: 15),
                  label: const Text('Call'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.primaryColor,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              IconButton(
                tooltip: 'Refresh Timeline',
                onPressed: isRefreshing
                    ? null
                    : () => _bloc.add(const RefreshTimelineEvent()),
                icon: isRefreshing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_rounded, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _statusPill(
                label: 'Stage',
                value: summary.currentStage,
                color: const Color(0xFF15803D),
              ),
              _statusPill(
                label: 'Sales Status',
                value: summary.salesStatus,
                color: const Color(0xFFD97706),
              ),
              _statusPill(
                label: 'KYC',
                value: summary.kycStatus.toUpperCase(),
                color: summary.kycStatus.toLowerCase() == 'verified'
                    ? const Color(0xFF16A34A)
                    : const Color(0xFF2563EB),
              ),
              _statusPill(
                label: 'Agent',
                value: (summary.assignedAgentName != null &&
                        summary.assignedAgentName!.isNotEmpty)
                    ? summary.assignedAgentName!
                    : 'Unassigned',
                color: const Color(0xFF4F46E5),
              ),
            ],
          ),
          if (latest != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: latestColor.withValues(alpha: 0.3)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: latestColor.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(_getItemIcon(latest.type), size: 16, color: latestColor),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: latestColor.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                'LATEST ACTIVITY',
                                style: GoogleFonts.outfit(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                  color: latestColor,
                                ),
                              ),
                            ),
                            const Spacer(),
                            Text(
                              _formatRelative(latest.timestamp),
                              style: GoogleFonts.outfit(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          latest.title,
                          style: GoogleFonts.outfit(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        if (latest.subtitle.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            latest.subtitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.outfit(
                              fontSize: 12,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ],
                        const SizedBox(height: 4),
                        Text(
                          'By ${latest.agentName}${latest.timestamp != null ? ' • ${DateFormat('dd MMM, hh:mm a').format(latest.timestamp!)}' : ''}',
                          style: GoogleFonts.outfit(
                            fontSize: 11,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _statusPill({
    required String label,
    required String value,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$label: ',
            style: GoogleFonts.outfit(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: AppTheme.textSecondary,
            ),
          ),
          Text(
            value,
            style: GoogleFonts.outfit(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchAndFilters(TimelineSummary summary, TimelineLoaded state) {
    final counts = summary.counts;
    final filterDefs = <Map<String, String>>[
      {'key': 'all', 'label': 'All'},
      {'key': 'stage', 'label': 'Stages'},
      {'key': 'status_change', 'label': 'Status'},
      {'key': 'assignment', 'label': 'Assignments'},
      {'key': 'call', 'label': 'Calls'},
      {'key': 'whatsapp', 'label': 'WhatsApp'},
      {'key': 'order', 'label': 'Orders'},
      {'key': 'estimate', 'label': 'Estimates'},
      {'key': 'note', 'label': 'Notes'},
      {'key': 'telemetry', 'label': 'App Events'},
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _searchController,
            onChanged: (q) => _bloc.add(SearchTimelineEvent(q)),
            decoration: InputDecoration(
              hintText: 'Search timeline (status, agent, note, call, order...)',
              hintStyle: GoogleFonts.outfit(fontSize: 12.5, color: Colors.grey.shade500),
              prefixIcon: const Icon(Icons.search_rounded, size: 18),
              suffixIcon: state.searchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear_rounded, size: 16),
                      onPressed: () {
                        _searchController.clear();
                        _bloc.add(const SearchTimelineEvent(''));
                      },
                    )
                  : null,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: Colors.grey.shade300),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: Colors.grey.shade300),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: filterDefs.map((f) {
                final key = f['key']!;
                final label = f['label']!;
                final count = key == 'all'
                    ? (counts['total'] ?? state.data.items.length)
                    : (counts[key] ?? 0);
                final isSelected = state.selectedType == key;

                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    selected: isSelected,
                    label: Text(
                      '$label ($count)',
                      style: GoogleFonts.outfit(
                        fontSize: 11.5,
                        fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                        color: isSelected ? AppTheme.primaryColor : AppTheme.textPrimary,
                      ),
                    ),
                    backgroundColor: Colors.grey.shade100,
                    selectedColor: AppTheme.primaryColor.withValues(alpha: 0.14),
                    checkmarkColor: AppTheme.primaryColor,
                    side: BorderSide(
                      color: isSelected ? AppTheme.primaryColor : Colors.grey.shade300,
                    ),
                    onSelected: (_) => _bloc.add(FilterTimelineTypeEvent(key)),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(TimelineLoaded state) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 42, horizontal: 16),
      child: Column(
        children: [
          Icon(Icons.history_toggle_off_rounded, size: 42, color: Colors.grey.shade400),
          const SizedBox(height: 8),
          Text(
            state.selectedType == 'all' && state.searchQuery.isEmpty
                ? 'No timeline activity recorded yet'
                : 'No matching timeline events',
            style: GoogleFonts.outfit(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppTheme.textSecondary,
            ),
          ),
          if (state.selectedType != 'all' || state.searchQuery.isNotEmpty) ...[
            const SizedBox(height: 8),
            TextButton(
              onPressed: () {
                _searchController.clear();
                _bloc.add(const FilterTimelineTypeEvent('all'));
                _bloc.add(const SearchTimelineEvent(''));
              },
              child: const Text('Clear filters'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildGroupedTimelineList(List<TimelineItem> items) {
    final grouped = <String, List<TimelineItem>>{};
    for (final item in items) {
      final bucket = _dateBucketLabel(item.timestamp);
      grouped.putIfAbsent(bucket, () => []).add(item);
    }

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: grouped.entries.map((entry) {
          final bucketTitle = entry.key;
          final bucketItems = entry.value;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 10, top: 4),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: Colors.grey.shade300),
                      ),
                      child: Text(
                        '$bucketTitle (${bucketItems.length})',
                        style: GoogleFonts.outfit(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Divider(color: Colors.grey.shade200)),
                  ],
                ),
              ),
              ...List.generate(bucketItems.length, (idx) {
                final item = bucketItems[idx];
                final isLast = idx == bucketItems.length - 1;
                return _buildTimelineRow(item, isLast: isLast);
              }),
              const SizedBox(height: 8),
            ],
          );
        }).toList(),
      ),
    );
  }

  Widget _buildTimelineRow(TimelineItem item, {required bool isLast}) {
    final color = _getItemColor(item.type);
    final icon = _getItemIcon(item.type);
    final timeStr = item.timestamp != null
        ? DateFormat('hh:mm a').format(item.timestamp!)
        : '';

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 34,
            child: Column(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                    border: Border.all(color: color.withValues(alpha: 0.4), width: 1.5),
                  ),
                  child: Icon(icon, size: 15, color: color),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 3),
                      color: Colors.grey.shade200,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          _typeLabel(item.type),
                          style: GoogleFonts.outfit(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            color: color,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          item.title,
                          style: GoogleFonts.outfit(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ),
                      if (timeStr.isNotEmpty)
                        Text(
                          timeStr,
                          style: GoogleFonts.outfit(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Colors.grey.shade600,
                          ),
                        ),
                    ],
                  ),
                  if (item.subtitle.isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Text(
                      item.subtitle,
                      style: GoogleFonts.outfit(
                        fontSize: 12.5,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      Icon(Icons.person_outline_rounded, size: 13, color: Colors.grey.shade500),
                      const SizedBox(width: 4),
                      Text(
                        item.agentName,
                        style: GoogleFonts.outfit(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.grey.shade700,
                        ),
                      ),
                      const Spacer(),
                      if (item.recordingUrl != null && item.recordingUrl!.isNotEmpty)
                        TextButton.icon(
                          onPressed: () => _openExternalUrl(item.recordingUrl!),
                          icon: const Icon(Icons.play_circle_outline_rounded, size: 16),
                          label: const Text('Play Recording'),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                        ),
                      if (item.mediaUrl != null && item.mediaUrl!.isNotEmpty)
                        TextButton.icon(
                          onPressed: () => _openExternalUrl(item.mediaUrl!),
                          icon: const Icon(Icons.attachment_rounded, size: 16),
                          label: const Text('View Media'),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
