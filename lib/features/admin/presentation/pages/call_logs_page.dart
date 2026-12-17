import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:web/web.dart' as web;
import 'package:syncfusion_flutter_datepicker/datepicker.dart';
import 'package:kd_pannel/app_theme.dart';
import 'package:kd_pannel/core/auth/auth_service.dart';
import 'package:kd_pannel/core/network/api_client.dart';
import 'package:kd_pannel/features/admin/presentation/bloc/call_logs_bloc.dart';
import 'package:kd_pannel/features/admin/presentation/bloc/call_logs_event.dart';
import 'package:kd_pannel/features/admin/presentation/bloc/call_logs_state.dart';
import 'package:kd_pannel/features/admin/presentation/widgets/call_disposition_dialog.dart';
import 'package:kd_pannel/features/admin/presentation/widgets/telephony_leaderboard_widget.dart';
import 'package:kd_pannel/features/admin/presentation/widgets/follow_ups_attention_banner.dart';

class CallLogsPage extends StatefulWidget {
  const CallLogsPage({super.key});

  @override
  State<CallLogsPage> createState() => _CallLogsPageState();
}

class _CallLogsPageState extends State<CallLogsPage> {
  final TextEditingController _searchController = TextEditingController();
  Timer? _searchDebounce;
  final Set<String> _selectedLogIds = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<CallLogsBloc>().add(const FetchCallLogsEvent(page: 1, timeframe: 'Today'));
      context.read<CallLogsBloc>().add(const FetchFollowUpsEvent());
    });
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  DateTime _parseLogDate(dynamic log) {
    if (log is! Map) return DateTime.fromMillisecondsSinceEpoch(0);
    final createdAt = log['createdAt'];
    if (createdAt != null) {
      if (createdAt is DateTime) return createdAt;
      final numVal = num.tryParse(createdAt.toString());
      if (numVal != null && numVal > 0) {
        final ms = numVal > 1e11 ? numVal.toInt() : (numVal * 1000).toInt();
        return DateTime.fromMillisecondsSinceEpoch(ms);
      }
      final parsed = DateTime.tryParse(createdAt.toString());
      if (parsed != null) return parsed;
    }
    final metadata = log['metadata'];
    if (metadata is Map) {
      final startTime = metadata['start_time'] ?? metadata['started_at'] ?? metadata['created_at'] ?? metadata['date_time'];
      if (startTime != null) {
        final numVal = num.tryParse(startTime.toString());
        if (numVal != null && numVal > 0) {
          final ms = numVal > 1e11 ? numVal.toInt() : (numVal * 1000).toInt();
          return DateTime.fromMillisecondsSinceEpoch(ms);
        }
        final parsed = DateTime.tryParse(startTime.toString());
        if (parsed != null) return parsed;
      }
    }
    final updatedAt = log['updatedAt'];
    if (updatedAt != null) {
      final parsed = DateTime.tryParse(updatedAt.toString());
      if (parsed != null) return parsed;
    }
    return DateTime.fromMillisecondsSinceEpoch(0);
  }

  List<dynamic> _sortLogsDescending(List<dynamic> rawLogs) {
    final sorted = List<dynamic>.from(rawLogs);
    sorted.sort((a, b) {
      final dateA = _parseLogDate(a);
      final dateB = _parseLogDate(b);
      final comp = dateB.compareTo(dateA); // Newest first (descending)
      if (comp != 0) return comp;
      final idA = (a is Map ? (a['_id'] ?? a['callId'] ?? '') : '').toString();
      final idB = (b is Map ? (b['_id'] ?? b['callId'] ?? '') : '').toString();
      return idB.compareTo(idA);
    });
    return sorted;
  }

  void _exportToCsv(List<dynamic> rawLogs) async {
    final logs = _sortLogsDescending(rawLogs);
    if (logs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No call logs available to export')),
      );
      return;
    }

    final StringBuffer csv = StringBuffer();
    csv.writeln('Date,Direction,Customer Name,Customer Phone,Sales Agent,Status,Duration (Seconds),Disposition,Follow Up Date,ACW Notes,Recording URL');

    for (final log in logs) {
      final contact = log['contactId'];
      final contactName = (contact is Map ? contact['name'] : '')?.toString().replaceAll(',', ' ') ?? '';
      final customerPhone = (log['customerPhone'] ?? '').toString();
      final agent = log['agentId'];
      final agentName = (agent is Map ? '${agent['firstName'] ?? ''} ${agent['lastName'] ?? ''}'.trim() : '').replaceAll(',', ' ');
      final direction = (log['direction'] ?? log['type'] ?? 'outbound').toString();
      final status = (log['status'] ?? '').toString();
      final duration = (log['durationSeconds'] ?? 0).toString();
      final userDisposition = (log['userDisposition'] ?? '').toString().replaceAll(',', ' ');
      final followUpDate = (log['followUpDate'] ?? '').toString();
      final notes = (log['notes'] ?? '').toString().replaceAll('\n', ' ').replaceAll(',', ' ');
      final recordingUrl = (log['recordingUrl'] ?? '').toString();
      final createdAt = (log['createdAt'] ?? '').toString();

      csv.writeln('"$createdAt","$direction","$contactName","$customerPhone","$agentName","$status","$duration","$userDisposition","$followUpDate","$notes","$recordingUrl"');
    }

    try {
      if (kIsWeb) {
        final blob = web.Blob([csv.toString().toJS].toJS, web.BlobPropertyBag(type: 'text/csv;charset=utf-8'));
        final url = web.URL.createObjectURL(blob);
        final anchor = web.HTMLAnchorElement()
          ..href = url
          ..download = 'call_logs_${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}.csv';
        web.document.body?.appendChild(anchor);
        anchor.click();
        anchor.remove();
        web.URL.revokeObjectURL(url);
        
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Call logs CSV downloaded successfully!'), backgroundColor: Color(0xFF008069)),
          );
        }
      } else {
        final bytes = utf8.encode(csv.toString());
        final base64Csv = base64Encode(bytes);
        final uri = Uri.parse('data:text/csv;base64,$base64Csv');
        if (await canLaunchUrl(uri)) {
          await launchUrl(uri);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Call logs exported successfully!'), backgroundColor: Color(0xFF008069)),
            );
          }
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to export CSV: $e')),
        );
      }
    }
  }

  String _getRangeDisplay(CallLogsState state) {
    if (state.startDate != null && state.endDate != null) {
      final start = DateTime.tryParse(state.startDate!);
      final end = DateTime.tryParse(state.endDate!);
      if (start != null && end != null) {
        final months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
        if (start.year == end.year && start.month == end.month && start.day == end.day) {
          return '${start.day} ${months[start.month - 1]}';
        }
        return '${start.day} ${months[start.month - 1]} - ${end.day} ${months[end.month - 1]}';
      }
    }
    if (state.selectedTimeframe.isNotEmpty) {
      return state.selectedTimeframe;
    }
    return 'Today';
  }

  void _showSyncfusionDatePicker(CallLogsState state) {
    PickerDateRange? initialRange;
    if (state.startDate != null && state.endDate != null) {
      final s = DateTime.tryParse(state.startDate!);
      final e = DateTime.tryParse(state.endDate!);
      if (s != null && e != null) {
        initialRange = PickerDateRange(s, e);
      }
    }

    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Select Custom Date Range',
          style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
        ),
        content: SizedBox(
          height: 380,
          width: 340,
          child: SfDateRangePicker(
            backgroundColor: Colors.white,
            selectionMode: DateRangePickerSelectionMode.range,
            showActionButtons: true,
            confirmText: 'Apply Range',
            cancelText: 'Cancel',
            selectionShape: DateRangePickerSelectionShape.rectangle,
            rangeSelectionColor: const Color(0xFF008069).withValues(alpha: 0.12),
            startRangeSelectionColor: const Color(0xFF008069),
            endRangeSelectionColor: const Color(0xFF008069),
            todayHighlightColor: const Color(0xFF008069),
            initialSelectedRange: initialRange,
            onSubmit: (Object? val) {
              if (val is PickerDateRange && val.startDate != null) {
                final start = val.startDate!;
                final end = val.endDate ?? val.startDate!;
                final startStr = DateFormat('yyyy-MM-dd').format(start);
                final endStr = DateFormat('yyyy-MM-dd').format(end);

                context.read<CallLogsBloc>().add(
                  FetchCallLogsEvent(
                    startDate: startStr,
                    endDate: endStr,
                    timeframe: '',
                    type: state.selectedType,
                    status: state.selectedStatus,
                    agentId: state.selectedAgentId,
                    search: state.searchQuery,
                    page: 1,
                  ),
                );
                Navigator.pop(dialogCtx);
              }
            },
            onCancel: () => Navigator.pop(dialogCtx),
          ),
        ),
      ),
    );
  }

  Widget _buildTimeframeRow(bool isMobile, CallLogsState state, List<String> options) {
    return Container(
      height: 42,
      width: isMobile ? null : 180,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: isMobile ? MainAxisSize.max : MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: () => _showSyncfusionDatePicker(state),
            child: const MouseRegion(
              cursor: SystemMouseCursors.click,
              child: Icon(
                Icons.calendar_month_outlined,
                size: 18,
                color: AppTheme.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            width: 1,
            height: 18,
            color: AppTheme.borderColor,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: null,
                isExpanded: true,
                isDense: true,
                padding: EdgeInsets.zero,
                hint: Text(
                  _getRangeDisplay(state),
                  style: GoogleFonts.outfit(
                    fontSize: 13,
                    color: AppTheme.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                icon: const Icon(
                  Icons.keyboard_arrow_down,
                  size: 18,
                  color: AppTheme.textSecondary,
                ),
                onChanged: (String? newValue) {
                  if (newValue != null) {
                    context.read<CallLogsBloc>().add(
                      FetchCallLogsEvent(
                        timeframe: newValue,
                        startDate: null,
                        endDate: null,
                        type: state.selectedType,
                        status: state.selectedStatus,
                        agentId: state.selectedAgentId,
                        search: state.searchQuery,
                        page: 1,
                      ),
                    );
                  }
                },
                items: options
                    .map<DropdownMenuItem<String>>(
                      (String value) => DropdownMenuItem<String>(
                        value: value,
                        child: Text(
                          value,
                          style: GoogleFonts.outfit(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExportInfoRow(String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 105,
          child: Text(
            label,
            style: GoogleFonts.outfit(fontSize: 12, fontWeight: FontWeight.w600, color: const Color(0xFF64748B)),
          ),
        ),
        const Text(': ', style: TextStyle(color: Color(0xFF94A3B8))),
        Expanded(
          child: Text(
            value,
            style: GoogleFonts.outfit(fontSize: 12.5, fontWeight: FontWeight.w700, color: const Color(0xFF0F172A)),
          ),
        ),
      ],
    );
  }

  void _confirmExportReport(BuildContext context, {required String reportType}) {
    final isShiftSummary = reportType == 'agent_summary';
    final state = context.read<CallLogsBloc>().state;
    final timeframeDisplay = state.selectedTimeframe.isNotEmpty
        ? state.selectedTimeframe
        : _getRangeDisplay(state);

    String agentDisplay = 'All Active Sales Agents';
    if (state.selectedAgentId != null && state.selectedAgentId!.isNotEmpty && state.selectedAgentId != 'all') {
      final match = state.salesAgents.firstWhere(
        (a) => (a['_id']?.toString() == state.selectedAgentId || a['companyId']?.toString() == state.selectedAgentId),
        orElse: () => null,
      );
      if (match != null && match is Map) {
        agentDisplay = match['name'] ?? match['firstName'] ?? 'Selected Agent';
      }
    } else if (state.salesAgents.isNotEmpty) {
      agentDisplay = 'All Sales Agents (${state.salesAgents.length})';
    }

    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        backgroundColor: Colors.white,
        titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
        contentPadding: const EdgeInsets.symmetric(horizontal: 24),
        actionsPadding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF008069).withValues(alpha: 0.1),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFF008069).withValues(alpha: 0.2)),
              ),
              child: const Icon(Icons.file_download_outlined, color: Color(0xFF008069), size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    isShiftSummary ? 'Export Shift Performance Report' : 'Export Call Detail Records (CDR)',
                    style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 17, color: const Color(0xFF0F172A)),
                  ),
                  Text(
                    'Generate and download formatted CSV report',
                    style: GoogleFonts.outfit(fontSize: 12, color: const Color(0xFF64748B)),
                  ),
                ],
              ),
            ),
          ],
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  children: [
                    _buildExportInfoRow('Report Type', isShiftSummary ? 'Agent Shift Performance Matrix' : 'Call Detail Records (CDR)'),
                    const SizedBox(height: 8),
                    _buildExportInfoRow('Timeframe', timeframeDisplay),
                    const SizedBox(height: 8),
                    _buildExportInfoRow('Agents Scope', agentDisplay),
                    const SizedBox(height: 8),
                    _buildExportInfoRow('File Format', 'CSV (Excel & Google Sheets Compatible)'),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text(
                isShiftSummary
                    ? 'Includes total dials, connect rates, talk time, average handle time (AHT), shift window (start/end), and unique leads reached per agent.'
                    : 'Exports full call records with audio recording links, customer phone numbers, call disposition, ACW notes, and durations.',
                style: GoogleFonts.outfit(fontSize: 12.5, color: const Color(0xFF64748B), height: 1.4),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            ),
            child: Text('Cancel', style: GoogleFonts.outfit(color: const Color(0xFF64748B), fontWeight: FontWeight.w600)),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.pop(dialogCtx);
              _exportFromBackend(reportType: reportType);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF008069),
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            icon: const Icon(Icons.download_rounded, size: 16),
            label: Text(
              'Download CSV',
              style: GoogleFonts.outfit(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _exportFromBackend({required String reportType}) async {
    final state = context.read<CallLogsBloc>().state;
    final queryParams = <String, String>{
      'reportType': reportType,
    };
    if (state.selectedTimeframe.isNotEmpty) {
      queryParams['timeframe'] = state.selectedTimeframe;
    }
    if (state.startDate != null && state.startDate!.isNotEmpty) {
      queryParams['startDate'] = state.startDate!;
    }
    if (state.endDate != null && state.endDate!.isNotEmpty) {
      queryParams['endDate'] = state.endDate!;
    }
    if (state.selectedType != 'all') {
      queryParams['type'] = state.selectedType;
    }
    if (state.selectedStatus != 'all') {
      queryParams['status'] = state.selectedStatus;
    }
    if (state.selectedAgentId != null && state.selectedAgentId!.isNotEmpty && state.selectedAgentId != 'all') {
      queryParams['agentId'] = state.selectedAgentId!;
    }
    if (state.searchQuery.isNotEmpty) {
      queryParams['search'] = state.searchQuery;
    }

    final uri = Uri(path: '/calls/logs/export', queryParameters: queryParams);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
              ),
              const SizedBox(width: 10),
              Text('Generating ${reportType == 'agent_summary' ? 'Agent Shift Summary' : 'Call Detail Records'} CSV...'),
            ],
          ),
          duration: const Duration(seconds: 3),
          backgroundColor: const Color(0xFF0F172A),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }

    try {
      final res = await ApiClient().get(uri.toString());
      if (res.statusCode == 200 && res.body.isNotEmpty) {
        final filename = reportType == 'agent_summary'
            ? 'agent_shift_summary_${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}.csv'
            : 'call_records_${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}.csv';

        if (kIsWeb) {
          final blob = web.Blob([res.body.toJS].toJS, web.BlobPropertyBag(type: 'text/csv;charset=utf-8'));
          final url = web.URL.createObjectURL(blob);
          final anchor = web.HTMLAnchorElement()
            ..href = url
            ..download = filename;
          web.document.body?.appendChild(anchor);
          anchor.click();
          anchor.remove();
          web.URL.revokeObjectURL(url);
        } else {
          final bytes = utf8.encode(res.body);
          final base64Csv = base64Encode(bytes);
          final launchUri = Uri.parse('data:text/csv;base64,$base64Csv');
          if (await canLaunchUrl(launchUri)) {
            await launchUrl(launchUri);
          }
        }

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${reportType == 'agent_summary' ? 'Agent Shift Summary' : 'Call Records'} CSV downloaded successfully!'),
              backgroundColor: const Color(0xFF008069),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } else {
        throw Exception('Server returned ${res.statusCode}');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to export CSV: $e'),
            backgroundColor: const Color(0xFFDC2626),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  void _openMyOperatorRecording(dynamic log) async {
    String recordingUrl = (log['recordingUrl'] ?? '').toString().trim();
    final logId = log['_id']?.toString() ?? log['callId']?.toString() ?? '';
    final status = (log['status'] ?? '').toString().toLowerCase();

    // Missed or unanswered calls don't have voice audio recordings
    if (recordingUrl.isEmpty && (status == 'missed' || status == 'failed' || status == 'rejected' || status == 'cancelled')) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No recording is available for missed or unanswered calls.'),
            backgroundColor: Color(0xFFE11D48),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }

    // If recordingUrl is not an S3 direct CDN link, resolve via backend
    final isDirectPlayableLink = recordingUrl.contains('amazonaws.com') || recordingUrl.contains('s3.') || recordingUrl.endsWith('.mp3');

    if (!isDirectPlayableLink && logId.isNotEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Row(
              children: [
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                ),
                SizedBox(width: 10),
                Text('Fetching direct audio recording...'),
              ],
            ),
            duration: Duration(seconds: 2),
            backgroundColor: Color(0xFF0F172A),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }

      try {
        final res = await ApiClient().get('/calls/recordings/$logId/url');
        if (res.statusCode == 200) {
          final body = jsonDecode(res.body);
          if (body['success'] == true && body['data']?['recordingUrl'] != null) {
            final fetched = body['data']['recordingUrl'].toString();
            if (fetched.contains('amazonaws.com') || fetched.contains('s3.') || fetched.endsWith('.mp3')) {
              recordingUrl = fetched;
              if (log is Map) {
                log['recordingUrl'] = recordingUrl;
              }
            }
          }
        }
      } catch (_) {}
    }

    final isValidStream = recordingUrl.contains('amazonaws.com') || recordingUrl.contains('s3.') || recordingUrl.endsWith('.mp3');

    if (isValidStream && (recordingUrl.startsWith('http://') || recordingUrl.startsWith('https://'))) {
      try {
        final uri = Uri.parse(recordingUrl);
        if (await canLaunchUrl(uri)) {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
        } else if (kIsWeb) {
          web.window.open(recordingUrl, '_blank');
        }
      } catch (_) {
        if (kIsWeb) {
          web.window.open(recordingUrl, '_blank');
        }
      }
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Recording is still processing on MyOperator switch. Please check back shortly.'),
            backgroundColor: Color(0xFF64748B),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  String _normalizePhone10(String raw) {
    var d = raw.replaceAll(RegExp(r'\D'), '');
    if (d.length > 10 && d.startsWith('91')) {
      d = d.substring(2);
    }
    d = d.replaceFirst(RegExp(r'^0+'), '');
    if (d.length > 10 && d.startsWith('91')) {
      d = d.substring(2);
    }
    return d;
  }

  void _openDispositionDialog(dynamic callLog) {
    final logId = callLog['_id']?.toString() ?? '';
    final contact = callLog['contactId'];
    final rawPhone = (callLog['customerPhone'] ??
        callLog['metadata']?['customer_identifier'] ??
        callLog['metadata']?['payload']?['customer_identifier'] ??
        (contact is Map ? contact['phone'] : null) ??
        '').toString();
    final phone = rawPhone == 'Unknown' ? '' : _normalizePhone10(rawPhone);
    final name = contact is Map ? contact['name']?.toString() : null;
    final initialDisposition = callLog['userDisposition']?.toString();
    final initialNotes = callLog['notes']?.toString();
    final initialFollowUpNote = callLog['followUpNote']?.toString();
    DateTime? initialFollowUpDate;
    if (callLog['followUpDate'] != null) {
      try {
        initialFollowUpDate = DateTime.tryParse(callLog['followUpDate'].toString())?.toLocal();
      } catch (_) {}
    }

    final initialTaskReminderTitle = callLog['taskReminderTitle']?.toString();
    final initialTaskReminderNote = callLog['taskReminderNote']?.toString();
    DateTime? initialTaskReminderDate;
    if (callLog['taskReminderDate'] != null) {
      try {
        initialTaskReminderDate = DateTime.tryParse(callLog['taskReminderDate'].toString())?.toLocal();
      } catch (_) {}
    }

    showDialog(
      context: context,
      builder: (dialogCtx) => CallDispositionDialog(
        callLogId: logId,
        customerPhone: phone,
        customerName: name,
        initialDisposition: initialDisposition,
        initialFollowUpDate: initialFollowUpDate,
        initialFollowUpNote: initialFollowUpNote,
        initialNotes: initialNotes,
        initialTaskReminderDate: initialTaskReminderDate,
        initialTaskReminderTitle: initialTaskReminderTitle,
        initialTaskReminderNote: initialTaskReminderNote,
        onSave: (disposition, followUpDate, followUpNote, notes, {taskReminderDate, taskReminderTitle, taskReminderNote}) {
          context.read<CallLogsBloc>().add(SaveCallDispositionEvent(
            callLogId: logId,
            userDisposition: disposition,
            followUpDate: followUpDate,
            followUpNote: followUpNote,
            notes: notes,
            taskReminderDate: taskReminderDate,
            taskReminderTitle: taskReminderTitle,
            taskReminderNote: taskReminderNote,
          ));
        },
        onOpenEstimate: () {
          Navigator.pushNamed(context, '/sales/estimates');
        },
        onOpenWhatsApp: () {
          Navigator.pushNamed(context, '/support', arguments: {
            'phone': phone,
            'name': name ?? 'Customer',
          });
        },
      ),
    );
  }

  void _confirmDeleteLog(BuildContext context, String callLogId, String displayName) {
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        backgroundColor: Colors.white,
        titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
        contentPadding: const EdgeInsets.symmetric(horizontal: 24),
        actionsPadding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFFECACA)),
              ),
              child: const Icon(Icons.delete_outline_rounded, color: Color(0xFFDC2626), size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Delete Call Record',
                    style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 18, color: const Color(0xFF0F172A)),
                  ),
                  Text(
                    'Remove record from active CRM view',
                    style: GoogleFonts.outfit(fontSize: 12, color: const Color(0xFF64748B)),
                  ),
                ],
              ),
            ),
          ],
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.person_outline_rounded, size: 18, color: Color(0xFF008069)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Target Contact: $displayName',
                        style: GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Are you sure you want to delete this call log? It will be removed from your dashboard and shift metrics.',
                style: GoogleFonts.outfit(fontSize: 13, color: const Color(0xFF64748B), height: 1.4),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            ),
            child: Text('Cancel', style: GoogleFonts.outfit(color: const Color(0xFF64748B), fontWeight: FontWeight.w600)),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.pop(dialogCtx);
              context.read<CallLogsBloc>().add(DeleteCallLogEvent(callLogId));
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Call record deleted successfully'),
                  backgroundColor: Color(0xFF008069),
                  duration: Duration(seconds: 2),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            icon: const Icon(Icons.delete_outline_rounded, size: 16),
            label: Text('Delete Record', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _confirmBulkDelete(BuildContext context) {
    if (_selectedLogIds.isEmpty) return;
    final count = _selectedLogIds.length;
    bool isConfirmed = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            backgroundColor: Colors.white,
            titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
            contentPadding: const EdgeInsets.symmetric(horizontal: 24),
            actionsPadding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF2F2),
                    shape: BoxShape.circle,
                    border: Border.all(color: const Color(0xFFFECACA)),
                  ),
                  child: const Icon(Icons.delete_sweep_rounded, color: Color(0xFFDC2626), size: 22),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Delete $count Selected Record${count > 1 ? 's' : ''}?',
                        style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 18, color: const Color(0xFF0F172A)),
                      ),
                      Text(
                        'Batch deletion • Admin authorization required',
                        style: GoogleFonts.outfit(fontSize: 12, color: const Color(0xFFDC2626), fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline_rounded, size: 18, color: Color(0xFF64748B)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'You have selected $count call record(s) to remove from your active CRM dashboard.',
                            style: GoogleFonts.outfit(fontSize: 13, color: const Color(0xFF334155), height: 1.4),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Are you sure you want to permanently delete these selected records? Shift metrics and leaderboard will recalculate automatically.',
                    style: GoogleFonts.outfit(fontSize: 13, color: const Color(0xFF64748B), height: 1.4),
                  ),
                  const SizedBox(height: 16),
                  InkWell(
                    onTap: () {
                      setDialogState(() {
                        isConfirmed = !isConfirmed;
                      });
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Checkbox(
                            value: isConfirmed,
                            activeColor: const Color(0xFFDC2626),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                            onChanged: (val) {
                              setDialogState(() {
                                isConfirmed = val ?? false;
                              });
                            },
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'I confirm deleting $count selected record(s)',
                              style: GoogleFonts.outfit(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: isConfirmed ? const Color(0xFFDC2626) : const Color(0xFF334155),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogCtx),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                ),
                child: Text('Cancel', style: GoogleFonts.outfit(color: const Color(0xFF64748B), fontWeight: FontWeight.w600)),
              ),
              ElevatedButton.icon(
                onPressed: isConfirmed
                    ? () {
                        Navigator.pop(dialogCtx);
                        final ids = _selectedLogIds.toList();
                        setState(() {
                          _selectedLogIds.clear();
                        });
                        context.read<CallLogsBloc>().add(BulkDeleteCallLogsEvent(ids));
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('$count call log(s) deleted successfully'),
                            backgroundColor: const Color(0xFF008069),
                            duration: const Duration(seconds: 2),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      }
                    : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFDC2626),
                  disabledBackgroundColor: const Color(0xFFFCA5A5),
                  foregroundColor: Colors.white,
                  disabledForegroundColor: Colors.white70,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                icon: const Icon(Icons.delete_outline_rounded, size: 16),
                label: Text('Delete Selected ($count)', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
              ),
            ],
          );
        },
      ),
    );
  }

  void _confirmClearAllLogs(BuildContext context) {
    final bloc = context.read<CallLogsBloc>();
    final int count = bloc.state.totalCount > 0 ? bloc.state.totalCount : bloc.state.callLogs.length;

    bool isConfirmed = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            backgroundColor: Colors.white,
            titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
            contentPadding: const EdgeInsets.symmetric(horizontal: 24),
            actionsPadding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF2F2),
                    shape: BoxShape.circle,
                    border: Border.all(color: const Color(0xFFFECACA)),
                  ),
                  child: const Icon(Icons.warning_rounded, color: Color(0xFFDC2626), size: 22),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Clear All Call Logs?',
                        style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 18, color: const Color(0xFF0F172A)),
                      ),
                      Text(
                        'Destructive action • Admin authorization required',
                        style: GoogleFonts.outfit(fontSize: 12, color: const Color(0xFFDC2626), fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline_rounded, size: 18, color: Color(0xFF64748B)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            count > 0
                                ? 'This will wipe $count call record(s) and their associated dialer statistics from the active dashboard view.'
                                : 'This will wipe all active call records and statistics from the CRM dashboard view.',
                            style: GoogleFonts.outfit(fontSize: 13, color: const Color(0xFF334155), height: 1.4),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Are you sure you want to proceed? Any synced calls will be removed from this CRM table. You can re-sync from MyOperator at any time.',
                    style: GoogleFonts.outfit(fontSize: 13, color: const Color(0xFF64748B), height: 1.4),
                  ),
                  const SizedBox(height: 16),
                  InkWell(
                    onTap: () {
                      setDialogState(() {
                        isConfirmed = !isConfirmed;
                      });
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Checkbox(
                            value: isConfirmed,
                            activeColor: const Color(0xFFDC2626),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                            onChanged: (val) {
                              setDialogState(() {
                                isConfirmed = val ?? false;
                              });
                            },
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'I understand and confirm clearing all call logs',
                              style: GoogleFonts.outfit(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: isConfirmed ? const Color(0xFFDC2626) : const Color(0xFF334155),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogCtx),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                ),
                child: Text('Cancel', style: GoogleFonts.outfit(color: const Color(0xFF64748B), fontWeight: FontWeight.w600)),
              ),
              ElevatedButton.icon(
                onPressed: isConfirmed
                    ? () {
                        Navigator.pop(dialogCtx);
                        setState(() {
                          _selectedLogIds.clear();
                        });
                        bloc.add(const ClearAllCallLogsEvent());
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('All call logs have been cleared successfully'),
                            backgroundColor: Color(0xFF008069),
                            duration: Duration(seconds: 3),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      }
                    : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFDC2626),
                  disabledBackgroundColor: const Color(0xFFFCA5A5),
                  foregroundColor: Colors.white,
                  disabledForegroundColor: Colors.white70,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                icon: const Icon(Icons.delete_forever_rounded, size: 16),
                label: Text(
                  'Confirm & Clear',
                  style: GoogleFonts.outfit(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  String _formatDuration(int seconds) {
    if (seconds <= 0) return '0s';
    final int mins = seconds ~/ 60;
    final int secs = seconds % 60;
    if (mins > 0) {
      return '${mins}m ${secs.toString().padLeft(2, '0')}s';
    }
    return '${secs}s';
  }

  String _getInitials(String name) {
    final clean = name.trim();
    if (clean.isEmpty) return 'CL';
    final parts = clean.split(RegExp(r'\s+'));
    if (parts.length > 1) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return clean.length >= 2 ? clean.substring(0, 2).toUpperCase() : clean[0].toUpperCase();
  }

  Widget _buildSegmentTab({
    required String label,
    IconData? icon,
    required int count,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6.5),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF008069) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 13, color: isSelected ? Colors.white : const Color(0xFF64748B)),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: GoogleFonts.outfit(
                fontSize: 12.5,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected ? Colors.white : const Color(0xFF475569),
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
              decoration: BoxDecoration(
                color: isSelected ? Colors.white.withValues(alpha: 0.25) : const Color(0xFFE2E8F0),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$count',
                style: GoogleFonts.outfit(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: isSelected ? Colors.white : const Color(0xFF475569),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSkeletonRows() {
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: 6,
      separatorBuilder: (_, __) => const Divider(height: 1, color: Color(0xFFF1F5F9)),
      itemBuilder: (_, __) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(
                color: Color(0xFFF1F5F9),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 180,
                    height: 14,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: 280,
                    height: 10,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Container(
              width: 84,
              height: 28,
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final role = AuthService().currentUserRole ?? UserRole.admin;
    final bool isAdmin = role == UserRole.admin;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: BlocConsumer<CallLogsBloc, CallLogsState>(
        listener: (context, state) {
          if (state.errorMessage != null && state.errorMessage!.isNotEmpty) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(state.errorMessage!),
                backgroundColor: AppTheme.error,
              ),
            );
            context.read<CallLogsBloc>().add(const ClearCallLogsMessageEvent());
          }
          if (state.successMessage != null && state.successMessage!.isNotEmpty) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(state.successMessage!),
                backgroundColor: const Color(0xFF008069),
              ),
            );
            context.read<CallLogsBloc>().add(const ClearCallLogsMessageEvent());
          }
        },
        builder: (context, state) {
          return Column(
            children: [
              // Modern Hero Header Bar
              Container(
                color: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF008069), Color(0xFF059669)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF008069).withValues(alpha: 0.25),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: const Icon(Icons.phone_in_talk_rounded, color: Colors.white, size: 22),
                        ),
                        const SizedBox(width: 14),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  isAdmin ? 'Call History & Recordings Hub' : 'My Sales Call History',
                                  style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
                                ),
                                const SizedBox(width: 10),
                                // Pulsing Live Auto-Sync Badge
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFECFDF5),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(color: const Color(0xFFA7F3D0)),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 6.5,
                                        height: 6.5,
                                        decoration: const BoxDecoration(
                                          color: Color(0xFF10B981),
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        'LIVE AUTO-SYNC',
                                        style: GoogleFonts.outfit(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 0.5,
                                          color: const Color(0xFF047857),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Real-time MyOperator telephony sync, recording links, leaderboards & CRM dispositions',
                              style: GoogleFonts.outfit(fontSize: 12, color: const Color(0xFF64748B)),
                            ),
                          ],
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        ElevatedButton.icon(
                          onPressed: () async {
                            if (isAdmin) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('🔄 Syncing call logs from MyOperator across all accounts...'),
                                  duration: Duration(seconds: 2),
                                ),
                              );
                              try {
                                final res = await ApiClient().post('/calls/sync', {});
                                if (res.statusCode == 200) {
                                  final body = jsonDecode(res.body);
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(body['message'] ?? 'Calls synced successfully!'),
                                        backgroundColor: const Color(0xFF008069),
                                      ),
                                    );
                                  }
                                }
                              } catch (_) {}
                            }
                            if (context.mounted) {
                              context.read<CallLogsBloc>().add(FetchCallLogsEvent(
                                page: 1,
                                type: state.selectedType,
                                status: state.selectedStatus,
                                agentId: state.selectedAgentId,
                                search: state.searchQuery,
                              ));
                            }
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF008069),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            elevation: 0,
                          ),
                          icon: Icon(isAdmin ? Icons.sync_rounded : Icons.refresh_rounded, size: 16),
                          label: Text(
                            isAdmin ? 'Sync MyOperator' : 'Refresh',
                            style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                        ),
                        const SizedBox(width: 10),
                        if (isAdmin && _selectedLogIds.isNotEmpty) ...[
                          ElevatedButton.icon(
                            onPressed: () => _confirmBulkDelete(context),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFDC2626),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            icon: const Icon(Icons.delete_outline_rounded, size: 16),
                            label: Text(
                              'Delete Selected (${_selectedLogIds.length})',
                              style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 13),
                            ),
                          ),
                          const SizedBox(width: 10),
                        ],
                        if (AuthService().currentUserRole == UserRole.admin) ...[
                          OutlinedButton.icon(
                            onPressed: () => _confirmClearAllLogs(context),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFFDC2626),
                              side: const BorderSide(color: Color(0xFFFCA5A5)),
                              backgroundColor: const Color(0xFFFEF2F2),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            icon: const Icon(Icons.delete_sweep_outlined, size: 16, color: Color(0xFFDC2626)),
                            label: Text(
                              'Clear All Logs',
                              style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 13, color: const Color(0xFFDC2626)),
                            ),
                          ),
                          const SizedBox(width: 10),
                        ],
                        PopupMenuButton<String>(
                          onSelected: (val) {
                            if (val == 'agent_summary') {
                              _confirmExportReport(context, reportType: 'agent_summary');
                            } else if (val == 'all_calls') {
                              _confirmExportReport(context, reportType: 'all_calls');
                            }
                          },
                          tooltip: 'Export Reports',
                          color: Colors.white,
                          elevation: 6,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          itemBuilder: (context) => [
                            PopupMenuItem<String>(
                              value: 'agent_summary',
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF008069).withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const Icon(Icons.analytics_outlined, size: 16, color: Color(0xFF008069)),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          'Agent Shift Summary (CSV)',
                                          style: GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
                                        ),
                                        Text(
                                          'Dials, Talk Time, AHT, Shift Window & Connect %',
                                          style: GoogleFonts.outfit(fontSize: 11, color: const Color(0xFF64748B)),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const PopupMenuDivider(),
                            PopupMenuItem<String>(
                              value: 'all_calls',
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF3B82F6).withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const Icon(Icons.table_rows_outlined, size: 16, color: Color(0xFF3B82F6)),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          'Full Call Records CDR (CSV)',
                                          style: GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
                                        ),
                                        Text(
                                          'All call logs with recording links, status & notes',
                                          style: GoogleFonts.outfit(fontSize: 11, color: const Color(0xFF64748B)),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          child: Container(
                            height: 38,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            decoration: BoxDecoration(
                              color: const Color(0xFF008069),
                              borderRadius: BorderRadius.circular(8),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFF008069).withValues(alpha: 0.2),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.file_download_outlined, size: 16, color: Colors.white),
                                const SizedBox(width: 6),
                                Text(
                                  'Export Report',
                                  style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.white),
                                ),
                                const SizedBox(width: 4),
                                const Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: Colors.white),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: Color(0xFFE2E8F0)),

              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Scheduled Follow-ups Attention Banner (Live Executive Queue & 1-Click Dialer)
                      const FollowUpsAttentionBanner(),

                      // Telephony Leaderboard & KPI Summary Ribbon (with 1-click agent filter)
                      TelephonyLeaderboardWidget(
                        totalCalls: state.totalCalls,
                        inboundCount: state.inboundCount,
                        outboundCount: state.outboundCount,
                        missedCount: state.missedCount,
                        totalTalkTimeSeconds: state.totalTalkTimeSeconds,
                        uniqueCustomersCount: state.uniqueCustomersCount,
                        answerRatePercent: state.answerRatePercent,
                        timeframe: state.selectedTimeframe.isNotEmpty ? state.selectedTimeframe : _getRangeDisplay(state),
                        leaderboard: state.leaderboard,
                        selectedAgentId: state.selectedAgentId,
                        onAgentSelected: (agentId) {
                          context.read<CallLogsBloc>().add(FetchCallLogsEvent(
                            agentId: agentId,
                            type: state.selectedType,
                            status: state.selectedStatus,
                            search: state.searchQuery,
                            timeframe: state.selectedTimeframe,
                            startDate: state.startDate,
                            endDate: state.endDate,
                            page: 1,
                          ));
                        },
                        onExportSummary: () => _confirmExportReport(context, reportType: 'agent_summary'),
                      ),
                      const SizedBox(height: 20),

                      // Unified SaaS Telephony Table Card
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.03),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // 1. Top Direction Tabs & Status Counter
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                              decoration: const BoxDecoration(
                                color: Color(0xFFFAFAFA),
                                borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
                                border: Border(bottom: BorderSide(color: Color(0xFFF1F5F9))),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  // Segmented Pills
                                  Row(
                                    children: [
                                      _buildSegmentTab(
                                        label: 'All Calls',
                                        count: state.totalCalls,
                                        isSelected: state.selectedType == 'all',
                                        onTap: () => context.read<CallLogsBloc>().add(FetchCallLogsEvent(
                                          type: 'all',
                                          status: state.selectedStatus,
                                          agentId: state.selectedAgentId,
                                          search: state.searchQuery,
                                          timeframe: state.selectedTimeframe,
                                          startDate: state.startDate,
                                          endDate: state.endDate,
                                        )),
                                      ),
                                      const SizedBox(width: 6),
                                      _buildSegmentTab(
                                        label: 'Inbound',
                                        icon: Icons.arrow_downward_rounded,
                                        count: state.inboundCount,
                                        isSelected: state.selectedType == 'inbound',
                                        onTap: () => context.read<CallLogsBloc>().add(FetchCallLogsEvent(
                                          type: 'inbound',
                                          status: state.selectedStatus,
                                          agentId: state.selectedAgentId,
                                          search: state.searchQuery,
                                          timeframe: state.selectedTimeframe,
                                          startDate: state.startDate,
                                          endDate: state.endDate,
                                        )),
                                      ),
                                      const SizedBox(width: 6),
                                      _buildSegmentTab(
                                        label: 'Outbound',
                                        icon: Icons.arrow_outward_rounded,
                                        count: state.outboundCount,
                                        isSelected: state.selectedType == 'outbound',
                                        onTap: () => context.read<CallLogsBloc>().add(FetchCallLogsEvent(
                                          type: 'outbound',
                                          status: state.selectedStatus,
                                          agentId: state.selectedAgentId,
                                          search: state.searchQuery,
                                          timeframe: state.selectedTimeframe,
                                          startDate: state.startDate,
                                          endDate: state.endDate,
                                        )),
                                      ),
                                    ],
                                  ),
                                  // Records Count
                                  Text(
                                    '${state.totalCount} call records',
                                    style: GoogleFonts.outfit(fontSize: 12, color: const Color(0xFF64748B), fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                            ),

                            // 2. Integrated Filter & Search Toolbar
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                              child: Row(
                                children: [
                                  // Search Field
                                  Expanded(
                                    child: Container(
                                      height: 42,
                                      padding: const EdgeInsets.symmetric(horizontal: 14),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: AppTheme.borderColor),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withValues(alpha: 0.02),
                                            blurRadius: 8,
                                            offset: const Offset(0, 2),
                                          ),
                                        ],
                                      ),
                                      child: Row(
                                        children: [
                                          const Icon(
                                            Icons.search_rounded,
                                            size: 20,
                                            color: AppTheme.textSecondary,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: TextField(
                                              controller: _searchController,
                                              style: GoogleFonts.outfit(
                                                fontSize: 14,
                                                color: AppTheme.textPrimary,
                                                fontWeight: FontWeight.w600,
                                              ),
                                              decoration: InputDecoration(
                                                hintText: 'Search lead name, phone number, disposition or notes...',
                                                hintStyle: GoogleFonts.outfit(
                                                  fontSize: 14,
                                                  color: AppTheme.textSecondary.withValues(alpha: 0.7),
                                                  fontWeight: FontWeight.w500,
                                                ),
                                                border: InputBorder.none,
                                                isDense: true,
                                                contentPadding: EdgeInsets.zero,
                                              ),
                                              onChanged: (val) {
                                                _searchDebounce?.cancel();
                                                _searchDebounce = Timer(const Duration(milliseconds: 300), () {
                                                  context.read<CallLogsBloc>().add(FetchCallLogsEvent(
                                                    search: val.trim(),
                                                    type: state.selectedType,
                                                    status: state.selectedStatus,
                                                    agentId: state.selectedAgentId,
                                                    timeframe: state.selectedTimeframe,
                                                    startDate: state.startDate,
                                                    endDate: state.endDate,
                                                    page: 1,
                                                  ));
                                                });
                                                setState(() {});
                                              },
                                              onSubmitted: (val) {
                                                _searchDebounce?.cancel();
                                                context.read<CallLogsBloc>().add(FetchCallLogsEvent(
                                                  search: val.trim(),
                                                  type: state.selectedType,
                                                  status: state.selectedStatus,
                                                  agentId: state.selectedAgentId,
                                                    timeframe: state.selectedTimeframe,
                                                    startDate: state.startDate,
                                                    endDate: state.endDate,
                                                    page: 1,
                                                ));
                                              },
                                            ),
                                          ),
                                          if (_searchController.text.isNotEmpty)
                                            MouseRegion(
                                              cursor: SystemMouseCursors.click,
                                              child: GestureDetector(
                                                onTap: () {
                                                  _searchController.clear();
                                                  _searchDebounce?.cancel();
                                                  setState(() {});
                                                  context.read<CallLogsBloc>().add(FetchCallLogsEvent(
                                                    search: '',
                                                    type: state.selectedType,
                                                    status: state.selectedStatus,
                                                    agentId: state.selectedAgentId,
                                                    timeframe: state.selectedTimeframe,
                                                    startDate: state.startDate,
                                                    endDate: state.endDate,
                                                    page: 1,
                                                  ));
                                                },
                                                child: const Icon(
                                                  Icons.close_rounded,
                                                  size: 18,
                                                  color: AppTheme.textSecondary,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),

                                  // Calendar & Shift Timeframe Filter
                                  _buildTimeframeRow(false, state, const [
                                    'Today',
                                    'Yesterday',
                                    'Last 1 Week',
                                    'Last 1 Month',
                                    'All Time',
                                  ]),
                                  const SizedBox(width: 10),

                                   // Status Filter
                                   Container(
                                     height: 42,
                                     padding: const EdgeInsets.symmetric(horizontal: 12),
                                     decoration: BoxDecoration(
                                       color: state.selectedStatus != 'all' ? const Color(0xFF008069).withValues(alpha: 0.08) : Colors.white,
                                       borderRadius: BorderRadius.circular(12),
                                       border: Border.all(color: state.selectedStatus != 'all' ? const Color(0xFF008069).withValues(alpha: 0.4) : AppTheme.borderColor),
                                       boxShadow: [
                                         BoxShadow(
                                           color: Colors.black.withValues(alpha: 0.02),
                                           blurRadius: 8,
                                           offset: const Offset(0, 2),
                                         ),
                                       ],
                                     ),
                                     child: DropdownButtonHideUnderline(
                                       child: DropdownButton<String>(
                                         value: state.selectedStatus,
                                         icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: AppTheme.textSecondary),
                                         style: GoogleFonts.outfit(fontSize: 13, color: const Color(0xFF1E293B), fontWeight: FontWeight.w600),
                                         items: const [
                                           DropdownMenuItem(
                                             value: 'all',
                                             child: Row(
                                               mainAxisSize: MainAxisSize.min,
                                               children: [
                                                 Icon(Icons.tune_rounded, size: 14, color: Color(0xFF64748B)),
                                                 SizedBox(width: 6),
                                                 Text('All Statuses'),
                                               ],
                                             ),
                                           ),
                                           DropdownMenuItem(value: 'answered', child: Text('✅ Answered')),
                                           DropdownMenuItem(value: 'missed', child: Text('❌ Missed / No Answer')),
                                           DropdownMenuItem(value: 'busy', child: Text('⏳ Busy Line')),
                                           DropdownMenuItem(value: 'failed', child: Text('⚠️ Failed')),
                                         ],
                                         onChanged: (val) {
                                           if (val != null) {
                                             context.read<CallLogsBloc>().add(FetchCallLogsEvent(
                                               status: val,
                                               type: state.selectedType,
                                               agentId: state.selectedAgentId,
                                               search: state.searchQuery,
                                               timeframe: state.selectedTimeframe,
                                               startDate: state.startDate,
                                               endDate: state.endDate,
                                               page: 1,
                                             ));
                                           }
                                         },
                                       ),
                                     ),
                                   ),

                                   // Sales Agent Filter (For Admin)
                                   if (isAdmin) ...[
                                     const SizedBox(width: 10),
                                     Container(
                                       height: 42,
                                       padding: const EdgeInsets.symmetric(horizontal: 12),
                                       decoration: BoxDecoration(
                                         color: state.selectedAgentId != null ? const Color(0xFF008069).withValues(alpha: 0.08) : Colors.white,
                                         borderRadius: BorderRadius.circular(12),
                                         border: Border.all(color: state.selectedAgentId != null ? const Color(0xFF008069).withValues(alpha: 0.4) : AppTheme.borderColor),
                                         boxShadow: [
                                           BoxShadow(
                                             color: Colors.black.withValues(alpha: 0.02),
                                             blurRadius: 8,
                                             offset: const Offset(0, 2),
                                           ),
                                         ],
                                       ),
                                       child: DropdownButtonHideUnderline(
                                         child: DropdownButton<String>(
                                           value: state.selectedAgentId ?? 'all',
                                           icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: AppTheme.textSecondary),
                                           style: GoogleFonts.outfit(fontSize: 13, color: const Color(0xFF1E293B), fontWeight: FontWeight.w600),
                                           items: [
                                             DropdownMenuItem<String>(
                                               value: 'all',
                                               child: Row(
                                                 mainAxisSize: MainAxisSize.min,
                                                 children: [
                                                   const Icon(Icons.people_alt_rounded, size: 14, color: Color(0xFF008069)),
                                                   const SizedBox(width: 6),
                                                   Text(
                                                     'All Agents (${state.salesAgents.where((a) => a is Map && a["myoperator"] != false).length})',
                                                     style: GoogleFonts.outfit(fontSize: 12.5, fontWeight: FontWeight.w600, color: const Color(0xFF0F172A)),
                                                   ),
                                                 ],
                                               ),
                                             ),
                                             ...state.salesAgents.where((a) => a is Map && a["myoperator"] != false).map((agent) {
                                               final name = agent['name'] ?? '${agent['firstName'] ?? ''} ${agent['lastName'] ?? ''}'.trim();
                                               final phone = agent['phoneNumber'] ?? agent['mobileNumber'] ?? '';
                                               final displayName = name.isNotEmpty ? name : (agent['email'] ?? 'Agent');
                                               final shortPhone = _normalizePhone10(phone.toString());

                                               return DropdownMenuItem<String>(
                                                 value: agent['_id']?.toString() ?? '',
                                                 child: Row(
                                                   mainAxisSize: MainAxisSize.min,
                                                   children: [
                                                     Container(
                                                       width: 20,
                                                       height: 20,
                                                       decoration: BoxDecoration(
                                                         color: const Color(0xFF008069).withValues(alpha: 0.12),
                                                         shape: BoxShape.circle,
                                                       ),
                                                       alignment: Alignment.center,
                                                       child: Text(
                                                         _getInitials(displayName),
                                                         style: GoogleFonts.outfit(fontSize: 8, fontWeight: FontWeight.w800, color: const Color(0xFF008069)),
                                                       ),
                                                     ),
                                                     const SizedBox(width: 8),
                                                     Text(
                                                       displayName,
                                                       style: GoogleFonts.outfit(fontSize: 12.5, fontWeight: FontWeight.w600, color: const Color(0xFF1E293B)),
                                                     ),
                                                     if (shortPhone.isNotEmpty) ...[
                                                       const SizedBox(width: 6),
                                                       Text(
                                                         '($shortPhone)',
                                                         style: GoogleFonts.jetBrainsMono(fontSize: 11, color: const Color(0xFF64748B), fontWeight: FontWeight.w500),
                                                       ),
                                                     ],
                                                   ],
                                                 ),
                                               );
                                             }),
                                           ],
                                           onChanged: (val) {
                                             context.read<CallLogsBloc>().add(FetchCallLogsEvent(
                                               agentId: (val == null || val == 'all' || val.isEmpty) ? null : val,
                                               type: state.selectedType,
                                               status: state.selectedStatus,
                                               search: state.searchQuery,
                                               timeframe: state.selectedTimeframe,
                                               startDate: state.startDate,
                                               endDate: state.endDate,
                                               page: 1,
                                             ));
                                           },
                                         ),
                                       ),
                                     ),
                                   ],
                                  // Reset Filter Button
                                  if (state.selectedType != 'all' || state.selectedStatus != 'all' || state.selectedAgentId != null || state.searchQuery.isNotEmpty || state.selectedTimeframe != 'Today' || state.startDate != null) ...[
                                    const SizedBox(width: 8),
                                    Container(
                                      height: 42,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(12),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withValues(alpha: 0.02),
                                            blurRadius: 8,
                                            offset: const Offset(0, 2),
                                          ),
                                        ],
                                      ),
                                      child: IconButton(
                                        tooltip: 'Reset All Filters',
                                        style: IconButton.styleFrom(
                                          backgroundColor: const Color(0xFFFEF2F2),
                                          foregroundColor: const Color(0xFFDC2626),
                                          padding: const EdgeInsets.symmetric(horizontal: 12),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: Color(0xFFFECACA))),
                                        ),
                                      icon: const Icon(Icons.filter_alt_off_rounded, size: 16),
                                      onPressed: () {
                                        _searchController.clear();
                                        setState(() {});
                                        context.read<CallLogsBloc>().add(const FetchCallLogsEvent(
                                          page: 1,
                                          type: 'all',
                                          status: 'all',
                                          agentId: null,
                                          search: '',
                                          timeframe: 'Today',
                                        ));
                                      },
                                    ),
                                    ),
                                  ],
                                ],
                              ),
                            ),

                            // 3. Table Column Header Bar
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                              decoration: const BoxDecoration(
                                color: Color(0xFFF8FAFC),
                                border: Border.symmetric(horizontal: BorderSide(color: Color(0xFFE2E8F0))),
                              ),
                              child: Row(
                                children: [
                                  const SizedBox(width: 48), // Align with avatar
                                  Expanded(
                                    child: Text(
                                      'CALL DETAILS, LEAD & NOTES',
                                      style: GoogleFonts.outfit(fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 0.6, color: const Color(0xFF64748B)),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Text(
                                    'ACW & RECORDING',
                                    style: GoogleFonts.outfit(fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 0.6, color: const Color(0xFF64748B)),
                                  ),
                                ],
                              ),
                            ),
                            if (state.isLoading && state.callLogs.isNotEmpty)
                              const LinearProgressIndicator(
                                minHeight: 2.5,
                                color: Color(0xFF008069),
                                backgroundColor: Color(0xFFE2E8F0),
                              ),
                            if (state.isLoading && state.callLogs.isEmpty)
                              _buildSkeletonRows()
                            else if (state.callLogs.isEmpty)
                              Padding(
                                padding: const EdgeInsets.all(50),
                                child: Column(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(16),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFF1F5F9),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(Icons.phone_missed_rounded, size: 36, color: Color(0xFF94A3B8)),
                                    ),
                                    const SizedBox(height: 14),
                                    Text('No call records found', style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.bold, color: const Color(0xFF1E293B))),
                                    const SizedBox(height: 4),
                                    Text('Calls made on the MyOperator mobile app will automatically appear here in real-time.', style: GoogleFonts.outfit(fontSize: 12.5, color: const Color(0xFF64748B))),
                                  ],
                                ),
                              )
                            else
                              Builder(
                                builder: (context) {
                                  final sortedLogs = _sortLogsDescending(state.callLogs);
                                  return ListView.separated(
                                    shrinkWrap: true,
                                    physics: const NeverScrollableScrollPhysics(),
                                    itemCount: sortedLogs.length,
                                    separatorBuilder: (context, index) => const Divider(height: 1, color: Color(0xFFF1F5F9)),
                                    itemBuilder: (context, index) {
                                      final log = sortedLogs[index];
                                      final String dirStr = (log['direction'] ?? log['type'] ?? 'outbound').toString().toLowerCase();
                                      final bool isOutbound = dirStr == 'outbound' || dirStr == 'out' || dirStr == '2' || dirStr == 'obd' || dirStr == 'click2call';
                                      final rawStatus = (log['status'] ?? 'initiated').toString().toLowerCase();
                                      final contact = log['contactId'] is Map ? log['contactId'] : null;
                                      final String rawCustPhone = (log['customerPhone'] ??
                                          log['metadata']?['customer_identifier'] ??
                                          log['metadata']?['payload']?['customer_identifier'] ??
                                          contact?['phone'] ??
                                          'Unknown').toString();
                                      final String customerPhone = rawCustPhone == 'Unknown'
                                          ? 'Unknown'
                                          : _normalizePhone10(rawCustPhone);
                                      final String contactName = (contact?['name'] ?? '').toString().trim();
                                      final agent = log['agentId'] is Map ? log['agentId'] : {};
                                      final String agentName = '${agent['firstName'] ?? ''} ${agent['lastName'] ?? ''}'.trim();
                                      final String recordingUrl = log['recordingUrl'] ?? '';
                                      final int seconds = int.tryParse(log['durationSeconds']?.toString() ?? '0') ?? 0;
                                      final String userDisposition = log['userDisposition'] ?? '';
                                      final String notesText = (log['notes'] ?? log['followUpNote'] ?? '').toString().trim();

                                      Color statusBg = const Color(0xFFECFDF5);
                                      Color statusFg = const Color(0xFF047857);
                                      String statusLabel = 'ANSWERED';

                                      if (rawStatus == 'missed') {
                                        statusBg = const Color(0xFFFEF2F2);
                                        statusFg = const Color(0xFFDC2626);
                                        statusLabel = 'MISSED';
                                      } else if (rawStatus == 'busy') {
                                        statusBg = const Color(0xFFFFFBEB);
                                        statusFg = const Color(0xFFD97706);
                                        statusLabel = 'BUSY';
                                      } else if (rawStatus == 'no-answer') {
                                        statusBg = const Color(0xFFFFEDD5);
                                        statusFg = const Color(0xFFEA580C);
                                        statusLabel = 'NO ANSWER';
                                      } else if (rawStatus == 'failed') {
                                        statusBg = const Color(0xFFFEF2F2);
                                        statusFg = const Color(0xFFDC2626);
                                        statusLabel = 'FAILED';
                                      } else if (rawStatus != 'answered') {
                                        statusBg = const Color(0xFFF1F5F9);
                                        statusFg = const Color(0xFF475569);
                                        statusLabel = rawStatus.toUpperCase();
                                      }

                                      String formattedDate = '';
                                      final logDate = _parseLogDate(log);
                                      if (logDate.millisecondsSinceEpoch > 0) {
                                        formattedDate = DateFormat('dd MMM yyyy, hh:mm a').format(logDate.toLocal());
                                      }

                                  final displayName = contactName.isNotEmpty
                                      ? contactName
                                      : (customerPhone.isNotEmpty && customerPhone != 'Unknown' ? 'Customer (+$customerPhone)' : 'Customer');
                                  final initials = _getInitials(displayName);
                                  final rowLogId = log['_id']?.toString() ?? log['callId']?.toString() ?? log['providerCallId']?.toString() ?? '';
                                  final bool isRowSelected = rowLogId.isNotEmpty && _selectedLogIds.contains(rowLogId);

                                  return Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                    decoration: BoxDecoration(
                                      color: isRowSelected ? const Color(0xFFF0FDF4) : Colors.transparent,
                                    ),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.center,
                                      children: [
                                        // Row Selection Checkbox (Admin Only)
                                        if (isAdmin && rowLogId.isNotEmpty) ...[
                                          SizedBox(
                                            width: 22,
                                            height: 22,
                                            child: Checkbox(
                                              value: isRowSelected,
                                              activeColor: const Color(0xFF008069),
                                              side: const BorderSide(color: Color(0xFFCBD5E1), width: 1.5),
                                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                                              onChanged: (val) {
                                                setState(() {
                                                  if (val == true) {
                                                    _selectedLogIds.add(rowLogId);
                                                  } else {
                                                    _selectedLogIds.remove(rowLogId);
                                                  }
                                                });
                                              },
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                        ],

                                        // Caller Initials Avatar with Direction Icon
                                        Stack(
                                          children: [
                                            Container(
                                              width: 38,
                                              height: 38,
                                              decoration: BoxDecoration(
                                                gradient: LinearGradient(
                                                  colors: isOutbound
                                                      ? [const Color(0xFF2563EB), const Color(0xFF1D4ED8)]
                                                      : [const Color(0xFF008069), const Color(0xFF047857)],
                                                  begin: Alignment.topLeft,
                                                  end: Alignment.bottomRight,
                                                ),
                                                shape: BoxShape.circle,
                                                boxShadow: [
                                                  BoxShadow(
                                                    color: (isOutbound ? const Color(0xFF2563EB) : const Color(0xFF008069)).withValues(alpha: 0.2),
                                                    blurRadius: 6,
                                                    offset: const Offset(0, 2),
                                                  ),
                                                ],
                                              ),
                                              child: Center(
                                                child: Text(
                                                  initials,
                                                  style: GoogleFonts.outfit(
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.bold,
                                                    color: Colors.white,
                                                  ),
                                                ),
                                              ),
                                            ),
                                            Positioned(
                                              right: -1,
                                              bottom: -1,
                                              child: Container(
                                                padding: const EdgeInsets.all(2),
                                                decoration: const BoxDecoration(
                                                  color: Colors.white,
                                                  shape: BoxShape.circle,
                                                ),
                                                child: Icon(
                                                  isOutbound ? Icons.arrow_outward_rounded : Icons.arrow_downward_rounded,
                                                  size: 10,
                                                  color: isOutbound ? const Color(0xFF2563EB) : const Color(0xFF008069),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(width: 12),

                                        // Customer Info & Metadata
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              // Top Row: Name, Phone, Status Pill, Disposition Tag
                                              Wrap(
                                                crossAxisAlignment: WrapCrossAlignment.center,
                                                spacing: 6,
                                                runSpacing: 4,
                                                children: [
                                                  Text(
                                                    displayName,
                                                    style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 13.5, color: const Color(0xFF0F172A)),
                                                  ),
                                                  if (customerPhone.isNotEmpty && customerPhone != 'Unknown') ...[
                                                    InkWell(
                                                      onTap: () {
                                                        Clipboard.setData(ClipboardData(text: customerPhone));
                                                        ScaffoldMessenger.of(context).showSnackBar(
                                                          SnackBar(content: Text('Copied $customerPhone to clipboard'), duration: const Duration(seconds: 1)),
                                                        );
                                                      },
                                                      borderRadius: BorderRadius.circular(4),
                                                      child: Container(
                                                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                                        decoration: BoxDecoration(
                                                          color: const Color(0xFFF1F5F9),
                                                          borderRadius: BorderRadius.circular(4),
                                                        ),
                                                        child: Row(
                                                          mainAxisSize: MainAxisSize.min,
                                                          children: [
                                                            Text(
                                                              '+91 $customerPhone',
                                                              style: GoogleFonts.jetBrainsMono(fontSize: 11, color: const Color(0xFF475569), fontWeight: FontWeight.w600),
                                                            ),
                                                            const SizedBox(width: 3),
                                                            const Icon(Icons.copy_rounded, size: 10, color: Color(0xFF94A3B8)),
                                                          ],
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                  // Call Status Pill
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: statusBg,
                                                      borderRadius: BorderRadius.circular(5),
                                                      border: Border.all(color: statusFg.withValues(alpha: 0.2)),
                                                    ),
                                                    child: Text(
                                                      seconds > 0 ? '$statusLabel • ${_formatDuration(seconds)}' : statusLabel,
                                                      style: GoogleFonts.outfit(
                                                        fontSize: 9.5,
                                                        fontWeight: FontWeight.w700,
                                                        color: statusFg,
                                                      ),
                                                    ),
                                                  ),
                                                  // ACW Disposition Badge
                                                  if (userDisposition.isNotEmpty)
                                                    Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 2),
                                                      decoration: BoxDecoration(
                                                        color: const Color(0xFFFAF5FF),
                                                        borderRadius: BorderRadius.circular(5),
                                                        border: Border.all(color: const Color(0xFFD8B4FE)),
                                                      ),
                                                      child: Row(
                                                        mainAxisSize: MainAxisSize.min,
                                                        children: [
                                                          const Icon(Icons.bookmark_added_rounded, size: 10, color: Color(0xFF9333EA)),
                                                          const SizedBox(width: 3),
                                                          Text(
                                                            userDisposition,
                                                            style: GoogleFonts.outfit(
                                                              fontSize: 10,
                                                              fontWeight: FontWeight.bold,
                                                              color: const Color(0xFF7E22CE),
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                ],
                                              ),
                                              const SizedBox(height: 3),

                                              // Bottom Row: Line/Agent, Direction, Timestamp
                                              Wrap(
                                                crossAxisAlignment: WrapCrossAlignment.center,
                                                spacing: 8,
                                                runSpacing: 2,
                                                children: [
                                                  Row(
                                                    mainAxisSize: MainAxisSize.min,
                                                    children: [
                                                      Icon(
                                                        isOutbound ? Icons.arrow_outward_rounded : Icons.call_received_rounded,
                                                        size: 12,
                                                        color: isOutbound ? const Color(0xFF2563EB) : const Color(0xFF047857),
                                                      ),
                                                      const SizedBox(width: 3),
                                                      Text(
                                                        isOutbound
                                                            ? (agentName.isNotEmpty ? 'Outgoing call • Initiated by $agentName' : 'Outgoing call')
                                                            : (agentName.isNotEmpty
                                                                ? (rawStatus == 'missed' ? 'Missed call • For $agentName' : 'Incoming call • Received by $agentName')
                                                                : (rawStatus == 'missed' ? 'Missed incoming call' : 'Incoming call')),
                                                        style: GoogleFonts.outfit(
                                                          fontSize: 11.5,
                                                          color: isOutbound ? const Color(0xFF1E40AF) : const Color(0xFF065F46),
                                                          fontWeight: FontWeight.w600,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                  if (formattedDate.isNotEmpty)
                                                    Row(
                                                      mainAxisSize: MainAxisSize.min,
                                                      children: [
                                                        const Text('•', style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 10)),
                                                        const SizedBox(width: 4),
                                                        const Icon(Icons.schedule_rounded, size: 11, color: Color(0xFF94A3B8)),
                                                        const SizedBox(width: 3),
                                                        Text(formattedDate, style: GoogleFonts.outfit(fontSize: 11, color: const Color(0xFF64748B))),
                                                      ],
                                                    ),
                                                ],
                                              ),

                                              // ACW Notes Bubble Preview (Compact)
                                              if (notesText.isNotEmpty) ...[
                                                const SizedBox(height: 4),
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                                  decoration: BoxDecoration(
                                                    color: const Color(0xFFF8FAFC),
                                                    borderRadius: BorderRadius.circular(6),
                                                    border: const Border(
                                                      left: BorderSide(color: Color(0xFF008069), width: 2.5),
                                                    ),
                                                  ),
                                                  child: Row(
                                                    children: [
                                                      const Icon(Icons.chat_bubble_outline_rounded, size: 11, color: Color(0xFF64748B)),
                                                      const SizedBox(width: 5),
                                                      Expanded(
                                                        child: Text(
                                                          notesText,
                                                          style: GoogleFonts.outfit(fontSize: 11, color: const Color(0xFF334155), fontStyle: FontStyle.italic),
                                                          maxLines: 1,
                                                          overflow: TextOverflow.ellipsis,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 12),

                                         // Action Buttons (ACW & MyOperator Recording)
                                         Row(
                                           mainAxisSize: MainAxisSize.min,
                                           children: [
                                             // Disposition / ACW Notes Button
                                             Tooltip(
                                               message: userDisposition.isNotEmpty ? 'Edit saved ACW disposition & notes' : 'Log call disposition & reminder notes',
                                               child: Material(
                                                 color: Colors.transparent,
                                                 child: InkWell(
                                                   onTap: () => _openDispositionDialog(log),
                                                   borderRadius: BorderRadius.circular(8),
                                                   child: AnimatedContainer(
                                                     duration: const Duration(milliseconds: 150),
                                                     padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                                     decoration: BoxDecoration(
                                                       color: userDisposition.isNotEmpty ? const Color(0xFFFAF5FF) : const Color(0xFFF0FDF4),
                                                       borderRadius: BorderRadius.circular(8),
                                                       border: Border.all(
                                                         color: userDisposition.isNotEmpty ? const Color(0xFFD8B4FE) : const Color(0xFF86EFAC),
                                                         width: 1.1,
                                                       ),
                                                     ),
                                                     child: Row(
                                                       mainAxisSize: MainAxisSize.min,
                                                       children: [
                                                         Icon(
                                                           userDisposition.isNotEmpty ? Icons.assignment_turned_in_rounded : Icons.post_add_rounded,
                                                           size: 13,
                                                           color: userDisposition.isNotEmpty ? const Color(0xFF9333EA) : const Color(0xFF16A34A),
                                                         ),
                                                         const SizedBox(width: 5),
                                                         Text(
                                                           userDisposition.isNotEmpty ? 'Edit ACW' : '+ Log ACW',
                                                           style: GoogleFonts.outfit(
                                                             fontSize: 11.5,
                                                             fontWeight: FontWeight.w700,
                                                             color: userDisposition.isNotEmpty ? const Color(0xFF7E22CE) : const Color(0xFF15803D),
                                                           ),
                                                         ),
                                                       ],
                                                     ),
                                                   ),
                                                 ),
                                               ),
                                             ),
                                             const SizedBox(width: 8),

                                             // MyOperator Recording Button
                                             if (recordingUrl.isNotEmpty || (rawStatus == 'answered' && seconds > 0))
                                               Tooltip(
                                                 message: 'Open call recording in MyOperator portal',
                                                 child: Material(
                                                   color: Colors.transparent,
                                                   child: InkWell(
                                                     onTap: () => _openMyOperatorRecording(log),
                                                     borderRadius: BorderRadius.circular(8),
                                                     child: Container(
                                                       padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                                                       decoration: BoxDecoration(
                                                         color: const Color(0xFF0F172A),
                                                         borderRadius: BorderRadius.circular(8),
                                                         boxShadow: [
                                                           BoxShadow(
                                                             color: Colors.black.withValues(alpha: 0.08),
                                                             blurRadius: 4,
                                                             offset: const Offset(0, 2),
                                                           ),
                                                         ],
                                                       ),
                                                       child: Row(
                                                         mainAxisSize: MainAxisSize.min,
                                                         children: [
                                                           const Icon(Icons.graphic_eq_rounded, size: 14, color: Color(0xFF34D399)),
                                                           const SizedBox(width: 5),
                                                           Text(
                                                             'Recording',
                                                             style: GoogleFonts.outfit(
                                                               fontSize: 11.5,
                                                               fontWeight: FontWeight.w700,
                                                               color: Colors.white,
                                                               letterSpacing: 0.2,
                                                             ),
                                                           ),
                                                         ],
                                                       ),
                                                     ),
                                                   ),
                                                 ),
                                               )
                                             else
                                               Container(
                                                 padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                                                 decoration: BoxDecoration(
                                                   color: const Color(0xFFF1F5F9),
                                                   borderRadius: BorderRadius.circular(6),
                                                   border: Border.all(color: const Color(0xFFE2E8F0)),
                                                 ),
                                                 child: Row(
                                                   mainAxisSize: MainAxisSize.min,
                                                   children: [
                                                     const Icon(Icons.mic_off_rounded, size: 11, color: Color(0xFF94A3B8)),
                                                     const SizedBox(width: 4),
                                                     Text(
                                                       'No Audio',
                                                       style: GoogleFonts.outfit(fontSize: 10.5, color: const Color(0xFF64748B), fontWeight: FontWeight.w500),
                                                     ),
                                                   ],
                                                 ),
                                               ),

                                             // Delete Call Record Button (Admin Only)
                                             if (isAdmin)
                                               Builder(
                                               builder: (context) {
                                                 final logId = log['_id']?.toString() ?? log['callId']?.toString() ?? '';
                                                 if (logId.isEmpty) return const SizedBox.shrink();
                                                 return Padding(
                                                   padding: const EdgeInsets.only(left: 6),
                                                   child: Tooltip(
                                                     message: 'Delete this call record',
                                                     child: Material(
                                                       color: Colors.transparent,
                                                       child: InkWell(
                                                         onTap: () => _confirmDeleteLog(context, logId, displayName),
                                                         borderRadius: BorderRadius.circular(6),
                                                         child: Container(
                                                           padding: const EdgeInsets.all(5.5),
                                                           decoration: BoxDecoration(
                                                             color: const Color(0xFFFEF2F2),
                                                             borderRadius: BorderRadius.circular(6),
                                                             border: Border.all(color: const Color(0xFFFECACA), width: 1.0),
                                                           ),
                                                           child: const Icon(
                                                             Icons.delete_outline_rounded,
                                                             size: 14,
                                                             color: Color(0xFFDC2626),
                                                           ),
                                                         ),
                                                       ),
                                                     ),
                                                   ),
                                                 );
                                               },
                                             ),
                                           ],
                                         ),
                                       ],
                                     ),
                                   );
                                 },
                               );
                             },
                           ),
                            // Modern Pagination Footer
                            if (state.totalPages > 1 || state.totalCount > 0) ...[
                              const Divider(height: 1, color: Color(0xFFE2E8F0)),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'Showing ${state.callLogs.length} of ${state.totalCount} call records',
                                      style: GoogleFonts.outfit(
                                        fontSize: 13,
                                        color: const Color(0xFF64748B),
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    Row(
                                      children: [
                                        OutlinedButton.icon(
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor: const Color(0xFF1E293B),
                                            side: const BorderSide(color: Color(0xFFCBD5E1)),
                                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                          ),
                                          icon: const Icon(Icons.chevron_left_rounded, size: 18),
                                          label: Text('Prev', style: GoogleFonts.outfit(fontSize: 12.5, fontWeight: FontWeight.w600)),
                                          onPressed: state.page > 1
                                              ? () {
                                                  context.read<CallLogsBloc>().add(FetchCallLogsEvent(
                                                    page: state.page - 1,
                                                    type: state.selectedType,
                                                    status: state.selectedStatus,
                                                    agentId: state.selectedAgentId,
                                                    search: state.searchQuery,
                                                    timeframe: state.selectedTimeframe,
                                                    startDate: state.startDate,
                                                    endDate: state.endDate,
                                                  ));
                                                }
                                              : null,
                                        ),
                                        const SizedBox(width: 10),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF008069).withValues(alpha: 0.1),
                                            borderRadius: BorderRadius.circular(8),
                                          ),
                                          child: Text(
                                            'Page ${state.page} of ${state.totalPages > 0 ? state.totalPages : 1}',
                                            style: GoogleFonts.outfit(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.bold,
                                              color: const Color(0xFF008069),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        OutlinedButton.icon(
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor: const Color(0xFF1E293B),
                                            side: const BorderSide(color: Color(0xFFCBD5E1)),
                                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                          ),
                                          icon: const Icon(Icons.chevron_right_rounded, size: 18),
                                          label: Text('Next', style: GoogleFonts.outfit(fontSize: 12.5, fontWeight: FontWeight.w600)),
                                          onPressed: state.page < state.totalPages
                                              ? () {
                                                  context.read<CallLogsBloc>().add(FetchCallLogsEvent(
                                                    page: state.page + 1,
                                                    type: state.selectedType,
                                                    status: state.selectedStatus,
                                                    agentId: state.selectedAgentId,
                                                    search: state.searchQuery,
                                                    timeframe: state.selectedTimeframe,
                                                    startDate: state.startDate,
                                                    endDate: state.endDate,
                                                  ));
                                                }
                                              : null,
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
