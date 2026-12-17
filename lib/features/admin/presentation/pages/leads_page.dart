import 'dart:convert';
import 'dart:async';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:kd_pannel/app_theme.dart';
import 'package:kd_pannel/core/responsive/responsive.dart';
import 'package:kd_pannel/features/shared/widgets/stat_card_widget.dart';
import 'package:syncfusion_flutter_datepicker/datepicker.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shimmer/shimmer.dart';
import 'package:kd_pannel/features/admin/presentation/bloc/leads_bloc.dart';
import 'package:kd_pannel/features/admin/presentation/bloc/leads_event.dart';
import 'package:kd_pannel/features/admin/presentation/bloc/leads_state.dart';
import 'package:kd_pannel/core/auth/auth_service.dart';
import 'package:kd_pannel/util/export_helper.dart';
import 'package:kd_pannel/core/network/websocket_service.dart';
import 'package:kd_pannel/core/utils/navigation_service.dart';
import 'package:kd_pannel/features/admin/presentation/widgets/leads/leads_attention_banner.dart';
import 'package:kd_pannel/features/admin/presentation/widgets/leads/leads_lifecycle_funnel.dart';
import 'package:kd_pannel/features/admin/presentation/widgets/leads/leads_inspector_drawer.dart';
import 'package:kd_pannel/features/admin/presentation/bloc/call_logs_bloc.dart';
import 'package:kd_pannel/features/admin/presentation/bloc/call_logs_event.dart';
import 'package:kd_pannel/features/shared/widgets/telephony_call_button.dart';
import 'package:kd_pannel/features/admin/presentation/widgets/create_lead_dialog.dart';

import '../../../../core/services/analytics_service.dart';

class LeadsPage extends StatefulWidget {
  final bool isStandalone;
  const LeadsPage({super.key, this.isStandalone = false});

  @override
  State<LeadsPage> createState() => _LeadsPageState();
}

class _LeadsPageState extends State<LeadsPage> {
  final TextEditingController _searchController = TextEditingController();
  Timer? _searchDebounceTimer;
  bool _isExporting = false;
  bool _isImporting = false;
  Map<String, dynamic>? _inspectingLead;
  LeadsBloc? _leadsBloc;

  void _downloadSampleCSV() {
    final headers = [
      'firstName',
      'lastName',
      'phoneNumber',
      'email',
      'shopName',
      'city',
      'state',
      'source',
      'status',
      'notes',
    ];

    final sampleData = [
      'John,Doe,9876543210,john@example.com,Doe Agro,Indore,Madhya Pradesh,CSV Import,prospect,Interested in seeds',
      'Jane,Smith,8765432109,jane@example.com,Smith Seeds,Ujjain,Madhya Pradesh,CSV Import,new,Follow up next week',
    ];

    final buffer = StringBuffer();
    buffer.writeln(headers.join(','));
    for (final row in sampleData) {
      buffer.writeln(row);
    }

    downloadCsv(buffer.toString(), 'leads_sample.csv');
  }

  void _importLeadsFromCSV() async {
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv'],
        withData: true,
      );

      if (result == null || result.files.isEmpty) return;

      setState(() => _isImporting = true);

      final file = result.files.first;
      String content = '';

      if (file.bytes != null) {
        content = utf8.decode(file.bytes!);
      } else {
        throw Exception('Failed to read file content');
      }

      final lines = content.split(RegExp(r'\r?\n'));
      if (lines.isEmpty) throw Exception('File is empty');

      final headers = lines[0].split(',').map((e) => e.trim()).toList();
      final List<Map<String, dynamic>> leadsToImport = [];

      for (int i = 1; i < lines.length; i++) {
        if (lines[i].trim().isEmpty) continue;
        
        final values = lines[i].split(',');
        final Map<String, dynamic> lead = {};
        final Map<String, dynamic> address = {};

        for (int j = 0; j < headers.length && j < values.length; j++) {
          final header = headers[j];
          final value = values[j].trim();

          if (header == 'city') {
            address['cityTehsil'] = value;
          } else if (header == 'state') {
            address['state'] = value;
          } else if (header == 'notes') {
             lead['notes'] = value;
          } else {
            lead[header] = value;
          }
        }

        if (address.isNotEmpty) {
          lead['address'] = address;
        }
        
        if (lead.containsKey('phoneNumber') && lead['phoneNumber'].toString().isNotEmpty) {
          leadsToImport.add(lead);
        }
      }

      if (leadsToImport.isEmpty) {
        throw Exception('No valid leads found in CSV');
      }

      _leadsBloc?.add(ImportLeadsEvent(leadsToImport));
      setState(() => _isImporting = false);
      
    } catch (e) {
      setState(() => _isImporting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Import failed: ${e.toString()}'), backgroundColor: AppTheme.error),
      );
    }
  }

  void _exportLeadsToCSV() async {
    setState(() => _isExporting = true);

    // Generate CSV content
    final leads = filteredLeads;
    final headers = [
      'Name',
      'Phone',
      'City',
      'State',
      'Assigned Agent',
      'Source',
      'Status',
      'KYC Status',
      'GST Number',
      'User Type',
    ];

    final buffer = StringBuffer();
    buffer.writeln(
      headers.map((h) => '"${h.replaceAll('"', '""')}"').join(','),
    );

    for (final lead in leads) {
      final row = [
        lead['name'] ?? '',
        lead['phone'] ?? '',
        lead['city'] ?? '',
        lead['state'] ?? '',
        lead['agent'] ?? '',
        lead['source'] ?? '',
        lead['status'] ?? '',
        lead['kycStatus'] ?? '',
        lead['gstNumber'] ?? '',
        lead['userType'] ?? '',
      ];
      buffer.writeln(
        row.map((val) => '"${val.toString().replaceAll('"', '""')}"').join(','),
      );
    }

    // Simulate small delay for UI feedback
    await Future.delayed(const Duration(milliseconds: 1000));

    if (mounted) {
      // Trigger download using the platform export helper
      downloadCsv(buffer.toString(), 'leads_export.csv');

      AnalyticsService().logEvent('export_leads_csv', properties: {
        'count': leads.length,
        'details': 'Exported ${leads.length} leads to CSV',
      });

      setState(() => _isExporting = false);
      NavigationService.messengerKey.currentState?.showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.info,
          behavior: SnackBarBehavior.floating,
          content: Row(
            children: [
              const Icon(Icons.download_rounded, color: Colors.white),
              const SizedBox(width: 8),
              Text(
                'Leads data exported successfully to CSV!',
                style: GoogleFonts.outfit(
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      );
    }
  }

  void _openCreateLeadDialog(BuildContext context, LeadsState state) {
    CreateLeadDialog.show(
      context,
      salesAgents: state.salesAgents,
      isSubmitting: state.status == LeadsStatus.submitting,
      onSubmit: (leadData) {
        Navigator.of(context).pop();
        context.read<LeadsBloc>().add(CreateLeadEvent(leadData));
      },
    );
  }

  StreamSubscription? _wsSubscription;

  @override
  void initState() {
    super.initState();
    _leadsBloc = context.read<LeadsBloc>();
    final bloc = _leadsBloc!;
    _searchController.text = bloc.state.searchQuery;
    if (bloc.state.status == LeadsStatus.initial ||
        bloc.state.status == LeadsStatus.failure ||
        bloc.state.allRawUsers.isEmpty) {
      bloc.add(const FetchLeadsDataEvent());
    }

    WebSocketService().connect();
    // Note: LeadsBloc already listens to WebSocketService().leadsUpdates with debouncing
  }

  @override
  void dispose() {
    _searchDebounceTimer?.cancel();
    _wsSubscription?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _assignAgent(String userId, String? agentId) {
    context.read<LeadsBloc>().add(AssignAgentToLeadEvent(userId, agentId));
  }

  void _bulkAssignAgent(List<String> userIds, String? agentId) {
    context.read<LeadsBloc>().add(
      BulkAssignAgentToLeadsEvent(userIds, agentId),
    );
  }

  Future<void> _editLead(Map<String, dynamic> lead) async {
    final nameController = TextEditingController(text: lead['name']);
    final shopNameController = TextEditingController(
      text: lead['shopName'] ?? '',
    );
    final gstController = TextEditingController(text: lead['gstNumber'] ?? '');
    final phoneController = TextEditingController(text: lead['phone']);
    final villageAreaController = TextEditingController(
      text: lead['villageArea'] ?? '',
    );
    final addressLine2Controller = TextEditingController(
      text: lead['addressLine2'] ?? '',
    );
    final cityController = TextEditingController(text: lead['city']);
    final stateController = TextEditingController(text: lead['state']);
    final pincodeController = TextEditingController(
      text: lead['pincode'] ?? '',
    );

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Edit Details',
          style: GoogleFonts.outfit(fontWeight: FontWeight.bold),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildEditField('Name', nameController),
              const SizedBox(height: 12),
              _buildEditField('Shop Name', shopNameController),
              const SizedBox(height: 12),
              _buildEditField('GST Number', gstController),
              const SizedBox(height: 12),
              _buildEditField(
                'Phone (Not Editable)',
                phoneController,
                readOnly: true,
              ),
              const SizedBox(height: 12),
              _buildEditField(
                'Village/Area (Address 1)',
                villageAreaController,
              ),
              const SizedBox(height: 12),
              _buildEditField(
                'Address Line 2 (Optional)',
                addressLine2Controller,
              ),
              const SizedBox(height: 12),
              _buildEditField('City/Tehsil', cityController),
              const SizedBox(height: 12),
              _buildEditField('State', stateController),
              const SizedBox(height: 12),
              _buildEditField('Pincode', pincodeController),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primaryColor,
              foregroundColor: Colors.white,
            ),
            child: const Text('Save Changes'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      final String fullName = nameController.text.trim();
      final names = fullName.split(' ');
      final firstName = names.isNotEmpty ? names[0] : '';
      final lastName = names.length > 1 ? names.sublist(1).join(' ') : '';

      _leadsBloc?.add(
        UpdateLeadDetailsEvent(
          userId: lead['id'] ?? '',
          updateData: {
            'firstName': firstName,
            'lastName': lastName,
            'shopName': shopNameController.text.trim(),
            'gstNumber': gstController.text.trim(),
            'phoneNumber': phoneController.text.trim(),
            'address': {
              'villageArea': villageAreaController.text.trim(),
              'addressLine2': addressLine2Controller.text.trim(),
              'address2': addressLine2Controller.text.trim(),
              'cityTehsil': cityController.text.trim(),
              'state': stateController.text.trim(),
              'pincode': pincodeController.text.trim(),
            },
          },
        ),
      );
    }
  }

  Widget _buildEditField(
    String label,
    TextEditingController controller, {
    bool readOnly = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.outfit(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppTheme.textSecondary,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          readOnly: readOnly,
          style: GoogleFonts.outfit(
            fontSize: 14,
            color: readOnly ? AppTheme.textSecondary : AppTheme.textPrimary,
          ),
          decoration: InputDecoration(
            fillColor: readOnly ? const Color(0xFFF9FAFB) : Colors.white,
            filled: readOnly,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 8,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: AppTheme.borderColor),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: AppTheme.borderColor),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(
                color: AppTheme.primaryColor,
                width: 1.5,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _deleteLead(String userId, String name) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(
              Icons.warning_amber_rounded,
              color: AppTheme.error,
              size: 28,
            ),
            const SizedBox(width: 12),
            Text(
              'Delete Record',
              style: GoogleFonts.outfit(
                fontWeight: FontWeight.bold,
                color: AppTheme.textPrimary,
              ),
            ),
          ],
        ),
        content: Text(
          'Are you sure you want to delete lead "$name"? This action cannot be undone and all associated data will be removed.',
          style: GoogleFonts.outfit(
            color: AppTheme.textSecondary,
            fontSize: 14,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              'Cancel',
              style: GoogleFonts.outfit(
                color: AppTheme.textSecondary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.error,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            ),
            child: Text(
              'Confirm Delete',
              style: GoogleFonts.outfit(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      context.read<LeadsBloc>().add(DeleteLeadEvent(userId));
    }
  }

  String _formatTimeAgo(String dateStr) {
    try {
      final dt = DateTime.parse(dateStr).toLocal();
      final diff = DateTime.now().difference(dt);
      if (diff.inMinutes < 1) return 'Just now';
      if (diff.inMinutes < 60) return '${diff.inMinutes} mins ago';
      if (diff.inHours < 24) return '${diff.inHours} hours ago';
      if (diff.inDays == 1) return 'Yesterday';
      return '${diff.inDays} days ago';
    } catch (e) {
      return '-';
    }
  }

  List<Map<String, dynamic>> get allLeads {
    final state = context.read<LeadsBloc>().state;
    return _getAllLeads(state.allRawUsers, state.salesAgents);
  }

  String _normalizeId(dynamic id) {
    if (id == null) return '';
    if (id is String) return id;
    if (id is Map) {
      if (id['\$oid'] != null) return id['\$oid'].toString();
      if (id['_id'] != null) return _normalizeId(id['_id']);
    }
    return id.toString();
  }

  List<Map<String, dynamic>> _getAllLeads(
      List<Map<String, dynamic>> rawUsers,
      [List<Map<String, dynamic>>? salesAgents]) {
    return rawUsers
        .where((u) {
          final role = u['role'] ?? 'user';
          if (role != 'user') return false;

          if (AuthService().isSales) {
            final dynamic assignedAgent = u['assignedAgent'];
            final String? assignedAgentId = _normalizeId(
                assignedAgent?['_id'] ?? assignedAgent?['\$oid'] ?? assignedAgent);
            final bool isAssignedToMe = assignedAgentId != null &&
                assignedAgentId.trim().isNotEmpty &&
                assignedAgentId != '-' &&
                assignedAgentId == AuthService().currentUserId;
            final bool isUnassigned = assignedAgentId == null ||
                assignedAgentId.trim().isEmpty ||
                assignedAgentId == '-';

            if (isAssignedToMe) {
              // Always show assigned leads
            } else if (isUnassigned && AuthService().hasLeadPermission('viewUnassigned')) {
              // Show unassigned leads if permission granted
            } else {
              return false;
            }
          }

          // Leads should ONLY show non-verified users
          final kycStatus = u['kycStatus'] ?? 'pending';
          if (kycStatus == 'verified') return false;

          return true;
        })
        .map((u) {
          final String personName =
              (u['firstName'] != null || u['lastName'] != null)
              ? '${u['firstName'] ?? ''} ${u['lastName'] ?? ''}'.trim()
              : '';
          final dynamic assignedAgent = u['assignedAgent'];
          String? resolvedAgentId;
          String agentName = '-';

          if (assignedAgent != null) {
            if (assignedAgent is Map) {
              resolvedAgentId = _normalizeId(
                  assignedAgent['_id'] ?? assignedAgent['\$oid'] ?? assignedAgent['id']);
              agentName =
                  '${assignedAgent['firstName'] ?? ''} ${assignedAgent['lastName'] ?? ''}'
                      .trim();
              if (agentName.isEmpty) {
                agentName = (assignedAgent['phoneNumber'] ?? '').toString();
              }
            } else {
              resolvedAgentId = _normalizeId(assignedAgent);
            }

            if (resolvedAgentId.trim().isEmpty ||
                resolvedAgentId == '-') {
              resolvedAgentId = null;
              agentName = '-';
            } else if (agentName.isEmpty || agentName == '-' || agentName == 'Assigned') {
              // 1. Try to resolve from salesAgents list
              final matchedAgent = (salesAgents ?? []).firstWhere(
                (sa) => _normalizeId(sa['_id'] ?? sa['id']) == resolvedAgentId,
                orElse: () => {},
              );

              if (matchedAgent.isNotEmpty) {
                agentName =
                    '${matchedAgent['firstName'] ?? ''} ${matchedAgent['lastName'] ?? ''}'
                        .trim();
                if (agentName.isEmpty) {
                  agentName = (matchedAgent['phoneNumber'] ?? '').toString();
                }
              } else {
                // 2. Try to resolve from rawUsers list
                final agentUser = rawUsers.firstWhere(
                  (rawU) => _normalizeId(rawU['_id']) == resolvedAgentId,
                  orElse: () => {},
                );
                if (agentUser.isNotEmpty) {
                  agentName =
                      '${agentUser['firstName'] ?? ''} ${agentUser['lastName'] ?? ''}'
                          .trim();
                  if (agentName.isEmpty) {
                    agentName = (agentUser['phoneNumber'] ?? '').toString();
                  }
                }
              }

              if (agentName.isEmpty || agentName == '-') {
                agentName = 'Sales Agent';
              }
            }
          }

          return {
            'id': _normalizeId(u['_id']),
            'name': personName.isNotEmpty
                ? personName
                : (u['phoneNumber'] ?? 'Unnamed Lead'),
            'phone': u['phoneNumber'] ?? '',
            'shopName': u['shopName'] ?? '',
            'villageArea': u['address']?['villageArea'] ?? '',
            'addressLine2': u['address']?['addressLine2'] ?? '',
            'city': u['address']?['cityTehsil'] ?? '',
            'state': u['address']?['state'] ?? u['state'] ?? '',
            'pincode': u['address']?['pincode'] ?? '',
            'activity': u['updatedAt'] != null
                ? _formatTimeAgo(u['updatedAt'])
                : '-',
            'agent': agentName,
            'agentId': resolvedAgentId,
            'source': u['source'] ?? 'App',
            'processingStatus':
                u['kycStatus'] == 'pending' || u['kycStatus'] == 'submitted'
                ? 'KYC Pending'
                : (resolvedAgentId != null ? 'Assigned' : 'Unassigned'),
            'kycStatus': u['kycStatus'] ?? 'pending',
            'gstNumber': u['gstNumber'] ?? '',
            'userType': u['userType'] ?? '',
            'licenceImage': u['licenceImage'] ?? u['gstCertificate'] ?? u['document'] ?? '',
            'shopImage': u['shopImage'] ?? u['storeImage'] ?? '',
            'aadharFront': u['aadharFront'] ?? u['aadharImage'] ?? '',
            'aadharBack': u['aadharBack'] ?? '',
            'panCard': u['panCard'] ?? u['panImage'] ?? '',
            'status': u['status'] ?? u['leadStatus'] ?? 'prospect',
            'currentStage': u['currentStage'] ?? 'New',
            'lastActivityAt': u['lastActivityAt'] ?? u['updatedAt'],
            'nextFollowUpAt': u['nextFollowUpAt'],
            'notes': u['notes'] ?? u['leadNotes'] ?? '',
            'createdAt': u['createdAt'],
            'updatedAt': u['updatedAt'],
            'notesHistory': u['notesHistory'] ?? [],
            'rawUser': u,
          };
        })
        .toList();
  }

  static const List<String> _indianStatesAndUTs = [
    'Andhra Pradesh',
    'Arunachal Pradesh',
    'Assam',
    'Bihar',
    'Chhattisgarh',
    'Goa',
    'Gujarat',
    'Haryana',
    'Himachal Pradesh',
    'Jharkhand',
    'Karnataka',
    'Kerala',
    'Madhya Pradesh',
    'Maharashtra',
    'Manipur',
    'Meghalaya',
    'Mizoram',
    'Nagaland',
    'Odisha',
    'Punjab',
    'Rajasthan',
    'Sikkim',
    'Tamil Nadu',
    'Telangana',
    'Tripura',
    'Uttar Pradesh',
    'Uttarakhand',
    'West Bengal',
    // Union Territories
    'Andaman and Nicobar Islands',
    'Chandigarh',
    'Dadra and Nagar Haveli and Daman and Diu',
    'Delhi',
    'Jammu and Kashmir',
    'Ladakh',
    'Lakshadweep',
    'Puducherry',
  ];

  List<String> get stateOptions {
    return ['All States', ..._indianStatesAndUTs];
  }

  final List<String> sourceOptions = [
    'All Sources',
    'Meta Lead Form',
    'Organic',
    'Facebook Ads',
    'Instagram Ads',
    'Google Ads',
    'App',
    'KD Panel',
  ];

  Map<String, int> _computeSourceCounts(List<Map<String, dynamic>> leads) {
    final counts = <String, int>{
      'All Sources': leads.length,
      'Meta Lead Form': 0,
      'Organic': 0,
      'Facebook Ads': 0,
      'Instagram Ads': 0,
      'Google Ads': 0,
      'App': 0,
      'KD Panel': 0,
    };

    for (final l in leads) {
      final s = (l['source'] ?? 'App').toString().toLowerCase();
      if (s.contains('meta')) {
        counts['Meta Lead Form'] = (counts['Meta Lead Form'] ?? 0) + 1;
      } else if (s == 'organic') {
        counts['Organic'] = (counts['Organic'] ?? 0) + 1;
      } else if (s.contains('facebook')) {
        counts['Facebook Ads'] = (counts['Facebook Ads'] ?? 0) + 1;
      } else if (s.contains('instagram')) {
        counts['Instagram Ads'] = (counts['Instagram Ads'] ?? 0) + 1;
      } else if (s.contains('google')) {
        counts['Google Ads'] = (counts['Google Ads'] ?? 0) + 1;
      } else if (s.contains('panel')) {
        counts['KD Panel'] = (counts['KD Panel'] ?? 0) + 1;
      } else {
        counts['App'] = (counts['App'] ?? 0) + 1;
      }
    }

    return counts;
  }

  final List<String> dropdownOptions = [
    'All Time',
    'Last 1 Week',
    'Last 2 Weeks',
    'Last 3 Weeks',
    'Last 1 Month',
    'Last 3 Months',
    'Last 6 Months',
    'This Month',
  ];

  final List<String> filterChips = [
    'All',
    'Assigned',
    'Unassigned',
    'KYC Pending',
  ];

  final Map<String, String> statusMapping = {
    'Assigned': 'Assigned',
    'Unassigned': 'Unassigned',
  };

  List<Map<String, dynamic>> get filteredLeads {
    final state = context.read<LeadsBloc>().state;
    return _getFilteredLeads(allLeads, state);
  }

  List<Map<String, dynamic>> _getFilteredLeads(
    List<Map<String, dynamic>> leads,
    LeadsState state,
  ) {
    List<Map<String, dynamic>> result = leads;

    // 1. State Filtering
    if (state.selectedState != 'All States') {
      final filterState = state.selectedState.trim().toLowerCase();
      result = result.where((l) {
        final leadState = (l['state'] ?? '').toString().trim().toLowerCase();
        return leadState == filterState;
      }).toList();
    }

    // 1b. Source Filtering
    if (state.selectedSource != 'All Sources') {
      final filterSource = state.selectedSource.trim().toLowerCase();
      result = result.where((l) {
        final leadSource = (l['source'] ?? 'App').toString().trim().toLowerCase();
        if (filterSource == 'meta lead form') {
          return leadSource.contains('meta');
        } else if (filterSource == 'organic') {
          return leadSource == 'organic';
        } else if (filterSource.contains('facebook')) {
          return leadSource.contains('facebook');
        } else if (filterSource.contains('instagram')) {
          return leadSource.contains('instagram');
        } else if (filterSource.contains('google')) {
          return leadSource.contains('google');
        } else if (filterSource == 'app') {
          return leadSource == 'app';
        } else if (filterSource == 'kd panel') {
          return leadSource.contains('panel');
        }
        return leadSource == filterSource;
      }).toList();
    }

    // 2. Chip Filtering
    if (state.selectedFilterChip == 'All') {
      if (AuthService().isSales) {
        result = result
            .where((l) => l['agentId'] != null && l['kycStatus'] != 'verified')
            .toList();
      }
    } else if (state.selectedFilterChip == 'Unassigned') {
      result = result
          .where((l) => l['agentId'] == null && l['kycStatus'] != 'verified')
          .toList();
    } else if (state.selectedFilterChip == 'Assigned') {
      result = result
          .where((l) => l['agentId'] != null && l['kycStatus'] != 'verified')
          .toList();
    } else if (state.selectedFilterChip == 'KYC Pending') {
      result = result
          .where(
            (l) =>
                l['kycStatus'] == 'pending' || l['kycStatus'] == 'submitted',
          )
          .toList();
    } else if (state.selectedFilterChip == 'Deleted') {
      result = result.where((l) => l['isDeleted'] == true).toList();
    }

    // 3. Search Query
    final query = state.searchQuery.toLowerCase();
    if (query.isNotEmpty) {
      result = result.where((l) {
        return l['name'].toString().toLowerCase().contains(query) ||
            l['phone'].toString().toLowerCase().contains(query) ||
            l['city'].toString().toLowerCase().contains(query) ||
            l['state'].toString().toLowerCase().contains(query) ||
            l['source'].toString().toLowerCase().contains(query) ||
            l['agent'].toString().toLowerCase().contains(query);
      }).toList();
    }

    return result;
  }

  String _getRangeDisplay(
    PickerDateRange? selectedRange,
    String selectedTimeframe,
  ) {
    if (selectedRange != null &&
        selectedRange.startDate != null &&
        selectedRange.endDate != null) {
      final start = selectedRange.startDate!;
      final end = selectedRange.endDate!;
      final months = [
        'Jan',
        'Feb',
        'Mar',
        'Apr',
        'May',
        'Jun',
        'Jul',
        'Aug',
        'Sep',
        'Oct',
        'Nov',
        'Dec',
      ];
      return '${start.day.toString().padLeft(2, '0')} ${months[start.month - 1]} - ${end.day.toString().padLeft(2, '0')} ${months[end.month - 1]}';
    }
    return selectedTimeframe;
  }

  void _showSyncfusionDatePicker(PickerDateRange? initialRange) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        content: SizedBox(
          height: 400,
          width: 350,
          child: SfDateRangePicker(
            backgroundColor: Colors.white,
            selectionMode: DateRangePickerSelectionMode.range,
            showActionButtons: true,
            confirmText: 'Apply',
            cancelText: 'Cancel',
            selectionShape: DateRangePickerSelectionShape.rectangle,
            rangeSelectionColor: AppTheme.primaryColor.withValues(alpha: 0.12),
            startRangeSelectionColor: AppTheme.primaryColor,
            endRangeSelectionColor: AppTheme.primaryColor,
            initialSelectedRange: initialRange,
            onSubmit: (Object? val) {
              if (val is PickerDateRange &&
                  val.startDate != null &&
                  val.endDate != null) {
                context.read<LeadsBloc>().add(
                  UpdateLeadsFilterEvent(
                    selectedRange: val,
                    selectedTimeframe: '',
                  ),
                );
                Navigator.pop(context);
              }
            },
            onCancel: () => Navigator.pop(context),
          ),
        ),
      ),
    );
  }

  Widget _buildSkeletonLoading(bool isDesktop, bool isMobile) {
    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(
        horizontal: isDesktop ? 28 : 16,
        vertical: isDesktop ? 20 : 12,
      ),
      child: Shimmer.fromColors(
        baseColor: Colors.grey[200]!,
        highlightColor: Colors.white,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 40,
              width: 200,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: List.generate(
                isDesktop ? 4 : 2,
                (index) => Expanded(
                  child: Container(
                    height: 100,
                    margin: EdgeInsets.only(
                      right: index == (isDesktop ? 3 : 1) ? 0 : 12,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 32),
            Container(
              height: 40,
              width: double.infinity,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            const SizedBox(height: 16),
            Container(
              height: 500,
              width: double.infinity,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isDesktop = Responsive.isDesktop(context);
    final bool isMobile = Responsive.isMobile(context);

    return SelectionArea(
      child: BlocConsumer<LeadsBloc, LeadsState>(
          listener: (context, state) {
          if (_searchController.text != state.searchQuery) {
            _searchController.text = state.searchQuery;
          }
          if (state.errorMessage != null) {
            NavigationService.messengerKey.currentState?.showSnackBar(
              SnackBar(
                content: Text(state.errorMessage!),
                backgroundColor: AppTheme.error,
              ),
            );
            _leadsBloc?.add(const ClearLeadsMessageEvent());
          }
          if (state.actionSuccessMessage != null) {
            NavigationService.messengerKey.currentState?.showSnackBar(
              SnackBar(
                content: Text(state.actionSuccessMessage!),
                backgroundColor: AppTheme.success,
              ),
            );
            _leadsBloc?.add(const ClearLeadsMessageEvent());
          }
        },
        builder: (context, state) {
          final allLeadsData = _getAllLeads(state.allRawUsers, state.salesAgents);

          // Date Filtering (Global for page)
          DateTime? startDate;
          DateTime? endDate;

          if (state.selectedRange != null && state.selectedRange!.startDate != null) {
            startDate = state.selectedRange!.startDate;
            endDate = state.selectedRange!.endDate ?? state.selectedRange!.startDate;
            endDate = DateTime(endDate!.year, endDate.month, endDate.day, 23, 59, 59);
          } else if (state.selectedTimeframe.isNotEmpty && state.selectedTimeframe != 'All Time') {
            final now = DateTime.now();
            endDate = now;
            switch (state.selectedTimeframe) {
              case 'Last 1 Week': startDate = now.subtract(const Duration(days: 7)); break;
              case 'Last 2 Weeks': startDate = now.subtract(const Duration(days: 14)); break;
              case 'Last 3 Weeks': startDate = now.subtract(const Duration(days: 21)); break;
              case 'Last 1 Month': startDate = DateTime(now.year, now.month - 1, now.day); break;
              case 'Last 3 Months': startDate = DateTime(now.year, now.month - 3, now.day); break;
              case 'Last 6 Months': startDate = DateTime(now.year, now.month - 6, now.day); break;
              case 'This Month': startDate = DateTime(now.year, now.month, 1); break;
            }
          }

          var dateFilteredLeads = allLeadsData;
          if (startDate != null && endDate != null) {
            dateFilteredLeads = allLeadsData.where((l) {
              final dateStr = l['createdAt'] ?? l['updatedAt'];
              if (dateStr == null) return false;
              try {
                final date = DateTime.parse(dateStr).toLocal();
                return date.isAfter(startDate!) && date.isBefore(endDate!);
              } catch (e) {
                return false;
              }
            }).toList();
          }

          final filteredLeadsData = _getFilteredLeads(dateFilteredLeads, state);

          final verifiedDealersCount = state.allRawUsers.where((u) {
            final role = u['role'] ?? 'user';
            final kycStatus = u['kycStatus'] ?? 'pending';
            final isVerifiedDealer = role == 'user' && kycStatus == 'verified';
            if (!isVerifiedDealer) return false;

            if (AuthService().isSales) {
              final dynamic assignedAgent = u['assignedAgent'];
              final String? assignedAgentId = _normalizeId(assignedAgent?['_id'] ?? assignedAgent?['\$oid'] ?? assignedAgent);
              final bool matches = assignedAgentId != null && assignedAgentId != '-' && assignedAgentId == AuthService().currentUserId;
              return matches;
            }
            return true;
          }).length;

          final Widget body = Builder(
            builder: (context) => (state.status == LeadsStatus.loading && state.allRawUsers.isEmpty)
                ? _buildSkeletonLoading(isDesktop, isMobile)
                : CustomScrollView(
                    slivers: [
                            SliverPadding(
                              padding: EdgeInsets.symmetric(
                                horizontal: isDesktop ? 28 : 16,
                                vertical: isDesktop ? 20 : 12,
                              ),
                              sliver: SliverToBoxAdapter(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const SizedBox(height: 4),
                                    if (isMobile)
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          if (!widget.isStandalone) ...[
                                            Text(
                                              'Leads',
                                              style: AppTheme.headingXL.copyWith(
                                                letterSpacing: -0.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            const SizedBox(height: 12),
                                          ],
                                            Row(
                                            children: [
                                              Expanded(
                                                child: SelectionContainer.disabled(
                                                  child: _buildTimeframeRow(
                                                    isMobile,
                                                    state,
                                                  ),
                                                ),
                                              ),
                                              if (AuthService().isAdmin ||
                                                  AuthService().hasLeadPermission('create')) ...[
                                                const SizedBox(width: 8),
                                                SelectionContainer.disabled(
                                                  child: Container(
                                                    height: 38,
                                                    decoration: BoxDecoration(
                                                      color: AppTheme.primaryColor,
                                                      borderRadius: BorderRadius.circular(10),
                                                    ),
                                                    child: IconButton(
                                                      padding: const EdgeInsets.symmetric(horizontal: 10),
                                                      onPressed: () => _openCreateLeadDialog(context, state),
                                                      icon: const Icon(Icons.person_add_rounded, size: 18, color: Colors.white),
                                                      tooltip: 'Create Lead',
                                                    ),
                                                  ),
                                                ),
                                              ],
                                              const SizedBox(width: 8),
                                              SelectionContainer.disabled(
                                                child: Container(
                                                  height: 38,
                                                  width: 38,
                                                  decoration: BoxDecoration(
                                                    color: Colors.white,
                                                    borderRadius: BorderRadius.circular(10),
                                                    border: Border.all(
                                                      color: AppTheme.borderColor,
                                                    ),
                                                  ),
                                                  child: IconButton(
                                                    padding: EdgeInsets.zero,
                                                    onPressed: _isImporting ? null : _importLeadsFromCSV,
                                                    icon: _isImporting
                                                        ? const SizedBox(
                                                            width: 16,
                                                            height: 16,
                                                            child: CircularProgressIndicator(
                                                              strokeWidth: 2,
                                                              color: AppTheme.primaryColor,
                                                            ),
                                                          )
                                                        : const Icon(Icons.upload_file, size: 18, color: AppTheme.primaryColor),
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              SelectionContainer.disabled(
                                                child: Container(
                                                  height: 38,
                                                  width: 38,
                                                  decoration: BoxDecoration(
                                                    color: Colors.white,
                                                    borderRadius: BorderRadius.circular(10),
                                                    border: Border.all(
                                                      color: AppTheme.borderColor,
                                                    ),
                                                  ),
                                                  child: IconButton(
                                                    padding: EdgeInsets.zero,
                                                    onPressed: _isExporting
                                                        ? null
                                                        : _exportLeadsToCSV,
                                                    icon: _isExporting
                                                        ? const SizedBox(
                                                            width: 16,
                                                            height: 16,
                                                            child:
                                                                CircularProgressIndicator(
                                                                  strokeWidth: 2,
                                                                  color:
                                                                      AppTheme.primaryColor,
                                                                ),
                                                          )
                                                        : const Icon(
                                                            Icons.download_rounded,
                                                            size: 18,
                                                            color: AppTheme.primaryColor,
                                                          ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      )
                                    else
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          if (!widget.isStandalone)
                                            Text(
                                              AuthService().isSales
                                                  ? 'My Assigned Leads'
                                                  : 'Leads Management',
                                              style: AppTheme.headingXL.copyWith(
                                                letterSpacing: -0.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            )
                                          else
                                            const SizedBox.shrink(),
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              if (AuthService().isAdmin ||
                                                  AuthService().hasLeadPermission('create')) ...[
                                                SelectionContainer.disabled(
                                                  child: ElevatedButton.icon(
                                                    onPressed: () => _openCreateLeadDialog(context, state),
                                                    icon: const Icon(Icons.person_add_rounded, size: 18),
                                                    label: Text(
                                                      'Create Lead',
                                                      style: GoogleFonts.outfit(
                                                        fontWeight: FontWeight.bold,
                                                        color: Colors.white,
                                                      ),
                                                    ),
                                                    style: ElevatedButton.styleFrom(
                                                      backgroundColor: AppTheme.primaryColor,
                                                      foregroundColor: Colors.white,
                                                      elevation: 0,
                                                      padding: const EdgeInsets.symmetric(
                                                        horizontal: 16,
                                                        vertical: 12,
                                                      ),
                                                      shape: RoundedRectangleBorder(
                                                        borderRadius: BorderRadius.circular(12),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 12),
                                              ],
                                              SelectionContainer.disabled(
                                                child: TextButton.icon(
                                                  onPressed: _downloadSampleCSV,
                                                  icon: const Icon(Icons.help_outline, size: 16),
                                                  label: Text(
                                                    'Sample',
                                                    style: GoogleFonts.outfit(
                                                      fontWeight: FontWeight.bold,
                                                      color: AppTheme.primaryColor,
                                                      fontSize: 12,
                                                    ),
                                                  ),
                                                  style: TextButton.styleFrom(
                                                    foregroundColor: AppTheme.primaryColor,
                                                    padding: const EdgeInsets.symmetric(horizontal: 8),
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 4),
                                              SelectionContainer.disabled(
                                                child: OutlinedButton.icon(
                                                  onPressed: _isImporting ? null : _importLeadsFromCSV,
                                                  icon: _isImporting
                                                      ? const SizedBox(
                                                          width: 14,
                                                          height: 14,
                                                          child: CircularProgressIndicator(
                                                            strokeWidth: 2,
                                                            color: AppTheme.primaryColor,
                                                          ),
                                                        )
                                                      : const Icon(Icons.upload_file, size: 16),
                                                  label: Text(
                                                    _isImporting ? 'Importing...' : 'Import',
                                                    style: GoogleFonts.outfit(
                                                      fontWeight: FontWeight.bold,
                                                      color: AppTheme.primaryColor,
                                                    ),
                                                  ),
                                                  style: OutlinedButton.styleFrom(
                                                    side: const BorderSide(
                                                      color: AppTheme.primaryColor,
                                                      width: 1.5,
                                                    ),
                                                    padding: const EdgeInsets.symmetric(
                                                      horizontal: 16,
                                                      vertical: 12,
                                                    ),
                                                    shape: RoundedRectangleBorder(
                                                      borderRadius: BorderRadius.circular(12),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 12),
                                              SelectionContainer.disabled(
                                                child: OutlinedButton.icon(
                                                  onPressed: _isExporting
                                                      ? null
                                                      : _exportLeadsToCSV,
                                                  icon: _isExporting
                                                      ? const SizedBox(
                                                          width: 14,
                                                          height: 14,
                                                          child: CircularProgressIndicator(
                                                            strokeWidth: 2,
                                                            color: AppTheme.primaryColor,
                                                          ),
                                                        )
                                                      : const Icon(
                                                          Icons.download,
                                                          size: 16,
                                                        ),
                                                  label: Text(
                                                    _isExporting
                                                        ? 'Exporting...'
                                                        : 'Export CSV',
                                                    style: GoogleFonts.outfit(
                                                      fontWeight: FontWeight.bold,
                                                      color: AppTheme.primaryColor,
                                                    ),
                                                  ),
                                                  style: OutlinedButton.styleFrom(
                                                    side: const BorderSide(
                                                      color: AppTheme.primaryColor,
                                                      width: 1.5,
                                                    ),
                                                    padding: const EdgeInsets.symmetric(
                                                      horizontal: 16,
                                                      vertical: 12,
                                                    ),
                                                    shape: RoundedRectangleBorder(
                                                      borderRadius: BorderRadius.circular(
                                                        12,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 12),
                                              SelectionContainer.disabled(child: _buildTimeframeRow(isMobile, state)),
                                            ],
                                          ),
                                        ],
                                      ),
                                    const SizedBox(height: 16),
                                    SelectionContainer.disabled(
                                      child: _MasterLeadsAnalyticsHeader(
                                        state: state,
                                        leads: dateFilteredLeads,
                                        verifiedDealersCount: (state.selectedTimeframe == 'All Time' || (state.selectedTimeframe.isEmpty && state.selectedRange == null))
                                            ? verifiedDealersCount
                                            : dateFilteredLeads.where((l) => l['kycStatus'] == 'verified').length,
                                        isMobile: isMobile,
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                    SelectionContainer.disabled(
                                      child: LeadsAttentionBanner(
                                        unassignedCount: dateFilteredLeads
                                            .where((l) =>
                                                l['agentId'] == null &&
                                                l['kycStatus'] != 'verified')
                                            .length,
                                        isMobile: isMobile,
                                        onAssignNow: () {
                                          context.read<LeadsBloc>().add(
                                                const UpdateLeadsFilterEvent(
                                                  selectedFilterChip:
                                                      'Unassigned',
                                                  currentPage: 1,
                                                ),
                                              );
                                        },
                                      ),
                                    ),
                                    SelectionContainer.disabled(
                                      child: LeadsLifecycleFunnel(
                                        selectedFilterChip:
                                            state.selectedFilterChip,
                                        dateFilteredLeads: dateFilteredLeads,
                                        isMobile: isMobile,
                                        searchField: _buildSearchField(
                                            isMobile ? double.infinity : 250),
                                        stateDropdown: _buildFilterDropdown(
                                          'All States',
                                          isMobile ? double.infinity : 160,
                                          stateOptions,
                                          state.selectedState,
                                          (val) {
                                            context.read<LeadsBloc>().add(
                                                  UpdateLeadsFilterEvent(
                                                    selectedState: val!,
                                                    currentPage: 1,
                                                  ),
                                                );
                                          },
                                          isMobile: isMobile,
                                        ),
                                        sourceDropdown: _buildFilterDropdown(
                                          'All Sources',
                                          isMobile ? double.infinity : 185,
                                          sourceOptions,
                                          state.selectedSource,
                                          (val) {
                                            context.read<LeadsBloc>().add(
                                                  UpdateLeadsFilterEvent(
                                                    selectedSource: val!,
                                                    currentPage: 1,
                                                  ),
                                                );
                                          },
                                          counts: _computeSourceCounts(dateFilteredLeads),
                                          isMobile: isMobile,
                                        ),
                                        onChipSelected: (chip) {
                                          context.read<LeadsBloc>().add(
                                                UpdateLeadsFilterEvent(
                                                  selectedFilterChip: chip,
                                                  currentPage: 1,
                                                  searchQuery: '',
                                                ),
                                              );
                                          _searchController.clear();
                                        },
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                  ],
                                ),
                              ),
                            ),
                            SliverPadding(
                              padding: EdgeInsets.symmetric(horizontal: isDesktop ? 28 : 16),
                              sliver: SliverToBoxAdapter(
                                child: _LeadsTableCard(
                                  leads: filteredLeadsData,
                                  totalEntries: filteredLeadsData.length,
                                  isMobile: isMobile,
                                  salesAgents: state.salesAgents,
                                  onAssignAgent: _assignAgent,
                                  onBulkAssignAgent: _bulkAssignAgent,
                                  onEditLead: _editLead,
                                  onDeleteLead: _deleteLead,
                                  onInspectLead: (lead) {
                                    final isVerified =
                                        lead['kycStatus'] == 'verified';
                                    final route = isVerified
                                        ? '/dealers/profile'
                                        : '/leads/profile';
                                    Navigator.pushNamed(
                                      context,
                                      route,
                                      arguments: lead,
                                    );
                                  },
                                ),
                              ),
                            ),
                            const SliverToBoxAdapter(child: SizedBox(height: 40)),
                          ],
                        ),
          );

          final Widget fullView = Stack(
            children: [
              body,
              LeadsInspectorDrawer(
                lead: _inspectingLead,
                salesAgents: state.salesAgents,
                onAssignAgent: (userId, agentId) {
                  _assignAgent(userId, agentId);
                  setState(() {
                    if (_inspectingLead != null &&
                        (_inspectingLead!['id'] == userId ||
                            _inspectingLead!['_id'] == userId)) {
                      _inspectingLead!['agentId'] = agentId;
                    }
                  });
                },
                onClose: () => setState(() => _inspectingLead = null),
                onLeadUpdated: () {
                  context.read<LeadsBloc>().add(
                        const FetchLeadsDataEvent(forceRefresh: true),
                      );
                },
              ),
            ],
          );

          if (widget.isStandalone) {
            return Scaffold(
              backgroundColor: AppTheme.backgroundColor,
              appBar: AppBar(
                title: Text(
                  'Leads Management',
                  style: GoogleFonts.outfit(
                    fontWeight: FontWeight.bold,
                    color: AppTheme.textPrimary,
                  ),
                ),
                backgroundColor: Colors.white,
                foregroundColor: AppTheme.textPrimary,
                elevation: 0,
                bottom: const PreferredSize(
                  preferredSize: Size.fromHeight(1),
                  child: Divider(height: 1, color: AppTheme.lightBorderColor),
                ),
              ),
              body: fullView,
            );
          }

          return fullView;
        },
      ),
    );
  }

  Widget _buildTimeframeRow(bool isMobile, LeadsState state) {
    return Container(
      height: isMobile ? 38 : 42,
      padding: const EdgeInsets.only(left: 12, right: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(isMobile ? 10 : 12),
        border: Border.all(color: AppTheme.borderColor),
        boxShadow: AppTheme.cardShadow,
      ),
      child: Row(
        mainAxisSize: isMobile ? MainAxisSize.max : MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: () => _showSyncfusionDatePicker(state.selectedRange),
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Icon(
                  Icons.calendar_month_outlined,
                  size: isMobile ? 16 : 18,
                  color: AppTheme.textSecondary,
                ),
              ),
            ),
          ),
          Container(
            width: 1,
            height: 16,
            margin: const EdgeInsets.symmetric(horizontal: 6),
            color: AppTheme.borderColor.withValues(alpha: 0.6),
          ),
          if (isMobile)
            Expanded(
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: null,
                  isExpanded: true,
                  isDense: true,
                  padding: EdgeInsets.zero,
                  hint: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          _getRangeDisplay(
                            state.selectedRange,
                            state.selectedTimeframe,
                          ),
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                          style: GoogleFonts.outfit(
                            fontSize: 12,
                            color: AppTheme.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const Icon(
                        Icons.keyboard_arrow_down,
                        size: 16,
                        color: AppTheme.textSecondary,
                      ),
                    ],
                  ),
                  icon: const SizedBox.shrink(),
                  onChanged: (String? newValue) {
                    if (newValue != null) {
                      context.read<LeadsBloc>().add(
                        UpdateLeadsFilterEvent(
                          selectedTimeframe: newValue,
                          resetRange: true,
                        ),
                      );
                    }
                  },
                  items: dropdownOptions
                      .map<DropdownMenuItem<String>>(
                        (String value) => DropdownMenuItem<String>(
                          value: value,
                          child: Text(
                            value,
                            style: GoogleFonts.outfit(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
            )
          else
            DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: null,
                isExpanded: false,
                isDense: true,
                padding: EdgeInsets.zero,
                hint: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: Text(
                        _getRangeDisplay(
                          state.selectedRange,
                          state.selectedTimeframe,
                        ),
                        style: GoogleFonts.outfit(
                          fontSize: 13,
                          color: AppTheme.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.only(left: 2, right: 2),
                      child: Icon(
                        Icons.keyboard_arrow_down,
                        size: 18,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
                icon: const SizedBox.shrink(),
                onChanged: (String? newValue) {
                  if (newValue != null) {
                    context.read<LeadsBloc>().add(
                      UpdateLeadsFilterEvent(
                        selectedTimeframe: newValue,
                        resetRange: true,
                      ),
                    );
                  }
                },
                items: dropdownOptions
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
        ],
      ),
    );
  }

  List<String> get activeFilterChips {
    if (AuthService().isSales) {
      return [
        'All',
        'Assigned',
        'KYC Pending',
        'Deleted',
      ];
    }
    return [
      'All',
      'Assigned',
      'Unassigned',
      'KYC Pending',
      'Deleted',
    ];
  }

  Widget _buildFilterDropdown(
    String hint,
    double? width,
    List<String> options,
    String currentValue,
    ValueChanged<String?> onChanged, {
    Map<String, int>? counts,
    bool isMobile = false,
  }) {
    return Container(
      height: isMobile ? 38 : 42,
      width: width,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(isMobile ? 10 : 12),
        border: Border.all(color: AppTheme.borderColor),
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
          value: options.contains(currentValue) ? currentValue : null,
          isExpanded: true,
          padding: EdgeInsets.zero,
          hint: Text(
            hint,
            style: GoogleFonts.outfit(
              color: AppTheme.textSecondary,
              fontSize: isMobile ? 12 : 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          icon: const Icon(
            Icons.keyboard_arrow_down,
            size: 18,
            color: AppTheme.textSecondary,
          ),
          onChanged: onChanged,
          items: options
              .map<DropdownMenuItem<String>>(
                (String value) => DropdownMenuItem<String>(
                  value: value,
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          value,
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                          style: GoogleFonts.outfit(
                            fontSize: isMobile ? 12 : 13,
                            fontWeight: FontWeight.w500,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ),
                      if (counts != null && counts.containsKey(value)) ...[
                        const SizedBox(width: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '${counts[value]}',
                            style: GoogleFonts.outfit(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              )
              .toList(),
        ),
      ),
    );
  }

  Widget _buildSearchField(double? width) {
    return Container(
      width: width,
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
              onChanged: (val) {
                _searchDebounceTimer?.cancel();
                _searchDebounceTimer =
                    Timer(const Duration(milliseconds: 200), () {
                  if (mounted) {
                    context.read<LeadsBloc>().add(
                          UpdateLeadsFilterEvent(
                            searchQuery: val,
                            currentPage: 1,
                          ),
                        );
                  }
                });
              },
              style: GoogleFonts.outfit(
                fontSize: 14,
                color: AppTheme.textPrimary,
                fontWeight: FontWeight.w600,
              ),
              decoration: InputDecoration(
                hintText: 'Search leads...',
                hintStyle: GoogleFonts.outfit(
                  fontSize: 14,
                  color: AppTheme.textSecondary.withValues(alpha: 0.7),
                  fontWeight: FontWeight.w500,
                ),
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
        ],
      ),
    );
  }
}


class _LeadsTableCard extends StatefulWidget {
  final List<Map<String, dynamic>> leads;
  final int totalEntries;
  final bool isMobile;
  final List<Map<String, dynamic>> salesAgents;
  final Function(String userId, String? agentId) onAssignAgent;
  final Function(List<String> userIds, String? agentId) onBulkAssignAgent;
  final Function(Map<String, dynamic> lead) onEditLead;
  final Function(String userId, String name) onDeleteLead;
  final Function(Map<String, dynamic> lead)? onInspectLead;

  const _LeadsTableCard({
    required this.leads,
    required this.totalEntries,
    required this.isMobile,
    required this.salesAgents,
    required this.onAssignAgent,
    required this.onBulkAssignAgent,
    required this.onEditLead,
    required this.onDeleteLead,
    this.onInspectLead,
  });

  @override
  State<_LeadsTableCard> createState() => _LeadsTableCardState();
}

class _LeadsTableCardState extends State<_LeadsTableCard> {
  String selectedAssign = 'Assign';
  String selectedStatus = 'Status';
  final Set<String> _selectedLeadIds = {};
  int get _currentPage => context.read<LeadsBloc>().state.currentPage;
  int get _pageSize => context.read<LeadsBloc>().state.pageSize;

  Future<void> _handleBulkAssign(String? agentId) async {
    final agentName = agentId == null
        ? 'None'
        : widget.salesAgents.firstWhere(
                (a) => a['_id'] == agentId,
                orElse: () => <String, dynamic>{},
              )['firstName'] ??
              'Agent';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Confirm Bulk Assignment',
          style: GoogleFonts.outfit(
            fontWeight: FontWeight.bold,
            color: AppTheme.textPrimary,
          ),
        ),
        content: Text(
          'Are you sure you want to assign ${agentId == null ? "no agent" : "sales agent \"$agentName\""} to ${_selectedLeadIds.length} selected leads?',
          style: GoogleFonts.outfit(color: AppTheme.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              'Cancel',
              style: GoogleFonts.outfit(
                color: AppTheme.textSecondary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primaryColor,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text(
              'Confirm',
              style: GoogleFonts.outfit(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final ids = _selectedLeadIds.toList();
      setState(() {
        _selectedLeadIds.clear();
      });
      await widget.onBulkAssignAgent(ids, agentId);
    }
  }

  Widget _buildBulkActionsControls() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '${_selectedLeadIds.length} selected',
          style: GoogleFonts.outfit(
            fontSize: widget.isMobile ? 12 : 13,
            color: AppTheme.primaryColor,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(width: 12),
        Container(
          height: widget.isMobile ? 32 : 36,
          padding: const EdgeInsets.only(left: 12, right: 6),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: AppTheme.primaryColor.withValues(alpha: 0.5),
            ),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              padding: EdgeInsets.zero,
              isExpanded: false,
              isDense: true,
              hint: Text(
                'Bulk Action',
                style: GoogleFonts.outfit(
                  fontSize: widget.isMobile ? 11 : 12,
                  color: AppTheme.primaryColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
              value: null,
              icon: Padding(
                padding: const EdgeInsets.only(left: 4, right: 4),
                child: Icon(
                  Icons.keyboard_arrow_down,
                  size: widget.isMobile ? 14 : 16,
                  color: AppTheme.primaryColor,
                ),
              ),
              items: [
                DropdownMenuItem<String>(
                  value: 'unassign',
                  child: Text(
                    'Unassign Agent',
                    style: GoogleFonts.outfit(
                      fontSize: widget.isMobile ? 11 : 12,
                      color: AppTheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                ...widget.salesAgents.map((agent) {
                  final name =
                      '${agent['firstName'] ?? ''} ${agent['lastName'] ?? ''}'
                          .trim();
                  return DropdownMenuItem<String>(
                    value: agent['_id'],
                    child: Text(
                      name.isNotEmpty ? name : (agent['phoneNumber'] ?? ''),
                      style: GoogleFonts.outfit(
                        fontSize: widget.isMobile ? 11 : 12,
                        color: AppTheme.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  );
                }),
              ],
              onChanged: AuthService().hasLeadPermission('reassign')
                  ? (val) {
                      if (val == 'unassign') {
                        _handleBulkAssign(null);
                      } else if (val != null) {
                        _handleBulkAssign(val);
                      }
                    }
                  : null,
            ),
          ),
        ),
        const SizedBox(width: 8),
        TextButton(
          onPressed: () {
            setState(() {
              _selectedLeadIds.clear();
            });
          },
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            minimumSize: Size(0, widget.isMobile ? 32 : 36),
          ),
          child: Text(
            'Clear',
            style: GoogleFonts.outfit(
              fontSize: widget.isMobile ? 11 : 12,
              color: AppTheme.textSecondary,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    );
  }

  @override
  void didUpdateWidget(_LeadsTableCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Removed automatic jump to page 1 on length change as it causes UX issues during edits/refreshes.
  }

  @override
  Widget build(BuildContext context) {
    final bool isDesktop = Responsive.isDesktop(context);

    // 1. Local Filtering for Table Controls (Status & Agent only)
    List<Map<String, dynamic>> tableLeads = widget.leads;

    // Filter by Assigned Agent (only for admin)
    if (AuthService().isAdmin &&
        selectedAssign != 'Assign' &&
        selectedAssign != 'All') {
      tableLeads = tableLeads.where((l) {
        if (selectedAssign == 'Unassigned') return l['agentId'] == null;
        return l['agent'].toString().toLowerCase().contains(
          selectedAssign.toLowerCase(),
        );
      }).toList();
    }

    // Filter by Status
    if (selectedStatus != 'Status' && selectedStatus != 'All') {
      tableLeads = tableLeads.where((l) {
        final status = l['status'] ?? 'prospect';
        String dbStatus = status.toString().toLowerCase();
        String filterStatus = selectedStatus.toLowerCase();
        if (filterStatus == 'interested') filterStatus = 'intrested';
        if (filterStatus == 'connected but not interested')
          filterStatus = 'connected but not intrested';
        return dbStatus == filterStatus;
      }).toList();
    }

    final total = tableLeads.length;
    final totalPages = (total / _pageSize).ceil();
    final currentPage = _currentPage.clamp(1, totalPages > 0 ? totalPages : 1);
    final startIndex = (currentPage - 1) * _pageSize;
    final endIndex = (startIndex + _pageSize) > total
        ? total
        : (startIndex + _pageSize);
    final paginatedLeads = total == 0
        ? <Map<String, dynamic>>[]
        : tableLeads.sublist(startIndex, endIndex);

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppTheme.borderRadiusLarge),
        border: Border.all(color: AppTheme.borderColor.withValues(alpha: 0.5)),
        boxShadow: AppTheme.softShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: widget.isMobile
                ? const EdgeInsets.all(16)
                : const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
            child: isDesktop
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Lead Records',
                        style: AppTheme.headingMD.copyWith(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textPrimary,
                          letterSpacing: -0.5,
                        ),
                      ),
                      _selectedLeadIds.isNotEmpty
                          ? SelectionContainer.disabled(child: _buildBulkActionsControls())
                          : SelectionContainer.disabled(child: _buildCombinedControls()),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Lead Records',
                        style: GoogleFonts.outfit(
                          fontSize: widget.isMobile ? 15 : 16,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textPrimary,
                          letterSpacing: widget.isMobile ? 0.2 : 0.0,
                        ),
                      ),
                      const SizedBox(height: 16),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: SelectionContainer.disabled(
                          child: _selectedLeadIds.isNotEmpty
                              ? _buildBulkActionsControls()
                              : _buildCombinedControls(),
                        ),
                      ),
                    ],
                  ),
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              final double minTableWidth = widget.isMobile ? 1200.0 : (AuthService().isAdmin ? 1200.0 : 1000.0);
              final double width = constraints.maxWidth > minTableWidth ? constraints.maxWidth : minTableWidth;
              return ScrollConfiguration(
                behavior: ScrollConfiguration.of(context).copyWith(scrollbars: true),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: width,
                    child: _LeadsTable(
                      leads: paginatedLeads,
                      isMobile: widget.isMobile,
                      salesAgents: widget.salesAgents,
                      onAssignAgent: widget.onAssignAgent,
                      onEditLead: widget.onEditLead,
                      onDeleteLead: widget.onDeleteLead,
                      onInspectLead: widget.onInspectLead,
                      selectedLeadIds: _selectedLeadIds,
                      isSubmitting:
                          context.read<LeadsBloc>().state.status ==
                          LeadsStatus.submitting,
                      onSelectionChanged: () {
                        setState(() {});
                      },
                    ),
                  ),
                ),
              );
            },
          ),
          SelectionContainer.disabled(child: _buildTableFooter(widget.isMobile, currentPage, total)),
        ],
      ),
    );
  }

  Widget _buildCombinedControls() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (AuthService().isAdmin)
          _buildTableDropdown('Assign', selectedAssign, [
            'All',
            'Unassigned',
            ...widget.salesAgents.map(
              (agent) =>
                  '${agent['firstName'] ?? ''} ${agent['lastName'] ?? ''}'
                      .trim(),
            ),
          ], (val) => setState(() => selectedAssign = val!)),
        if (AuthService().isAdmin) const SizedBox(width: 12),
        _buildTableDropdown('Status', selectedStatus, [
          'All',
          'KYC Pending',
          'Call Not Picked',
          'Connected But Not Interested',
          'Quotation Sent',
          'Negotiation',
          'Follow-up',
          'Lost',
          'Interested',
          'Customer Busy',
          'Call Switch Off',
          'Prospect',
        ], (val) => setState(() => selectedStatus = val!)),
      ],
    );
  }

  Widget _buildTableDropdown(
    String hint,
    String current,
    List<String> options,
    ValueChanged<String?> onChanged,
  ) {
    return Container(
      height: widget.isMobile ? 32 : 36,
      padding: const EdgeInsets.only(left: 12, right: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          padding: EdgeInsets.zero,
          isExpanded: false,
          isDense: true,
          hint: Text(
            hint,
            style: GoogleFonts.outfit(
              fontSize: widget.isMobile ? 11 : 12,
              color: AppTheme.textPrimary.withValues(alpha: 0.8),
              fontWeight: FontWeight.w600,
            ),
          ),
          value: options.contains(current) ? current : null,
          icon: Padding(
            padding: const EdgeInsets.only(left: 4, right: 4),
            child: Icon(
              Icons.keyboard_arrow_down,
              size: widget.isMobile ? 14 : 16,
              color: AppTheme.textSecondary,
            ),
          ),
          items: options
              .map(
                (e) => DropdownMenuItem(
                  value: e,
                  child: Text(
                    e,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                    style: GoogleFonts.outfit(
                      fontSize: widget.isMobile ? 11 : 12,
                      color: AppTheme.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              )
              .toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }

  Widget _buildPageSizeSelector() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Show',
          style: GoogleFonts.outfit(
            fontSize: 12,
            color: AppTheme.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(width: 8),
        Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: AppTheme.borderColor),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<int>(
              value: _pageSize,
              icon: const Icon(
                Icons.arrow_drop_down,
                size: 18,
                color: AppTheme.textSecondary,
              ),
              style: GoogleFonts.outfit(
                fontSize: 11,
                color: AppTheme.textPrimary,
                fontWeight: FontWeight.w700,
              ),
              dropdownColor: Colors.white,
              items: [10, 50, 100, 150, 200]
                  .map<DropdownMenuItem<int>>(
                    (int val) =>
                        DropdownMenuItem<int>(value: val, child: Text('$val')),
                  )
                  .toList(),
              onChanged: (int? newValue) {
                if (newValue != null) {
                  context.read<LeadsBloc>().add(
                    UpdateLeadsFilterEvent(pageSize: newValue, currentPage: 1),
                  );
                }
              },
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          'entries',
          style: GoogleFonts.outfit(
            fontSize: 12,
            color: AppTheme.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _buildTableFooter(bool isMobile, int currentPage, int total) {
    final start = total == 0 ? 0 : (currentPage - 1) * _pageSize + 1;
    final end = (currentPage * _pageSize) > total
        ? total
        : (currentPage * _pageSize);

    final footerPadding = isMobile
        ? const EdgeInsets.symmetric(horizontal: 16, vertical: 12)
        : const EdgeInsets.symmetric(horizontal: 12, vertical: 12);

    return Container(
      padding: footerPadding,
      decoration: const BoxDecoration(
        color: Color(0xFFF9FAFB),
        borderRadius: BorderRadius.vertical(
          bottom: Radius.circular(AppTheme.borderRadiusLarge),
        ),
      ),
      child: isMobile
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    Text(
                      'Showing $start to $end of $total entries',
                      style: GoogleFonts.outfit(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    _buildPageSizeSelector(),
                  ],
                ),
                const SizedBox(height: 12),
                _buildPaginationControls(currentPage, total),
              ],
            )
          : Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Showing $start to $end of $total entries',
                      style: GoogleFonts.outfit(
                        fontSize: 13,
                        color: AppTheme.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 20),
                    _buildPageSizeSelector(),
                  ],
                ),
                _buildPaginationControls(currentPage, total),
              ],
            ),
    );
  }

  Widget _buildPaginationControls(int currentPage, int total) {
    final int totalPages = (total / _pageSize).ceil();
    final int displayPages = totalPages > 0 ? totalPages : 1;

    List<Widget> pageButtons = [];

    if (displayPages <= 5) {
      for (int i = 1; i <= displayPages; i++) {
        pageButtons.add(
          _PageNumberButton(
            page: i,
            isActive: currentPage == i,
            onTap: () {
              context.read<LeadsBloc>().add(
                UpdateLeadsFilterEvent(currentPage: i),
              );
            },
          ),
        );
        if (i < displayPages) {
          pageButtons.add(const SizedBox(width: 8));
        }
      }
    } else {
      pageButtons.add(
        _PageNumberButton(
          page: 1,
          isActive: currentPage == 1,
          onTap: () {
            context.read<LeadsBloc>().add(
              const UpdateLeadsFilterEvent(currentPage: 1),
            );
          },
        ),
      );
      pageButtons.add(const SizedBox(width: 8));

      if (currentPage > 3) {
        pageButtons.add(
          Text(
            '...',
            style: GoogleFonts.outfit(
              color: AppTheme.textSecondary,
              fontWeight: FontWeight.bold,
            ),
          ),
        );
        pageButtons.add(const SizedBox(width: 8));
      }

      final start = (currentPage - 1).clamp(2, displayPages - 1);
      final end = (currentPage + 1).clamp(2, displayPages - 1);

      for (int i = start; i <= end; i++) {
        if (i > 1 && i < displayPages) {
          pageButtons.add(
            _PageNumberButton(
              page: i,
              isActive: currentPage == i,
              onTap: () {
                context.read<LeadsBloc>().add(
                  UpdateLeadsFilterEvent(currentPage: i),
                );
              },
            ),
          );
          pageButtons.add(const SizedBox(width: 8));
        }
      }

      if (currentPage < displayPages - 2) {
        pageButtons.add(
          Text(
            '...',
            style: GoogleFonts.outfit(
              color: AppTheme.textSecondary,
              fontWeight: FontWeight.bold,
            ),
          ),
        );
        pageButtons.add(const SizedBox(width: 8));
      }

      pageButtons.add(
        _PageNumberButton(
          page: displayPages,
          isActive: currentPage == displayPages,
          onTap: () {
            context.read<LeadsBloc>().add(
              UpdateLeadsFilterEvent(currentPage: displayPages),
            );
          },
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _PaginationButton(
          onTap: currentPage > 1
              ? () {
                  context.read<LeadsBloc>().add(
                    UpdateLeadsFilterEvent(currentPage: currentPage - 1),
                  );
                }
              : null,
          icon: Icons.chevron_left,
          isDisabled: currentPage <= 1,
        ),
        const SizedBox(width: 12),
        ...pageButtons,
        const SizedBox(width: 12),
        _PaginationButton(
          onTap: currentPage < displayPages
              ? () {
                  context.read<LeadsBloc>().add(
                    UpdateLeadsFilterEvent(currentPage: currentPage + 1),
                  );
                }
              : null,
          icon: Icons.chevron_right,
          isDisabled: currentPage >= displayPages,
        ),
      ],
    );
  }
}

class _LeadsTable extends StatefulWidget {
  final List<Map<String, dynamic>> leads;
  final bool isMobile;
  final List<Map<String, dynamic>> salesAgents;
  final Function(String userId, String? agentId) onAssignAgent;
  final Function(Map<String, dynamic> lead) onEditLead;
  final Function(String userId, String name) onDeleteLead;
  final Function(Map<String, dynamic> lead)? onInspectLead;
  final Set<String> selectedLeadIds;
  final VoidCallback onSelectionChanged;
  final bool isSubmitting;

  const _LeadsTable({
    required this.leads,
    required this.isMobile,
    required this.salesAgents,
    required this.onAssignAgent,
    required this.onEditLead,
    required this.onDeleteLead,
    this.onInspectLead,
    required this.selectedLeadIds,
    required this.onSelectionChanged,
    this.isSubmitting = false,
  });

  @override
  State<_LeadsTable> createState() => _LeadsTableState();
}

class _LeadsTableState extends State<_LeadsTable> {
  // Removed hoveredRowIndex to prevent full table rebuilds on hover

  bool get isAllSelected =>
      widget.leads.isNotEmpty &&
      widget.leads.every((l) => widget.selectedLeadIds.contains(l['id'] ?? ''));

  void _toggleAll() {
    setState(() {
      if (isAllSelected) {
        for (var l in widget.leads) {
          widget.selectedLeadIds.remove(l['id'] ?? '');
        }
      } else {
        for (var l in widget.leads) {
          if (l['id'] != null) {
            widget.selectedLeadIds.add(l['id']);
          }
        }
      }
    });
    widget.onSelectionChanged();
  }

  void _toggleSelection(String leadId) {
    setState(() {
      if (widget.selectedLeadIds.contains(leadId)) {
        widget.selectedLeadIds.remove(leadId);
      } else {
        widget.selectedLeadIds.add(leadId);
      }
    });
    widget.onSelectionChanged();
  }

  @override
  Widget build(BuildContext context) {
    final columns = [
      const _LeadColumnConfig('Lead Name', 28),
      const _LeadColumnConfig('Phone Number', 14),
      const _LeadColumnConfig('Location', 14),
      const _LeadColumnConfig('Last Activity', 12),
      if (AuthService().isAdmin) const _LeadColumnConfig('Assigned Agent', 14),
      const _LeadColumnConfig('Status', 14),
      const _LeadColumnConfig('Actions', 14),
    ];

    Widget tableHeader = Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(color: AppTheme.lightBorderColor, width: 1.5),
        ),
        color: Color(0xFFF9FAFB),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.isSubmitting)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: LinearProgressIndicator(
                minHeight: 2,
                backgroundColor: Colors.transparent,
                valueColor: AlwaysStoppedAnimation<Color>(
                  AppTheme.primaryColor,
                ),
              ),
            ),
          Row(
            children: [
              if (AuthService().isAdmin ||
                  (AuthService().hasLeadPermission('reassign') &&
                      AuthService().hasLeadPermission('viewUnassigned')))
                SizedBox(
                  width: 40,
                  child: Center(
                    child: _CustomCheckbox(
                      isSelected: isAllSelected,
                      onTap: _toggleAll,
                    ),
                  ),
                ),
              ...columns.map((col) {
                final rightPadding = col.title == 'Assigned Agent' ? 36.0 : 12.0;
                final Widget child = Padding(
                  padding: EdgeInsets.only(left: 12, right: rightPadding),
                  child: _HeaderText(col.title),
                );
                return Expanded(
                  flex: col.flex,
                  child: col.isCenter ? Center(child: child) : child,
                );
              }),
            ],
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        tableHeader,
        ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: widget.leads.length,
          itemExtent: 88, // Fits status badge, stage, touched timestamp, and follow-up pill without clipping
          addRepaintBoundaries: true,
          itemBuilder: (context, index) {
            final lead = widget.leads[index];
            final bool isAlternate = index % 2 == 1;
            final String leadId = lead['id'] ?? '';
            return _LeadRow(
              lead: lead,
              isAlternate: isAlternate,
              isMobile: widget.isMobile,
              isSelected: widget.selectedLeadIds.contains(leadId),
              isAllSelected: isAllSelected,
              onToggleSelection: () => _toggleSelection(leadId),
              onTap: () {
                final isVerified =
                    lead['kycStatus'] == 'verified';
                final route = isVerified
                    ? '/dealers/profile'
                    : '/leads/profile';
                Navigator.pushNamed(
                  context,
                  route,
                  arguments: lead,
                );
              },
              salesAgents: widget.salesAgents,
              onAssignAgent: widget.onAssignAgent,
              onEdit: widget.onEditLead,
              onDelete: widget.onDeleteLead,
            );
          },
        ),
      ],
    );
  }
}

class _LeadRow extends StatefulWidget {
  final Map<String, dynamic> lead;
  final bool isAlternate;
  final bool isMobile;
  final bool isSelected;
  final bool isAllSelected;
  final VoidCallback onToggleSelection;
  final VoidCallback onTap;
  final List<Map<String, dynamic>> salesAgents;
  final Function(String userId, String? agentId) onAssignAgent;
  final Function(Map<String, dynamic> lead) onEdit;
  final Function(String userId, String name) onDelete;

  const _LeadRow({
    required this.lead,
    required this.isAlternate,
    required this.isMobile,
    required this.isSelected,
    required this.isAllSelected,
    required this.onToggleSelection,
    required this.onTap,
    required this.salesAgents,
    required this.onAssignAgent,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  State<_LeadRow> createState() => _LeadRowState();
}

class _LeadRowState extends State<_LeadRow> {
  bool isHovered = false;

  static final TextStyle _nameStyle = GoogleFonts.outfit(
    fontSize: 13.5,
    color: AppTheme.textPrimary,
    fontWeight: FontWeight.w700,
  );
  static final TextStyle _subStyle = GoogleFonts.outfit(
    fontSize: 11.5,
    color: AppTheme.textSecondary,
    fontWeight: FontWeight.w500,
  );
  static final TextStyle _cellStyleText = GoogleFonts.outfit(
    fontSize: 13,
    fontWeight: FontWeight.w500,
  );

  Color _getAvatarColor(String name) {
    const colors = [
      Color(0xFF10B981), // Emerald
      Color(0xFF6366F1), // Indigo
      Color(0xFF8B5CF6), // Violet
      Color(0xFF0284C7), // Sky Blue
      Color(0xFFF59E0B), // Amber
      Color(0xFFEC4899), // Pink
      Color(0xFF0D9488), // Teal
    ];
    if (name.trim().isEmpty) return colors[0];
    final hash = name.codeUnits.fold(0, (acc, c) => acc + c);
    return colors[hash % colors.length];
  }

  String _getInitials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts[0].isEmpty) return 'L';
    if (parts.length > 1 && parts[1].isNotEmpty) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return parts[0][0].toUpperCase();
  }

  void _launchCall(String phone, String name) {
    TelephonyHelper.initiateCall(
      context,
      customerPhone: phone,
      customerName: name,
    );
  }

  Widget _buildLeadSourceBadge(dynamic rawSource) {
    final s = (rawSource ?? 'App').toString();
    final lower = s.toLowerCase();
    Color bg;
    Color text;
    IconData icon;
    String label;

    if (lower.contains('meta')) {
      bg = const Color(0xFFE7F3FF);
      text = const Color(0xFF1877F2);
      icon = Icons.campaign_rounded;
      label = 'Meta Form';
    } else if (lower == 'organic') {
      bg = const Color(0xFFECFDF5);
      text = const Color(0xFF059669);
      icon = Icons.eco_rounded;
      label = 'Organic';
    } else if (lower.contains('facebook')) {
      bg = const Color(0xFFEFF6FF);
      text = const Color(0xFF2563EB);
      icon = Icons.facebook_rounded;
      label = 'FB Ad';
    } else if (lower.contains('instagram')) {
      bg = const Color(0xFFFDF2F8);
      text = const Color(0xFFDB2777);
      icon = Icons.photo_camera_rounded;
      label = 'Insta Ad';
    } else if (lower.contains('google')) {
      bg = const Color(0xFFFEF3C7);
      text = const Color(0xFFD97706);
      icon = Icons.search_rounded;
      label = 'Google Ad';
    } else if (lower.contains('panel')) {
      bg = const Color(0xFFF3E8FF);
      text = const Color(0xFF7C3AED);
      icon = Icons.admin_panel_settings_rounded;
      label = 'KD Panel';
    } else {
      bg = const Color(0xFFF1F5F9);
      text = const Color(0xFF64748B);
      icon = Icons.smartphone_rounded;
      label = 'Direct App';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 1.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 10, color: text),
          const SizedBox(width: 3.5),
          Text(
            label,
            style: GoogleFonts.outfit(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: text,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Color rowBgColor = widget.isAlternate ? const Color(0xFFFAFBFC) : Colors.white;
    if (widget.isSelected) rowBgColor = AppTheme.primaryColor.withValues(alpha: 0.05);
    if (isHovered) rowBgColor = const Color(0xFFF1F5F9);

    final String targetAgentId = (widget.lead['agentId'] ?? '').toString();
    final matchingAgent = widget.salesAgents.firstWhere(
      (agent) {
        final aId = (agent['_id'] ?? agent['id'])?.toString();
        return aId != null && aId.isNotEmpty && aId == targetAgentId;
      },
      orElse: () => {},
    );
    final String? selectedAgentValue = matchingAgent.isNotEmpty
        ? (matchingAgent['_id'] ?? matchingAgent['id'])?.toString()
        : null;

    final name = (widget.lead['name'] ?? 'Unnamed Lead').toString();
    final shopName = (widget.lead['shopName'] ?? '').toString();
    final phone = (widget.lead['phone'] ?? '').toString();
    final avatarColor = _getAvatarColor(name);
    final initials = _getInitials(name);

    return RepaintBoundary(
      child: MouseRegion(
        onEnter: (_) => setState(() => isHovered = true),
        onExit: (_) => setState(() => isHovered = false),
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: widget.onTap,
          behavior: HitTestBehavior.opaque,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            decoration: BoxDecoration(
              border: Border(
                bottom: const BorderSide(color: Color(0xFFF1F5F9), width: 1),
                left: isHovered
                    ? const BorderSide(color: AppTheme.primaryColor, width: 3.5)
                    : (widget.isSelected
                        ? const BorderSide(color: AppTheme.primaryColor, width: 3.5)
                        : BorderSide.none),
              ),
              color: rowBgColor,
            ),
            child: Row(
              children: [
                if (AuthService().isAdmin ||
                    (AuthService().hasLeadPermission('reassign') &&
                        AuthService().hasLeadPermission('viewUnassigned')))
                  SizedBox(
                    width: 40,
                    child: Center(
                      child: Opacity(
                        opacity: (isHovered || widget.isSelected) ? 1.0 : 0.0,
                        child: IgnorePointer(
                          ignoring: !(isHovered || widget.isSelected),
                          child: GestureDetector(
                            onTap: () {}, // Prevent row tap
                            child: _CustomCheckbox(
                              isSelected: widget.isSelected,
                              onTap: widget.onToggleSelection,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                // Lead Name & Avatar Cell
                Expanded(
                  flex: 28,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 10,
                      horizontal: 12,
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 17,
                          backgroundColor: avatarColor.withValues(alpha: 0.14),
                          child: Text(
                            initials,
                            style: GoogleFonts.outfit(
                              color: avatarColor,
                              fontWeight: FontWeight.w700,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      name,
                                      style: _nameStyle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  _buildLeadSourceBadge(widget.lead['source']),
                                ],
                              ),
                              if (shopName.isNotEmpty &&
                                  shopName.toLowerCase() != 'my store') ...[
                                const SizedBox(height: 1),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.storefront_outlined,
                                      size: 12,
                                      color: AppTheme.textSecondary,
                                    ),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        shopName,
                                        style: _subStyle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // Phone Number & Quick Hover Actions
                Expanded(
                  flex: 14,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 12,
                      horizontal: 8,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            phone,
                            style: _cellStyleText.copyWith(
                              color: AppTheme.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // Location Cell
                _locationCell(
                  (widget.lead['city'] != null &&
                          widget.lead['city'].toString().trim().isNotEmpty &&
                          widget.lead['state'] != null &&
                          widget.lead['state'].toString().trim().isNotEmpty)
                      ? '${widget.lead['city']}, ${widget.lead['state']}'
                      : ((widget.lead['city'] ?? '').toString().trim().isNotEmpty
                            ? widget.lead['city']
                            : (widget.lead['state'] ?? '')),
                  flex: 1.4,
                ),
                // Last Activity Cell
                _cell(widget.lead['activity'] ?? '-', flex: 1.2, isSecondary: true),
                // Assigned Agent Cell
                if (AuthService().isAdmin)
                  Expanded(
                    flex: 14,
                    child: Padding(
                      padding: const EdgeInsets.only(
                        left: 12,
                        right: 24,
                        top: 8,
                        bottom: 8,
                      ),
                      child: GestureDetector(
                        onTap: () {}, // Prevent row tap
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: selectedAgentValue != null
                                ? Colors.white
                                : const Color(0xFFF5F3FF),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: selectedAgentValue != null
                                  ? const Color(0xFFE2E8F0)
                                  : const Color(0xFFDDD6FE),
                            ),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String?>(
                              value: selectedAgentValue,
                              isExpanded: true,
                              isDense: true,
                              icon: const Icon(
                                Icons.keyboard_arrow_down_rounded,
                                size: 16,
                                color: AppTheme.textSecondary,
                              ),
                              hint: Text(
                                '👤 + Assign',
                                style: GoogleFonts.outfit(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: const Color(0xFF7C3AED),
                                ),
                              ),
                              onChanged: AuthService().hasLeadPermission('reassign')
                                  ? (String? newAgentId) {
                                      if (widget.lead['id'] != null) {
                                        widget.onAssignAgent(
                                          widget.lead['id'],
                                          newAgentId,
                                        );
                                      }
                                    }
                                  : null,
                              items: [
                                DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text(
                                    '👤 Unassigned',
                                    style: GoogleFonts.outfit(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: AppTheme.textSecondary,
                                    ),
                                  ),
                                ),
                                ...widget.salesAgents.map((agent) {
                                  final agentId =
                                      (agent['_id'] ?? agent['id'])?.toString() ??
                                          '';
                                  final agentName =
                                      '${agent['firstName'] ?? ''} ${agent['lastName'] ?? ''}'
                                          .trim();
                                  return DropdownMenuItem<String?>(
                                    value: agentId,
                                    child: Text(
                                      agentName.isNotEmpty
                                          ? agentName
                                          : (agent['phoneNumber'] ?? 'Agent'),
                                      style: GoogleFonts.outfit(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: AppTheme.textPrimary,
                                      ),
                                    ),
                                  );
                                }),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                // Status Cell
                _statusCell(
                  widget.lead['status'] ?? 'prospect',
                  stage: (widget.lead['currentStage'] ?? '').toString(),
                  lastActivityAt: widget.lead['lastActivityAt']?.toString(),
                  nextFollowUpAt: widget.lead['nextFollowUpAt']?.toString(),
                  flex: 1.4,
                ),
                // Action Buttons Cell
                Expanded(
                  flex: 14,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.only(
                        left: 12,
                        top: 8,
                        bottom: 8,
                      ),
                      child: GestureDetector(
                        onTap: () {}, // Stop propagation for buttons
                        child: _ConnectedActionButtons(
                          onOpenProfile: () {
                            final isVerified =
                                widget.lead['kycStatus'] == 'verified';
                            final route = isVerified
                                ? '/dealers/profile'
                                : '/leads/profile';
                            Navigator.pushNamed(
                              context,
                              route,
                              arguments: widget.lead,
                            );
                          },
                          onReassign: (AuthService().isAdmin ||
                                  AuthService().hasLeadPermission('reassign'))
                              ? _openReassignDialog
                              : null,
                          onEdit: () => widget.onEdit(widget.lead),
                          onDelete: () => widget.onDelete(
                            widget.lead['id'] ?? '',
                            widget.lead['name'] ?? '',
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openReassignDialog() {
    final leadName = widget.lead['name'] ?? 'Lead';
    final leadId = widget.lead['id']?.toString() ?? '';
    if (leadId.isEmpty) return;

    String? selectedAgentId;
    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.swap_horiz_rounded,
                    color: Color(0xFFD97706),
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Reassign Lead',
                        style: GoogleFonts.outfit(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      Text(
                        'Transfer $leadName to another sales agent',
                        style: GoogleFonts.outfit(
                          fontSize: 12.5,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Select New Sales Agent',
                    style: GoogleFonts.outfit(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF9FAFB),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.borderColor),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: selectedAgentId,
                        isExpanded: true,
                        hint: Text(
                          'Choose sales teammate...',
                          style: GoogleFonts.outfit(
                            fontSize: 13,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                        items: widget.salesAgents.map((agent) {
                          final agentId =
                              (agent['_id'] ?? agent['id'])?.toString() ?? '';
                          final name =
                              '${agent['firstName'] ?? ''} ${agent['lastName'] ?? ''}'
                                  .trim();
                          final phone = (agent['phoneNumber'] ?? '').toString();
                          return DropdownMenuItem<String>(
                            value: agentId,
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.person_outline_rounded,
                                  size: 16,
                                  color: AppTheme.primaryColor,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    name.isNotEmpty ? '$name ($phone)' : phone,
                                    style: GoogleFonts.outfit(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: AppTheme.textPrimary,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                        onChanged: (val) {
                          setDialogState(() => selectedAgentId = val);
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFBEB),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: const Color(0xFFFDE68A),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.info_outline_rounded,
                          size: 16,
                          color: Color(0xFFD97706),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Once reassigned, this lead will be transferred to the selected agent and removed from your active list.',
                            style: GoogleFonts.outfit(
                              fontSize: 11.5,
                              color: const Color(0xFF92400E),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogCtx),
                child: Text(
                  'Cancel',
                  style: GoogleFonts.outfit(
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ),
              ElevatedButton(
                onPressed: selectedAgentId == null
                    ? null
                    : () {
                        Navigator.pop(dialogCtx);
                        widget.onAssignAgent(leadId, selectedAgentId);
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFD97706),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 10,
                  ),
                ),
                child: Text(
                  'Reassign Now',
                  style: GoogleFonts.outfit(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  String _formatStatusName(String status) {
    switch (status.toLowerCase()) {
      case 'kyc pending':
        return 'KYC Pending';
      case 'call not picked':
        return 'Call Not Picked';
      case 'connected but not intrested':
        return 'Not Interested';
      case 'quotation sent':
        return 'Quotation Sent';
      case 'negotiation':
        return 'Negotiation';
      case 'follow-up':
        return 'Follow-up';
      case 'lost':
        return 'Lost';
      case 'intrested':
        return 'Interested';
      case 'customer busy':
        return 'Busy';
      case 'call switch off':
        return 'Switched Off';
      case 'prospect':
        return 'Prospect';
      default:
        return status;
    }
  }

  Widget _cell(
    String text, {
    double flex = 1.0,
    bool isBold = false,
    bool isSecondary = false,
    TextAlign textAlign = TextAlign.left,
  }) {
    return Expanded(
      flex: (flex * 10).toInt(),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
        child: Text(
          text,
          textAlign: textAlign,
          style: isBold
              ? _nameStyle
              : _cellStyleText.copyWith(
                  color: isSecondary
                      ? AppTheme.textSecondary
                      : AppTheme.textBody),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }

  Widget _locationCell(String text, {double flex = 1.0}) {
    return Expanded(
      flex: (flex * 10).toInt(),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
        child: Row(
          children: [
            const Icon(
              Icons.location_on_outlined,
              size: 13,
              color: AppTheme.textSecondary,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                text.isNotEmpty ? text : '-',
                style: _cellStyleText.copyWith(
                  color: AppTheme.textSecondary,
                  fontSize: 12.5,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statusCell(
    String status, {
    String stage = '',
    String? lastActivityAt,
    String? nextFollowUpAt,
    double flex = 1.0,
  }) {
    Color color = Colors.grey;
    switch (status.toLowerCase()) {
      case 'kyc pending':
        color = const Color(0xFFF59E0B); // Amber
        break;
      case 'call not picked':
        color = const Color(0xFFEA580C); // Orange
        break;
      case 'connected but not intrested':
        color = const Color(0xFF64748B); // Slate
        break;
      case 'quotation sent':
        color = const Color(0xFF0284C7); // Sky
        break;
      case 'negotiation':
        color = const Color(0xFF6366F1); // Indigo
        break;
      case 'follow-up':
        color = const Color(0xFF8B5CF6); // Violet
        break;
      case 'lost':
        color = const Color(0xFFEF4444); // Red
        break;
      case 'intrested':
        color = const Color(0xFF10B981); // Emerald
        break;
      case 'customer busy':
        color = const Color(0xFF0D9488); // Teal
        break;
      case 'call switch off':
        color = const Color(0xFFF43F5E); // Rose
        break;
      case 'prospect':
        color = const Color(0xFF06B6D4); // Cyan
        break;
    }

    return Expanded(
      flex: (flex * 10).toInt(),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: color.withValues(alpha: 0.25), width: 1),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      _formatStatusName(status),
                      style: GoogleFonts.outfit(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: color,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (stage.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  'Stage: $stage',
                  style: GoogleFonts.outfit(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF64748B),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              if (_formatRelativeShort(lastActivityAt).isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  'Touched ${_formatRelativeShort(lastActivityAt)}',
                  style: GoogleFonts.outfit(
                    fontSize: 9.5,
                    color: const Color(0xFF94A3B8),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              if (_followUpBadgeText(nextFollowUpAt) != null) ...[
                const SizedBox(height: 3),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: _isFollowUpOverdue(nextFollowUpAt)
                        ? Colors.red.withValues(alpha: 0.1)
                        : Colors.indigo.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    _followUpBadgeText(nextFollowUpAt)!,
                    style: GoogleFonts.outfit(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: _isFollowUpOverdue(nextFollowUpAt)
                          ? Colors.red.shade700
                          : Colors.indigo.shade700,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _formatRelativeShort(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '';
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  bool _isFollowUpOverdue(String? iso) {
    if (iso == null || iso.isEmpty) return false;
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return false;
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    return dt.isBefore(todayStart);
  }

  String? _followUpBadgeText(String? iso) {
    if (iso == null || iso.isEmpty) return null;
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return null;
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final tomorrowStart = todayStart.add(const Duration(days: 1));
    if (dt.isBefore(todayStart)) return 'Follow-up Overdue';
    if (dt.isBefore(tomorrowStart)) return 'Follow-up Today';
    return 'Follow-up ${dt.day}/${dt.month}';
  }
}

class _ConnectedActionButtons extends StatefulWidget {
  final VoidCallback onOpenProfile;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback? onReassign;

  const _ConnectedActionButtons({
    required this.onOpenProfile,
    required this.onEdit,
    required this.onDelete,
    this.onReassign,
  });

  @override
  State<_ConnectedActionButtons> createState() =>
      _ConnectedActionButtonsState();
}

class _ConnectedActionButtonsState extends State<_ConnectedActionButtons> {
  bool isProfileHovered = false;
  bool isEditHovered = false;
  bool isDeleteHovered = false;
  bool isReassignHovered = false;

  Widget _buildIconButton({
    required VoidCallback onTap,
    required IconData icon,
    required String tooltip,
    required bool isHovered,
    required ValueChanged<bool> onHoverChanged,
    required Color color,
  }) {
    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 300),
      child: MouseRegion(
        onEnter: (_) => onHoverChanged(true),
        onExit: (_) => onHoverChanged(false),
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            curve: Curves.easeOutCubic,
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: isHovered ? color : color.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: isHovered ? color : color.withValues(alpha: 0.25),
                width: 1,
              ),
            ),
            child: Center(
              child: Icon(
                icon,
                size: 15,
                color: isHovered ? Colors.white : color,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildIconButton(
          onTap: widget.onOpenProfile,
          icon: Icons.open_in_new_rounded,
          tooltip: 'Open Full Profile',
          isHovered: isProfileHovered,
          onHoverChanged: (val) => setState(() => isProfileHovered = val),
          color: AppTheme.primaryColor,
        ),
        if (widget.onReassign != null) ...[
          const SizedBox(width: 6),
          _buildIconButton(
            onTap: widget.onReassign!,
            icon: Icons.swap_horiz_rounded,
            tooltip: 'Reassign Lead',
            isHovered: isReassignHovered,
            onHoverChanged: (val) => setState(() => isReassignHovered = val),
            color: const Color(0xFFD97706),
          ),
        ],
        if (AuthService().isAdmin ||
            AuthService().hasLeadPermission('update')) ...[
          const SizedBox(width: 6),
          _buildIconButton(
            onTap: widget.onEdit,
            icon: Icons.edit_outlined,
            tooltip: 'Edit Lead',
            isHovered: isEditHovered,
            onHoverChanged: (val) => setState(() => isEditHovered = val),
            color: AppTheme.info,
          ),
        ],
        if (AuthService().isAdmin ||
            AuthService().hasLeadPermission('delete')) ...[
          const SizedBox(width: 6),
          _buildIconButton(
            onTap: widget.onDelete,
            icon: Icons.delete_outline_rounded,
            tooltip: 'Delete Lead',
            isHovered: isDeleteHovered,
            onHoverChanged: (val) => setState(() => isDeleteHovered = val),
            color: AppTheme.error,
          ),
        ],
      ],
    );
  }
}

class _HeaderText extends StatelessWidget {
  final String text;

  const _HeaderText(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: AppTheme.tableHeader.copyWith(
        fontWeight:
            FontWeight.w800, // Softer weight matching other management pages
        letterSpacing: 0.5,
        fontSize: 11,
        color: AppTheme.textSecondary, // Softer neutral color
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

class _MasterLeadsAnalyticsHeader extends StatefulWidget {
  final LeadsState state;
  final List<Map<String, dynamic>> leads;
  final int verifiedDealersCount;
  final bool isMobile;

  const _MasterLeadsAnalyticsHeader({
    required this.state,
    required this.leads,
    required this.verifiedDealersCount,
    required this.isMobile,
  });

  @override
  State<_MasterLeadsAnalyticsHeader> createState() =>
      _MasterLeadsAnalyticsHeaderState();
}

class _MasterLeadsAnalyticsHeaderState
    extends State<_MasterLeadsAnalyticsHeader> {
  @override
  Widget build(BuildContext context) {
    final currentUserId = AuthService().currentUserId;
    final isSales = AuthService().isSales;

    bool isAgentAssigned(dynamic assignedAgent) {
      if (assignedAgent == null) return false;
      if (assignedAgent is Map) {
        final id = (assignedAgent['_id'] ?? assignedAgent['\$oid'] ?? assignedAgent['id'])?.toString();
        return id != null && id.trim().isNotEmpty && id != '-';
      }
      final str = assignedAgent.toString().trim();
      return str.isNotEmpty && str != '-' && str != 'null';
    }

    String? getAgentId(dynamic assignedAgent) {
      if (assignedAgent == null) return null;
      if (assignedAgent is Map) {
        final id = (assignedAgent['_id'] ?? assignedAgent['\$oid'] ?? assignedAgent['id'])?.toString();
        if (id != null && id.trim().isNotEmpty && id != '-') return id.trim();
        return null;
      }
      final str = assignedAgent.toString().trim();
      if (str.isNotEmpty && str != '-' && str != 'null') return str;
      return null;
    }

    // Filter raw users according to user role
    final userList = widget.state.allRawUsers.where((u) {
      final role = u['role'] ?? 'user';
      if (role != 'user') return false;
      if (u['isDeleted'] == true) return false;

      if (isSales) {
        final agentId = getAgentId(u['assignedAgent']);
        return agentId == currentUserId;
      }
      return true;
    }).toList();


    // Daily statistics payload & complete database totals
    final dailyStats = widget.state.dailyLeadStats ?? {};

    // Today's new leads — sourced from the backend which counts ALL role:'user'
    // created today (active + soft-deleted). This matches a raw MongoDB createdAt
    // query and avoids undercounting leads who registered but were later deleted.
    final totalRegisteredToday = dailyStats['totalRegisteredToday'];
    final registeredTodayNowDeleted = (dailyStats['registeredTodayNowDeleted'] ?? 0) as int;

    // Fallback: count from in-memory active userList if stats haven't loaded yet
    final now = DateTime.now();
    final fallbackTodayCount = userList.where((u) {
      final raw = u['createdAt'];
      if (raw == null) return false;
      final dt = DateTime.tryParse(raw.toString())?.toLocal();
      if (dt == null) return false;
      return dt.year == now.year && dt.month == now.month && dt.day == now.day;
    }).length;

    final todayLeadsCount = totalRegisteredToday ?? fallbackTodayCount;


    final unassignedCount = (isSales && !AuthService().hasLeadPermission('viewUnassigned'))
        ? 0
        : (dailyStats['totalAllTimeUnassignedLeads'] ??
            userList.where((u) {
              final kycStatus = (u['kycStatus'] ?? 'pending').toString().toLowerCase();
              return kycStatus != 'verified' && !isAgentAssigned(u['assignedAgent']);
            }).length);

    final assignedCount = isSales
        ? userList.where((u) {
            final kycStatus = (u['kycStatus'] ?? 'pending').toString().toLowerCase();
            return kycStatus != 'verified';
          }).length
        : (dailyStats['totalAllTimeAssignedLeads'] ??
            userList.where((u) {
              final kycStatus = (u['kycStatus'] ?? 'pending').toString().toLowerCase();
              return kycStatus != 'verified' && isAgentAssigned(u['assignedAgent']);
            }).length);

    final kycPendingCount = isSales
        ? userList.where((u) {
            final status = (u['kycStatus'] ?? 'pending').toString().toLowerCase();
            return status == 'pending' || status == 'submitted' || status == 'processing';
          }).length
        : (dailyStats['totalAllTimeKycPendingLeads'] ??
            userList.where((u) {
              final status = (u['kycStatus'] ?? 'pending').toString().toLowerCase();
              return status == 'pending' || status == 'submitted' || status == 'processing';
            }).length);

    final verifiedDealersCount = isSales
        ? userList.where((u) {
            final status = (u['kycStatus'] ?? '').toString().toLowerCase();
            return status == 'verified';
          }).length
        : (dailyStats['totalAllTimeVerifiedDealers'] ??
            userList.where((u) {
              final status = (u['kycStatus'] ?? '').toString().toLowerCase();
              return status == 'verified';
            }).length);

    final deletedCount = widget.state.allRawUsers.where((u) {
      final role = u['role'] ?? 'user';
      if (role != 'user') return false;
      if (isSales) {
        final agentId = getAgentId(u['assignedAgent']);
        if (agentId != currentUserId) return false;
      }
      return u['isDeleted'] == true || u['status'] == 'deleted';
    }).length;

    final totalAllTimeDeletedLeads = dailyStats['totalDeletedLeads'] ?? deletedCount;
    final teamStats = dailyStats['teamStats'] as Map<String, dynamic>? ?? {};
    final agentStats = dailyStats['agentStats'] as Map<String, dynamic>? ?? {};

    final totalTeamAssigned = isSales ? (agentStats['assignedInDay'] ?? teamStats['totalAssignedInDay'] ?? 0) : (teamStats['totalAssignedInDay'] ?? 0);
    final totalTeamKycApproved = isSales ? (agentStats['kycApprovedInDay'] ?? teamStats['totalKycApprovedInDay'] ?? 0) : (teamStats['totalKycApprovedInDay'] ?? 0);
    final totalTeamDeleted = isSales ? (agentStats['deletedInDay'] ?? teamStats['totalDeletedInDay'] ?? 0) : (teamStats['totalDeletedInDay'] ?? 0);
    final totalTeamInProgress = (totalTeamAssigned - totalTeamKycApproved - totalTeamDeleted) > 0
        ? (totalTeamAssigned - totalTeamKycApproved - totalTeamDeleted)
        : 0;

    final agentAssigned = agentStats['assignedInDay'] ?? 0;
    final selectedAgentName = agentStats['agentName'] ?? 'All Sales Team';
    final bool useAgentScope = isSales || widget.state.selectedDailyAgentId != null;
    final int callsTotal = ((useAgentScope ? agentStats['callsTotal'] : teamStats['totalCallsInDay']) ?? 0 as num).toInt();
    final int callsAnswered = ((useAgentScope ? agentStats['callsAnswered'] : teamStats['totalCallsAnsweredInDay']) ?? 0 as num).toInt();
    final int leadsWorked = ((useAgentScope ? agentStats['leadsWorkedInDay'] : teamStats['totalLeadsWorkedInDay']) ?? 0 as num).toInt();
    final int untouchedNew = ((useAgentScope ? agentStats['untouchedNewCount'] : teamStats['totalUntouchedNew']) ?? 0 as num).toInt();
    final int ordersInDay = ((useAgentScope ? agentStats['ordersInDay'] : teamStats['totalOrdersInDay']) ?? 0 as num).toInt();
    final double gmvInDay = ((useAgentScope ? agentStats['gmvInDay'] : teamStats['totalGmvInDay']) ?? 0 as num).toDouble();
    final List<dynamic> agentBreakdown =
        (dailyStats['agentBreakdown'] as List<dynamic>?) ?? const [];
    final Map<String, dynamic> funnelCounts =
        (dailyStats['funnelCounts'] as Map<String, dynamic>?) ?? const {};
    final Map<String, dynamic> slaAlerts =
        (dailyStats['slaAlerts'] as Map<String, dynamic>?) ?? const {};
    final Map<String, dynamic> velocity =
        (dailyStats['velocity'] as Map<String, dynamic>?) ?? const {};

    final selectedDate = widget.state.selectedDailyDate ?? DateTime.now();
    final dateStr =
        "${selectedDate.day.toString().padLeft(2, '0')}/${selectedDate.month.toString().padLeft(2, '0')}/${selectedDate.year}";

    final double spacing = AppTheme.spacingSmall;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.borderColor.withValues(alpha: 0.6)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.isMobile) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.dashboard_customize_outlined,
                    color: AppTheme.primaryColor,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isSales ? 'My Lead Hub & Performance' : 'Leads Performance Hub',
                        style: GoogleFonts.outfit(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      Text(
                        isSales
                            ? 'Manage your assigned leads, track KYC verification, and convert dealers'
                            : 'Real-time lead status overview & daily sales performance',
                        style: GoogleFonts.outfit(
                          fontSize: 12,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                InkWell(
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: selectedDate,
                      firstDate: DateTime(2024),
                      lastDate: DateTime(2030),
                    );
                    if (picked != null) {
                      context.read<LeadsBloc>().add(
                            FetchDailyLeadStatsEvent(
                              selectedDate: picked,
                              selectedAgentId: widget.state.selectedDailyAgentId,
                            ),
                          );
                    }
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppTheme.backgroundColor,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.borderColor),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.calendar_month,
                          size: 16,
                          color: AppTheme.primaryColor,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Day: $dateStr',
                          style: GoogleFonts.outfit(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (!isSales)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    height: 38,
                    decoration: BoxDecoration(
                      color: AppTheme.backgroundColor,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.borderColor),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String?>(
                        value: widget.state.selectedDailyAgentId,
                        hint: Text(
                          'All Sales Team',
                          style: GoogleFonts.outfit(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        icon: const Icon(Icons.arrow_drop_down, size: 18),
                        items: [
                          DropdownMenuItem<String?>(
                            value: null,
                            child: Text(
                              '👥 All Sales Team',
                              style: GoogleFonts.outfit(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          ...widget.state.salesAgents.map((agent) {
                            final id = (agent['_id'] ?? agent['id'])?.toString();
                            final name =
                                '${agent['firstName'] ?? ''} ${agent['lastName'] ?? ''}'
                                    .trim();
                            return DropdownMenuItem<String?>(
                              value: id,
                              child: Text(
                                name.isNotEmpty
                                    ? name
                                    : (agent['phoneNumber'] ?? 'Agent'),
                                style: GoogleFonts.outfit(fontSize: 13),
                              ),
                            );
                          }),
                        ],
                        onChanged: (agentId) {
                          context.read<LeadsBloc>().add(
                                FetchDailyLeadStatsEvent(
                                  selectedDate: selectedDate,
                                  selectedAgentId: agentId,
                                ),
                              );
                        },
                      ),
                    ),
                  ),
              ],
            ),
          ] else ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.dashboard_customize_outlined,
                    color: AppTheme.primaryColor,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        isSales ? 'My Lead Hub & Performance' : 'Leads Performance Hub',
                        style: GoogleFonts.outfit(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      Text(
                        isSales
                            ? 'Manage your assigned leads, track KYC verification, and convert dealers'
                            : 'Real-time lead status overview & daily sales performance',
                        style: GoogleFonts.outfit(
                          fontSize: 12,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    InkWell(
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: selectedDate,
                          firstDate: DateTime(2024),
                          lastDate: DateTime(2030),
                        );
                        if (picked != null) {
                          context.read<LeadsBloc>().add(
                                FetchDailyLeadStatsEvent(
                                  selectedDate: picked,
                                  selectedAgentId: widget.state.selectedDailyAgentId,
                                ),
                              );
                        }
                      },
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding:
                            const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: AppTheme.backgroundColor,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppTheme.borderColor),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.calendar_month,
                              size: 16,
                              color: AppTheme.primaryColor,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Day: $dateStr',
                              style: GoogleFonts.outfit(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (!isSales)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        height: 38,
                        decoration: BoxDecoration(
                          color: AppTheme.backgroundColor,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppTheme.borderColor),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String?>(
                            value: widget.state.selectedDailyAgentId,
                            hint: Text(
                              'All Sales Team',
                              style: GoogleFonts.outfit(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                            icon: const Icon(Icons.arrow_drop_down, size: 18),
                            items: [
                              DropdownMenuItem<String?>(
                                value: null,
                                child: Text(
                                  '👥 All Sales Team',
                                  style: GoogleFonts.outfit(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              ...widget.state.salesAgents.map((agent) {
                                final id = (agent['_id'] ?? agent['id'])?.toString();
                                final name =
                                    '${agent['firstName'] ?? ''} ${agent['lastName'] ?? ''}'
                                        .trim();
                                return DropdownMenuItem<String?>(
                                  value: id,
                                  child: Text(
                                    name.isNotEmpty
                                        ? name
                                        : (agent['phoneNumber'] ?? 'Agent'),
                                    style: GoogleFonts.outfit(fontSize: 13),
                                  ),
                                );
                              }),
                            ],
                            onChanged: (agentId) {
                              context.read<LeadsBloc>().add(
                                    FetchDailyLeadStatsEvent(
                                      selectedDate: selectedDate,
                                      selectedAgentId: agentId,
                                    ),
                                  );
                            },
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),

          // Daily Sales Activity Banner
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: AppTheme.primaryColor.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                  color: AppTheme.primaryColor.withValues(alpha: 0.15)),
            ),
            child: Row(
              children: [
                const Icon(Icons.bolt, color: AppTheme.primaryColor, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: RichText(
                    text: TextSpan(
                      style: GoogleFonts.outfit(
                        fontSize: 13,
                        color: AppTheme.textPrimary,
                      ),
                      children: [
                        TextSpan(
                          text: 'Daily Activity ($dateStr): ',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        TextSpan(
                          text: '$totalTeamAssigned Assigned',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: AppTheme.info,
                          ),
                        ),
                        const TextSpan(text: ' ('),
                        TextSpan(
                          text: '$totalTeamKycApproved Verified',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: AppTheme.success,
                          ),
                        ),
                        const TextSpan(text: ' • '),
                        TextSpan(
                          text: '$totalTeamInProgress In Progress',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Colors.orange.shade800,
                          ),
                        ),
                        const TextSpan(text: ' • '),
                        TextSpan(
                          text: '$totalTeamDeleted Deleted',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Colors.redAccent,
                          ),
                        ),
                        const TextSpan(text: ')'),
                        if (widget.state.selectedDailyAgentId != null) ...[
                          TextSpan(
                            text: '  |  $selectedAgentName: ',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          TextSpan(
                            text: '$agentAssigned Assigned',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.indigo,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final bool showUnassigned = !isSales || AuthService().hasLeadPermission('viewUnassigned');
              final int targetColumns = (isSales && !showUnassigned) ? 4 : (isSales ? 5 : 6);
              final int columns = constraints.maxWidth >= 960
                  ? targetColumns
                  : (constraints.maxWidth >= 720
                      ? 3
                      : (constraints.maxWidth >= 460 ? 2 : 1));
              final double cardWidth =
                  (constraints.maxWidth - (spacing * (columns - 1))) / columns;

              final List<Widget> cards = [];

              if (!isSales) {
                cards.add(
                  StatCardWidget(
                    width: cardWidth,
                    title: 'New Today',
                    value: '$todayLeadsCount',
                    subtext: registeredTodayNowDeleted > 0
                        ? '$registeredTodayNowDeleted deleted'
                        : 'registered today',
                    icon: Icons.today_outlined,
                    color: const Color(0xFF00C896),
                    isCompact: true,
                  ),
                );
              }

              if (showUnassigned) {
                cards.add(
                  StatCardWidget(
                    width: cardWidth,
                    title: 'Unassigned Leads',
                    value: '$unassignedCount',
                    icon: Icons.person_off_outlined,
                    color: AppTheme.warning,
                    isCompact: true,
                    onTap: () {
                      context.read<LeadsBloc>().add(
                            const UpdateLeadsFilterEvent(
                              selectedFilterChip: 'Unassigned',
                              currentPage: 1,
                              searchQuery: '',
                            ),
                          );
                    },
                  ),
                );
              }

              cards.add(
                StatCardWidget(
                  width: cardWidth,
                  title: isSales ? 'My Assigned Leads' : 'Assigned Leads',
                  value: '$assignedCount',
                  subtext: isSales ? 'Active leads' : '+$totalTeamAssigned today',
                  icon: Icons.person_pin_outlined,
                  color: AppTheme.info,
                  isCompact: true,
                  onTap: () {
                    context.read<LeadsBloc>().add(
                          const UpdateLeadsFilterEvent(
                            selectedFilterChip: 'Assigned',
                            currentPage: 1,
                            searchQuery: '',
                          ),
                        );
                  },
                ),
              );

              cards.add(
                StatCardWidget(
                  width: cardWidth,
                  title: 'KYC Pending',
                  value: '$kycPendingCount',
                  icon: Icons.pending_actions_outlined,
                  color: AppTheme.error,
                  isCompact: true,
                  onTap: () {
                    context.read<LeadsBloc>().add(
                          const UpdateLeadsFilterEvent(
                            selectedFilterChip: 'KYC Pending',
                            currentPage: 1,
                            searchQuery: '',
                          ),
                        );
                  },
                ),
              );

              cards.add(
                StatCardWidget(
                  width: cardWidth,
                  title: isSales ? 'My Verified Dealers' : 'Verified Dealers',
                  value: '$verifiedDealersCount',
                  subtext: isSales ? 'Verified' : '+$totalTeamKycApproved today',
                  icon: Icons.verified_user_outlined,
                  color: AppTheme.success,
                  isCompact: true,
                  onTap: () {
                    Navigator.pushNamed(context, '/dealers');
                  },
                ),
              );

              cards.add(
                StatCardWidget(
                  width: cardWidth,
                  title: isSales ? 'My Deleted Leads' : 'Deleted Leads',
                  value: '$totalAllTimeDeletedLeads',
                  subtext: isSales ? 'Deleted' : '+$totalTeamDeleted today',
                  icon: Icons.delete_outline,
                  color: Colors.red.shade400,
                  isCompact: true,
                  onTap: () {
                    context.read<LeadsBloc>().add(
                          const UpdateLeadsFilterEvent(
                            selectedFilterChip: 'Deleted',
                            currentPage: 1,
                            searchQuery: '',
                          ),
                        );
                  },
                ),
              );

              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: cards,
              );
            },
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              _buildReportingPill(
                icon: Icons.call_outlined,
                label: 'Calls',
                value: '$callsAnswered/$callsTotal ans',
                color: Colors.teal,
              ),
              _buildReportingPill(
                icon: Icons.touch_app_outlined,
                label: 'Leads Worked',
                value: '$leadsWorked',
                color: Colors.indigo,
              ),
              _buildReportingPill(
                icon: Icons.mark_email_unread_outlined,
                label: 'Untouched New',
                value: '$untouchedNew',
                color: untouchedNew > 0 ? Colors.deepOrange : Colors.green,
              ),
              _buildReportingPill(
                icon: Icons.shopping_bag_outlined,
                label: 'Orders',
                value: '$ordersInDay (₹${gmvInDay.toStringAsFixed(0)})',
                color: AppTheme.primaryColor,
              ),
            ],
          ),
          if (slaAlerts.isNotEmpty || funnelCounts.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                _buildReportingPill(
                  icon: Icons.hourglass_bottom_rounded,
                  label: 'Untouched >24h',
                  value: '${slaAlerts['untouchedNewOver24h'] ?? 0}',
                  color: ((slaAlerts['untouchedNewOver24h'] ?? 0) as num) > 0
                      ? Colors.red
                      : Colors.green,
                ),
                _buildReportingPill(
                  icon: Icons.pause_circle_outline_rounded,
                  label: 'Stalled >48h',
                  value: '${slaAlerts['stalledLeadsOver48h'] ?? 0}',
                  color: ((slaAlerts['stalledLeadsOver48h'] ?? 0) as num) > 0
                      ? Colors.orange.shade800
                      : Colors.green,
                ),
                _buildReportingPill(
                  icon: Icons.event_available_outlined,
                  label: 'Follow-ups Due',
                  value:
                      '${slaAlerts['dueFollowUpsToday'] ?? 0} today (${slaAlerts['overdueFollowUps'] ?? 0} overdue)',
                  color: ((slaAlerts['overdueFollowUps'] ?? 0) as num) > 0
                      ? Colors.redAccent
                      : Colors.indigo,
                ),
                _buildReportingPill(
                  icon: Icons.storefront_outlined,
                  label: 'Dormant Dealers 30d+',
                  value: '${slaAlerts['dormantDealers30d'] ?? 0}',
                  color: ((slaAlerts['dormantDealers30d'] ?? 0) as num) > 0
                      ? Colors.deepOrange
                      : Colors.teal,
                ),
              ],
            ),
          ],
          if (funnelCounts.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Theme(
                data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
                  childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  dense: true,
                  leading: const Icon(
                    Icons.filter_alt_outlined,
                    size: 18,
                    color: AppTheme.primaryColor,
                  ),
                  title: Text(
                    'Lifecycle Funnel & Conversion Velocity',
                    style: GoogleFonts.outfit(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final st in const [
                            'New',
                            'Contacted',
                            'Interested',
                            'KYC submitted',
                            'KYC verified',
                            'First order',
                            'Repeat order',
                            'Disqualified',
                          ])
                            _buildReportingPill(
                              icon: Icons.flag_outlined,
                              label: st,
                              value: '${funnelCounts[st] ?? 0}',
                              color: st == 'Disqualified'
                                  ? Colors.red.shade400
                                  : (st == 'KYC verified' ||
                                          st == 'First order' ||
                                          st == 'Repeat order')
                                      ? AppTheme.success
                                      : Colors.blueGrey,
                            ),
                        ],
                      ),
                    ),
                    if (velocity.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            _buildReportingPill(
                              icon: Icons.speed_rounded,
                              label: 'Avg 1st Response',
                              value: velocity['avgFirstResponseHours'] != null
                                  ? '${velocity['avgFirstResponseHours']}h'
                                  : 'N/A',
                              color: Colors.blue,
                            ),
                            _buildReportingPill(
                              icon: Icons.verified_outlined,
                              label: 'Lead → Dealer',
                              value: velocity['avgLeadToDealerDays'] != null
                                  ? '${velocity['avgLeadToDealerDays']}d'
                                  : 'N/A',
                              color: Colors.teal,
                            ),
                            _buildReportingPill(
                              icon: Icons.shopping_cart_checkout_rounded,
                              label: 'KYC → 1st Order',
                              value: velocity['avgActivationDays'] != null
                                  ? '${velocity['avgActivationDays']}d'
                                  : 'N/A',
                              color: Colors.purple,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
          if (!isSales && agentBreakdown.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Theme(
                data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
                  childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  dense: true,
                  leading: const Icon(
                    Icons.analytics_outlined,
                    size: 18,
                    color: AppTheme.primaryColor,
                  ),
                  title: Text(
                    'Agent Daily Reporting (${agentBreakdown.length} agents on $dateStr)',
                    style: GoogleFonts.outfit(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  children: [
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: DataTable(
                        headingRowHeight: 34,
                        dataRowMinHeight: 36,
                        dataRowMaxHeight: 40,
                        columnSpacing: 18,
                        horizontalMargin: 8,
                        columns: [
                          DataColumn(label: Text('Agent', style: GoogleFonts.outfit(fontSize: 12, fontWeight: FontWeight.w600))),
                          DataColumn(numeric: true, label: Text('Assigned', style: GoogleFonts.outfit(fontSize: 12, fontWeight: FontWeight.w600))),
                          DataColumn(numeric: true, label: Text('Calls (Ans/Tot)', style: GoogleFonts.outfit(fontSize: 12, fontWeight: FontWeight.w600))),
                          DataColumn(numeric: true, label: Text('Worked', style: GoogleFonts.outfit(fontSize: 12, fontWeight: FontWeight.w600))),
                          DataColumn(numeric: true, label: Text('Untouched New', style: GoogleFonts.outfit(fontSize: 12, fontWeight: FontWeight.w600))),
                          DataColumn(numeric: true, label: Text('KYC', style: GoogleFonts.outfit(fontSize: 12, fontWeight: FontWeight.w600))),
                          DataColumn(numeric: true, label: Text('Orders', style: GoogleFonts.outfit(fontSize: 12, fontWeight: FontWeight.w600))),
                          DataColumn(numeric: true, label: Text('GMV', style: GoogleFonts.outfit(fontSize: 12, fontWeight: FontWeight.w600))),
                        ],
                        rows: agentBreakdown.map((raw) {
                          final row = raw as Map<String, dynamic>;
                          final rowAgentId = row['agentId']?.toString();
                          final isSelected = rowAgentId != null && rowAgentId == widget.state.selectedDailyAgentId;
                          final rCallsTot = ((row['callsTotal'] ?? 0) as num).toInt();
                          final rCallsAns = ((row['callsAnswered'] ?? 0) as num).toInt();
                          final rUntouched = ((row['untouchedNewCount'] ?? 0) as num).toInt();
                          final rGmv = ((row['gmvInDay'] ?? 0) as num).toDouble();
                          return DataRow(
                            selected: isSelected,
                            onSelectChanged: rowAgentId == null
                                ? null
                                : (_) {
                                    context.read<LeadsBloc>().add(
                                          FetchDailyLeadStatsEvent(
                                            selectedDate: selectedDate,
                                            selectedAgentId: isSelected ? null : rowAgentId,
                                          ),
                                        );
                                  },
                            cells: [
                              DataCell(Text(
                                (row['agentName'] ?? 'Agent').toString(),
                                style: GoogleFonts.outfit(
                                  fontSize: 12,
                                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                ),
                              )),
                              DataCell(Text('${row['assignedInDay'] ?? 0}', style: GoogleFonts.outfit(fontSize: 12))),
                              DataCell(Text('$rCallsAns/$rCallsTot', style: GoogleFonts.outfit(fontSize: 12))),
                              DataCell(Text('${row['leadsWorkedInDay'] ?? 0}', style: GoogleFonts.outfit(fontSize: 12))),
                              DataCell(Text(
                                '$rUntouched',
                                style: GoogleFonts.outfit(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: rUntouched > 0 ? Colors.deepOrange : Colors.green,
                                ),
                              )),
                              DataCell(Text('${row['kycApprovedInDay'] ?? 0}', style: GoogleFonts.outfit(fontSize: 12, color: AppTheme.success))),
                              DataCell(Text('${row['ordersInDay'] ?? 0}', style: GoogleFonts.outfit(fontSize: 12))),
                              DataCell(Text('₹${rGmv.toStringAsFixed(0)}', style: GoogleFonts.outfit(fontSize: 12, fontWeight: FontWeight.w600))),
                            ],
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildReportingPill({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Text(
            '$label: ',
            style: GoogleFonts.outfit(
              fontSize: 12,
              color: AppTheme.textSecondary,
              fontWeight: FontWeight.w500,
            ),
          ),
          Text(
            value,
            style: GoogleFonts.outfit(
              fontSize: 12,
              color: AppTheme.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _PageNumberButton extends StatefulWidget {
  final int page;
  final bool isActive;
  final VoidCallback? onTap;

  const _PageNumberButton({
    required this.page,
    required this.isActive,
    this.onTap,
  });

  @override
  State<_PageNumberButton> createState() => _PageNumberButtonState();
}

class _PageNumberButtonState extends State<_PageNumberButton> {
  bool isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => isHovered = true),
      onExit: (_) => setState(() => isHovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 32,
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: widget.isActive
                ? AppTheme.primaryColor
                : (isHovered ? const Color(0xFFF3F4F6) : Colors.white),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: widget.isActive
                  ? AppTheme.primaryColor
                  : AppTheme.borderColor,
            ),
          ),
          child: Text(
            '${widget.page}',
            style: GoogleFonts.outfit(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: widget.isActive ? Colors.white : AppTheme.textBody,
            ),
          ),
        ),
      ),
    );
  }
}

class _PaginationButton extends StatefulWidget {
  final VoidCallback? onTap;
  final IconData icon;
  final bool isDisabled;

  const _PaginationButton({
    required this.onTap,
    required this.icon,
    this.isDisabled = false,
  });

  @override
  State<_PaginationButton> createState() => _PaginationButtonState();
}

class _PaginationButtonState extends State<_PaginationButton> {
  bool isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: widget.isDisabled
          ? SystemMouseCursors.basic
          : SystemMouseCursors.click,
      onEnter: (_) => setState(() => isHovered = true),
      onExit: (_) => setState(() => isHovered = false),
      child: GestureDetector(
        onTap: widget.isDisabled ? null : widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: widget.isDisabled
                ? Colors.white
                : (isHovered ? const Color(0xFFF3F4F6) : Colors.white),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: AppTheme.borderColor),
          ),
          child: Icon(
            widget.icon,
            size: 18,
            color: widget.isDisabled
                ? const Color(0xFFD1D5DB)
                : AppTheme.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _CustomCheckbox extends StatefulWidget {
  final bool isSelected;
  final VoidCallback? onTap;

  const _CustomCheckbox({required this.isSelected, this.onTap});

  @override
  State<_CustomCheckbox> createState() => _CustomCheckboxState();
}

class _CustomCheckboxState extends State<_CustomCheckbox> {
  bool isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => isHovered = true),
      onExit: (_) => setState(() => isHovered = false),
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOutCubic,
          width: 18,
          height: 18,
          decoration: BoxDecoration(
            color: widget.isSelected
                ? AppTheme.primaryColor
                : (isHovered
                      ? AppTheme.primaryColor.withValues(alpha: 0.05)
                      : Colors.white),
            borderRadius: BorderRadius.circular(5),
            border: Border.all(
              color: widget.isSelected
                  ? AppTheme.primaryColor
                  : (isHovered
                        ? AppTheme.primaryColor.withValues(alpha: 0.5)
                        : AppTheme.borderColor),
              width: 1.5,
            ),
          ),
          child: widget.isSelected
              ? const Icon(Icons.check_rounded, size: 12, color: Colors.white)
              : null,
        ),
      ),
    );
  }
}

class _LeadColumnConfig {
  final String title;
  final int flex;
  final bool isCenter;

  const _LeadColumnConfig(this.title, this.flex, {this.isCenter = false});
}
