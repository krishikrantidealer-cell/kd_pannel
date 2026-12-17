import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:syncfusion_flutter_datepicker/datepicker.dart';
import 'package:kd_pannel/app_theme.dart';
import 'package:kd_pannel/core/utils/currency_utils.dart';
import 'package:kd_pannel/features/admin/presentation/bloc/dealers_bloc.dart';
import 'package:kd_pannel/features/admin/presentation/bloc/leads_state.dart';
import 'package:kd_pannel/features/admin/presentation/widgets/team/team_shared_widgets.dart';

class TeamLeadConversionsTabView extends StatefulWidget {
  final LeadsState state;
  final bool isDesktop;
  final bool isMobile;
  final List<Map<String, dynamic>> deletedUsersList;

  const TeamLeadConversionsTabView({
    super.key,
    required this.state,
    required this.isDesktop,
    required this.isMobile,
    required this.deletedUsersList,
  });

  @override
  State<TeamLeadConversionsTabView> createState() =>
      _TeamLeadConversionsTabViewState();
}

class _TeamLeadConversionsTabViewState
    extends State<TeamLeadConversionsTabView> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  DateTimeRange? _conversionDateRange;
  int _sortColumnIndex = 1; // Default sort: Revenue descending
  bool _sortAscending = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    _conversionDateRange = DateTimeRange(start: today, end: today);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _isWithinDateRange(dynamic dateVal) {
    if (_conversionDateRange == null) return true;
    if (dateVal == null) return false;

    DateTime? dt;
    if (dateVal is DateTime) {
      dt = dateVal;
    } else if (dateVal is String) {
      dt = DateTime.tryParse(dateVal);
    } else if (dateVal is int) {
      dt = DateTime.fromMillisecondsSinceEpoch(dateVal);
    } else if (dateVal is Map) {
      final d = dateVal['\$date'] ?? dateVal['date'];
      if (d is String) {
        dt = DateTime.tryParse(d);
      } else if (d is int) {
        dt = DateTime.fromMillisecondsSinceEpoch(d);
      } else if (d is Map && d['\$numberLong'] != null) {
        final ms = int.tryParse(d['\$numberLong'].toString());
        if (ms != null) dt = DateTime.fromMillisecondsSinceEpoch(ms);
      }
    }

    if (dt == null) return false;

    final localDt = dt.toLocal();
    final start = DateTime(
      _conversionDateRange!.start.year,
      _conversionDateRange!.start.month,
      _conversionDateRange!.start.day,
      0,
      0,
      0,
      0,
    );
    final end = DateTime(
      _conversionDateRange!.end.year,
      _conversionDateRange!.end.month,
      _conversionDateRange!.end.day,
      23,
      59,
      59,
      999,
    );

    return !localDt.isBefore(start) && !localDt.isAfter(end);
  }

  Widget _buildDateFilterRow() {
    String selectedPreset = 'All Time';
    if (_conversionDateRange != null) {
      final now = DateTime.now();
      final todayStart = DateTime(now.year, now.month, now.day);
      final yesterdayStart = todayStart.subtract(const Duration(days: 1));
      final start = DateTime(
        _conversionDateRange!.start.year,
        _conversionDateRange!.start.month,
        _conversionDateRange!.start.day,
      );
      final end = DateTime(
        _conversionDateRange!.end.year,
        _conversionDateRange!.end.month,
        _conversionDateRange!.end.day,
      );
      final diffDays = end.difference(start).inDays;

      if (start == todayStart && end == todayStart) {
        selectedPreset = 'Today';
      } else if (start == yesterdayStart && end == yesterdayStart) {
        selectedPreset = 'Yesterday';
      } else if (end == todayStart && (diffDays == 6 || diffDays == 7)) {
        selectedPreset = 'Last 7 Days';
      } else if (end == todayStart &&
          (diffDays == 29 || diffDays == 30 || diffDays == 31)) {
        selectedPreset = 'Last 30 Days';
      } else {
        selectedPreset = 'Custom';
      }
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.calendar_today_rounded,
            size: 16,
            color: AppTheme.primaryColor,
          ),
          const SizedBox(width: 8),
          Text(
            'Timeframe: ',
            style: GoogleFonts.outfit(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _buildDateFilterPill(
                  'All Time',
                  selectedPreset == 'All Time',
                  () {
                    setState(() => _conversionDateRange = null);
                  },
                ),
                _buildDateFilterPill(
                  'Today',
                  selectedPreset == 'Today',
                  () {
                    final now = DateTime.now();
                    setState(
                      () => _conversionDateRange = DateTimeRange(
                        start: DateTime(now.year, now.month, now.day),
                        end: DateTime(now.year, now.month, now.day),
                      ),
                    );
                  },
                ),
                _buildDateFilterPill(
                  'Yesterday',
                  selectedPreset == 'Yesterday',
                  () {
                    final now = DateTime.now();
                    final y = DateTime(now.year, now.month, now.day)
                        .subtract(const Duration(days: 1));
                    setState(
                      () => _conversionDateRange = DateTimeRange(start: y, end: y),
                    );
                  },
                ),
                _buildDateFilterPill(
                  'Last 7 Days',
                  selectedPreset == 'Last 7 Days',
                  () {
                    final now = DateTime.now();
                    setState(
                      () => _conversionDateRange = DateTimeRange(
                        start: DateTime(
                          now.year,
                          now.month,
                          now.day,
                        ).subtract(const Duration(days: 6)),
                        end: DateTime(now.year, now.month, now.day),
                      ),
                    );
                  },
                ),
                _buildDateFilterPill(
                  'Last 30 Days',
                  selectedPreset == 'Last 30 Days',
                  () {
                    final now = DateTime.now();
                    setState(
                      () => _conversionDateRange = DateTimeRange(
                        start: DateTime(
                          now.year,
                          now.month,
                          now.day,
                        ).subtract(const Duration(days: 29)),
                        end: DateTime(now.year, now.month, now.day),
                      ),
                    );
                  },
                ),
                _buildDateFilterPill(
                  _conversionDateRange != null && selectedPreset == 'Custom'
                      ? (_conversionDateRange!.start.year ==
                                  _conversionDateRange!.end.year &&
                              _conversionDateRange!.start.month ==
                                  _conversionDateRange!.end.month &&
                              _conversionDateRange!.start.day ==
                                  _conversionDateRange!.end.day
                          ? '${_conversionDateRange!.start.day}/${_conversionDateRange!.start.month}'
                          : '${_conversionDateRange!.start.day}/${_conversionDateRange!.start.month} - ${_conversionDateRange!.end.day}/${_conversionDateRange!.end.month}')
                      : 'Custom Range 📅',
                  selectedPreset == 'Custom',
                  () {
                    showDialog(
                      context: context,
                      builder: (dialogCtx) => AlertDialog(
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
                            selectionShape:
                                DateRangePickerSelectionShape.rectangle,
                            rangeSelectionColor:
                                AppTheme.primaryColor.withValues(alpha: 0.12),
                            startRangeSelectionColor: AppTheme.primaryColor,
                            endRangeSelectionColor: AppTheme.primaryColor,
                            minDate: DateTime(2020),
                            maxDate:
                                DateTime.now().add(const Duration(days: 365)),
                            initialSelectedRange: _conversionDateRange != null
                                ? PickerDateRange(
                                    _conversionDateRange!.start,
                                    _conversionDateRange!.end,
                                  )
                                : null,
                            onSubmit: (Object? val) {
                              if (val is PickerDateRange &&
                                  val.startDate != null) {
                                final s = DateTime(
                                  val.startDate!.year,
                                  val.startDate!.month,
                                  val.startDate!.day,
                                );
                                final rawEnd = val.endDate ?? val.startDate!;
                                final e = DateTime(
                                  rawEnd.year,
                                  rawEnd.month,
                                  rawEnd.day,
                                );
                                setState(() {
                                  _conversionDateRange =
                                      DateTimeRange(start: s, end: e);
                                });
                                Navigator.pop(dialogCtx);
                              }
                            },
                            onCancel: () => Navigator.pop(dialogCtx),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDateFilterPill(
    String label,
    bool isSelected,
    VoidCallback onTap,
  ) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? AppTheme.primaryColor : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color:
                isSelected ? AppTheme.primaryColor : const Color(0xFFE2E8F0),
          ),
        ),
        child: Text(
          label,
          style: GoogleFonts.outfit(
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected ? Colors.white : AppTheme.textSecondary,
          ),
        ),
      ),
    );
  }

  void _showAgentBreakdownModal(
    BuildContext context, {
    required Map<String, dynamic> agent,
    required String name,
    required List<Map<String, dynamic>> convertedDealers,
    required List<Map<String, dynamic>> activeLeads,
    required List<Map<String, dynamic>> deletedLeads,
    required List<Map<String, dynamic>> agentOrders,
    required Map<String, double> dealerSalesAmountMap,
    required Map<String, int> dealerOrdersCountMap,
    required double totalSalesAmount,
    required double conversionRate,
    required int dealersWithOrdersCount,
    required int totalDealerOrders,
    required bool isTimeframeFiltered,
    required int? timeframeConversionsCount,
  }) {
    showDialog(
      context: context,
      builder: (dialogCtx) {
        return _AgentBreakdownDialog(
          agent: agent,
          name: name,
          convertedDealers: convertedDealers,
          activeLeads: activeLeads,
          deletedLeads: deletedLeads,
          agentOrders: agentOrders,
          dealerSalesAmountMap: dealerSalesAmountMap,
          dealerOrdersCountMap: dealerOrdersCountMap,
          totalSalesAmount: totalSalesAmount,
          conversionRate: conversionRate,
          dealersWithOrdersCount: dealersWithOrdersCount,
          totalDealerOrders: totalDealerOrders,
          isTimeframeFiltered: isTimeframeFiltered,
          timeframeConversionsCount: timeframeConversionsCount,
        );
      },
    );
  }

  Widget _buildAgentConversionCard(
    BuildContext context, {
    required Map<String, dynamic> agent,
    required String name,
    required List<Map<String, dynamic>> convertedDealers,
    required List<Map<String, dynamic>> activeLeads,
    required List<Map<String, dynamic>> deletedLeads,
    required List<Map<String, dynamic>> agentOrders,
    required int totalAssigned,
    required double conversionRate,
    required int dealersWithOrdersCount,
    required int totalDealerOrders,
    required double totalSalesAmount,
    required Map<String, double> dealerSalesAmountMap,
    required Map<String, int> dealerOrdersCountMap,
    required double ordersPerDealer,
    required double dealerOrderActivationRate,
    int? timeframeConversionsCount,
    bool isTimeframeFiltered = false,
  }) {
    Color rateBadgeColor;
    Color rateBgColor;
    if (conversionRate >= 25.0) {
      rateBadgeColor = const Color(0xFF10B981);
      rateBgColor = const Color(0xFFECFDF5);
    } else if (conversionRate >= 10.0) {
      rateBadgeColor = const Color(0xFFF59E0B);
      rateBgColor = const Color(0xFFFFFBEB);
    } else {
      rateBadgeColor = const Color(0xFF64748B);
      rateBgColor = const Color(0xFFF8FAFC);
    }

    final email = agent['email'] ?? 'No email';
    final phone = agent['phoneNumber'] ?? 'No phone';
    final double avgOrderValue = totalDealerOrders > 0
        ? totalSalesAmount / totalDealerOrders
        : 0.0;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            _showAgentBreakdownModal(
              context,
              agent: agent,
              name: name,
              convertedDealers: convertedDealers,
              activeLeads: activeLeads,
              deletedLeads: deletedLeads,
              agentOrders: agentOrders,
              dealerSalesAmountMap: dealerSalesAmountMap,
              dealerOrdersCountMap: dealerOrdersCountMap,
              totalSalesAmount: totalSalesAmount,
              conversionRate: conversionRate,
              dealersWithOrdersCount: dealersWithOrdersCount,
              totalDealerOrders: totalDealerOrders,
              isTimeframeFiltered: isTimeframeFiltered,
              timeframeConversionsCount: timeframeConversionsCount,
            );
          },
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Header Row
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    CircleAvatar(
                      backgroundColor:
                          AppTheme.primaryColor.withValues(alpha: 0.12),
                      radius: 22,
                      child: Text(
                        name.isNotEmpty ? name[0].toUpperCase() : 'S',
                        style: GoogleFonts.outfit(
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryColor,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  name,
                                  style: GoogleFonts.outfit(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.textPrimary,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEFF6FF),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: const Color(0xFFBFDBFE),
                                  ),
                                ),
                                child: Text(
                                  'Sales Agent',
                                  style: GoogleFonts.outfit(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFF1D4ED8),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '$email • $phone',
                            style: GoogleFonts.outfit(
                              fontSize: 12,
                              color: AppTheme.textSecondary,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    // Action button
                    OutlinedButton.icon(
                      onPressed: () {
                        _showAgentBreakdownModal(
                          context,
                          agent: agent,
                          name: name,
                          convertedDealers: convertedDealers,
                          activeLeads: activeLeads,
                          deletedLeads: deletedLeads,
                          agentOrders: agentOrders,
                          dealerSalesAmountMap: dealerSalesAmountMap,
                          dealerOrdersCountMap: dealerOrdersCountMap,
                          totalSalesAmount: totalSalesAmount,
                          conversionRate: conversionRate,
                          dealersWithOrdersCount: dealersWithOrdersCount,
                          totalDealerOrders: totalDealerOrders,
                          isTimeframeFiltered: isTimeframeFiltered,
                          timeframeConversionsCount: timeframeConversionsCount,
                        );
                      },
                      icon: const Icon(Icons.tune_rounded, size: 14),
                      label: Text(
                        'View Breakdown',
                        style: GoogleFonts.outfit(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.primaryColor,
                        side: const BorderSide(color: AppTheme.borderColor),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                // 3 Clean Sections Grid
                LayoutBuilder(
                  builder: (context, constraints) {
                    final bool isCompact = constraints.maxWidth < 700;
                    if (isCompact) {
                      return Column(
                        children: [
                          _buildSalesSection(
                            totalSalesAmount,
                            totalDealerOrders,
                            avgOrderValue,
                          ),
                          const SizedBox(height: 10),
                          _buildConversionFunnelSection(
                            conversionRate,
                            convertedDealers.length,
                            activeLeads.length,
                            deletedLeads.length,
                            rateBadgeColor,
                            rateBgColor,
                            isTimeframeFiltered,
                            timeframeConversionsCount,
                          ),
                          const SizedBox(height: 10),
                          _buildActivationSection(
                            dealersWithOrdersCount,
                            convertedDealers.length,
                            dealerOrderActivationRate,
                            ordersPerDealer,
                          ),
                        ],
                      );
                    }

                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Section 1: Sales & Revenue
                        Expanded(
                          child: _buildSalesSection(
                            totalSalesAmount,
                            totalDealerOrders,
                            avgOrderValue,
                          ),
                        ),
                        const SizedBox(width: 12),
                        // Section 2: Conversion Funnel
                        Expanded(
                          child: _buildConversionFunnelSection(
                            conversionRate,
                            convertedDealers.length,
                            activeLeads.length,
                            deletedLeads.length,
                            rateBadgeColor,
                            rateBgColor,
                            isTimeframeFiltered,
                            timeframeConversionsCount,
                          ),
                        ),
                        const SizedBox(width: 12),
                        // Section 3: Dealer Activation
                        Expanded(
                          child: _buildActivationSection(
                            dealersWithOrdersCount,
                            convertedDealers.length,
                            dealerOrderActivationRate,
                            ordersPerDealer,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSalesSection(
    double totalSales,
    int totalOrders,
    double avgOrderValue,
  ) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF0FDF4),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFDCFCE7)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.payments_outlined,
                size: 15,
                color: Color(0xFF059669),
              ),
              const SizedBox(width: 6),
              Text(
                'SALES & REVENUE',
                style: GoogleFonts.outfit(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.5,
                  color: const Color(0xFF059669),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            CurrencyUtils.formatInr(totalSales),
            style: GoogleFonts.outfit(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF047857),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '$totalOrders Orders',
                style: GoogleFonts.outfit(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF065F46),
                ),
              ),
              Text(
                'Avg ${CurrencyUtils.formatInr(avgOrderValue)}',
                style: GoogleFonts.outfit(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF065F46),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildConversionFunnelSection(
    double conversionRate,
    int totalConverted,
    int activeLeads,
    int deletedLeads,
    Color rateBadgeColor,
    Color rateBgColor,
    bool isTimeframeFiltered,
    int? timeframeConversionsCount,
  ) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F9FF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE0F2FE)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.filter_alt_outlined,
                    size: 15,
                    color: Color(0xFF0284C7),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'CONVERSION FUNNEL',
                    style: GoogleFonts.outfit(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                      color: const Color(0xFF0284C7),
                    ),
                  ),
                ],
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: rateBgColor,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: rateBadgeColor.withValues(alpha: 0.3),
                  ),
                ),
                child: Text(
                  '${conversionRate.toStringAsFixed(1)}% Conv.',
                  style: GoogleFonts.outfit(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: rateBadgeColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            isTimeframeFiltered
                ? '${timeframeConversionsCount ?? 0} Converted'
                : '$totalConverted Converted',
            style: GoogleFonts.outfit(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF0369A1),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '$activeLeads Active Leads',
                style: GoogleFonts.outfit(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF075985),
                ),
              ),
              Text(
                '$deletedLeads Deleted',
                style: GoogleFonts.outfit(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFFE11D48),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildActivationSection(
    int dealersWithOrders,
    int totalDealers,
    double activationRate,
    double ordersPerDealer,
  ) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFAF5FF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFF3E8FF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.shopping_cart_checkout_rounded,
                    size: 15,
                    color: Color(0xFF7E22CE),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'DEALER ACTIVATION',
                    style: GoogleFonts.outfit(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                      color: const Color(0xFF7E22CE),
                    ),
                  ),
                ],
              ),
              Text(
                '${activationRate.toStringAsFixed(1)}% Active',
                style: GoogleFonts.outfit(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF7E22CE),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '$dealersWithOrders of $totalDealers Ordered',
            style: GoogleFonts.outfit(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF6B21A8),
            ),
          ),
          const SizedBox(height: 8),
          // Progress bar
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: totalDealers > 0 ? (dealersWithOrders / totalDealers) : 0,
              minHeight: 5,
              backgroundColor: const Color(0xFFE9D5FF),
              valueColor: const AlwaysStoppedAnimation<Color>(
                Color(0xFF9333EA),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dealersState = context.watch<DealersBloc>().state;
    final allOrders = dealersState.allRawOrders;

    final allSalesAgents = widget.state.allRawUsers.where((u) {
      if (u['role'] != 'sales') return false;
      final fullName =
          '${u['firstName'] ?? ''} ${u['lastName'] ?? ''}'.trim().toLowerCase();
      final email = (u['email'] ?? '').toString().trim().toLowerCase();
      if (fullName == 'ram charan' || email == 'agronomistebs@gmail.com') {
        return false;
      }
      return true;
    }).toList();

    final Set<String> salesAgentIds = allSalesAgents
        .map((a) => (a['_id'] ?? a['\$oid'] ?? a['id'])?.toString())
        .whereType<String>()
        .toSet();

    final filteredAgents = allSalesAgents.where((agent) {
      final name = '${agent['firstName'] ?? ''} ${agent['lastName'] ?? ''}'
          .toLowerCase();
      final email = (agent['email'] ?? '').toLowerCase();
      final phone = (agent['phoneNumber'] ?? '').toLowerCase();
      final query = _searchQuery.toLowerCase();
      return name.contains(query) ||
          email.contains(query) ||
          phone.contains(query);
    }).toList()
      ..sort((a, b) {
        final aIsEram =
            '${a['firstName'] ?? ''} ${a['lastName'] ?? ''}'.trim().toLowerCase() ==
                    'eram istiyaque' ||
                (a['email'] ?? '').toString().trim().toLowerCase() ==
                    'sales6.essential@gmail.com';
        final bIsEram =
            '${b['firstName'] ?? ''} ${b['lastName'] ?? ''}'.trim().toLowerCase() ==
                    'eram istiyaque' ||
                (b['email'] ?? '').toString().trim().toLowerCase() ==
                    'sales6.essential@gmail.com';
        if (aIsEram && !bIsEram) return 1;
        if (!aIsEram && bIsEram) return -1;
        return 0;
      });

    final Map<String, List<Map<String, dynamic>>> allConvertedDealersMap = {};
    final Map<String, List<Map<String, dynamic>>> timeframeConvertedDealersMap =
        {};
    final Map<String, List<Map<String, dynamic>>> activeLeadsMap = {};
    final Map<String, List<Map<String, dynamic>>> deletedLeadsMap = {};
    final Map<String, List<Map<String, dynamic>>> agentOrdersMap = {};
    final Map<String, Set<String>> dealersWithOrdersMap = {};
    final Map<String, int> agentOrdersCountMap = {};
    final Map<String, double> agentSalesAmountMap = {};
    final Map<String, double> dealerSalesAmountMap = {};
    final Map<String, int> dealerOrdersCountMap = {};
    final Map<String, String> userToAgentMap = {};

    int totalTeamConversions = 0;
    int totalTeamDeletedLeads = 0;
    int totalTeamOrders = 0;
    double totalTeamSalesAmount = 0.0;

    final List<Map<String, dynamic>> combinedUsers = [
      ...dealersState.allRawUsers,
      ...widget.state.allRawUsers,
      ...widget.deletedUsersList,
    ];
    final Set<String> processedUserIds = {};

    for (final user in combinedUsers) {
      final uid = (user['_id'] ?? user['\$oid'] ?? user['id'])?.toString();
      if (uid == null || uid.isEmpty) continue;

      final agentIdObj = user['assignedAgent'];
      String? agentId;
      if (agentIdObj is Map) {
        agentId =
            (agentIdObj['_id'] ?? agentIdObj['\$oid'] ?? agentIdObj['id'])
                ?.toString();
      } else if (agentIdObj is String) {
        agentId = agentIdObj;
      }

      if (agentId != null && agentId.isNotEmpty) {
        userToAgentMap[uid] = agentId;
      }

      if (processedUserIds.contains(uid)) continue;
      processedUserIds.add(uid);

      final isDeleted = user['isDeleted'] == true ||
          user['status'] == 'deleted' ||
          user['trash'] == true;

      if (agentId != null && agentId.isNotEmpty) {
        if (isDeleted) {
          final deletedDate =
              user['deletedAt'] ?? user['createdAt'];
          if (_isWithinDateRange(deletedDate)) {
            deletedLeadsMap.putIfAbsent(agentId, () => []).add(user);
            totalTeamDeletedLeads++;
          }
        } else if (user['role'] == 'user') {
          final isVerified = user['kycStatus'] == 'verified';
          if (isVerified) {
            allConvertedDealersMap.putIfAbsent(agentId, () => []).add(user);
            final approvedDate =
                user['kycApprovedAt'] ?? user['verifiedAt'] ?? user['createdAt'];
            if (_isWithinDateRange(approvedDate)) {
              timeframeConvertedDealersMap
                  .putIfAbsent(agentId, () => [])
                  .add(user);
              totalTeamConversions++;
            }
          } else {
            final assignedDate = user['assignedAt'] ?? user['createdAt'];
            if (_isWithinDateRange(assignedDate)) {
              activeLeadsMap.putIfAbsent(agentId, () => []).add(user);
            }
          }
        }
      }
    }

    for (final order in allOrders) {
      final status = (order['orderStatus'] ?? '').toString().toLowerCase();
      if (status == 'cancelled') continue;

      final orderDate = order['createdAt'] ?? order['orderDate'];
      if (!_isWithinDateRange(orderDate)) continue;

      final userObj = order['user'];
      String? userId;
      String? agentId;

      if (userObj is Map) {
        userId =
            (userObj['_id'] ?? userObj['\$oid'] ?? userObj['id'])?.toString();
        final agentInUser = userObj['assignedAgent'];
        if (agentInUser is Map) {
          agentId = (agentInUser['_id'] ??
                  agentInUser['\$oid'] ??
                  agentInUser['id'])
              ?.toString();
        } else if (agentInUser is String) {
          agentId = agentInUser;
        }
      } else if (userObj is String) {
        userId = userObj;
      }

      if ((agentId == null || !salesAgentIds.contains(agentId)) && userId != null) {
        agentId = userToAgentMap[userId];
      }

      if ((agentId == null || !salesAgentIds.contains(agentId)) && order['createdBy'] != null) {
        final createdBy = order['createdBy'];
        String? creatorId;
        if (createdBy is Map) {
          creatorId = (createdBy['_id'] ??
                  createdBy['\$oid'] ??
                  createdBy['id'])
              ?.toString();
        } else if (createdBy is String) {
          creatorId = createdBy;
        }
        if (creatorId != null && salesAgentIds.contains(creatorId)) {
          agentId = creatorId;
        }
      }

      if (agentId != null && agentId.isNotEmpty && salesAgentIds.contains(agentId)) {
        final double orderAmount = CurrencyUtils.parse(
          order['totalAmount'] ??
              order['grandTotal'] ??
              order['total'] ??
              order['payableAmount'] ??
              0,
        );

        agentOrdersMap.putIfAbsent(agentId, () => []).add(order);

        if (userId != null && userId.isNotEmpty) {
          dealersWithOrdersMap.putIfAbsent(agentId, () => {}).add(userId);
          dealerSalesAmountMap[userId] =
              (dealerSalesAmountMap[userId] ?? 0.0) + orderAmount;
          dealerOrdersCountMap[userId] =
              (dealerOrdersCountMap[userId] ?? 0) + 1;
        }

        agentOrdersCountMap[agentId] =
            (agentOrdersCountMap[agentId] ?? 0) + 1;
        agentSalesAmountMap[agentId] =
            (agentSalesAmountMap[agentId] ?? 0.0) + orderAmount;
        totalTeamOrders++;
        totalTeamSalesAmount += orderAmount;
      }
    }

    int totalDealersWithOrdersCount = dealersWithOrdersMap.values
        .fold<Set<String>>({}, (prev, set) => prev..addAll(set))
        .length;

    final bool isFiltered = _conversionDateRange != null;

    final int totalTeamActiveLeads = activeLeadsMap.values.fold(0, (sum, list) => sum + list.length);
    final int totalTeamAllConvertedDealers = allConvertedDealersMap.values.fold(0, (sum, list) => sum + list.length);
    final int totalBaseConverted = isFiltered ? totalTeamConversions : totalTeamAllConvertedDealers;
    final int effectiveBaseConverted = totalBaseConverted > 0 ? totalBaseConverted : totalTeamConversions;

    final int totalTeamAssignedPool = effectiveBaseConverted + totalTeamActiveLeads + totalTeamDeletedLeads;
    final double overallLeadToDealerRate = totalTeamAssignedPool > 0
        ? (effectiveBaseConverted / totalTeamAssignedPool) * 100
        : 0.0;

    final double overallDealerToOrderRate = effectiveBaseConverted > 0
        ? (totalDealersWithOrdersCount / effectiveBaseConverted) * 100
        : 0.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Top 5 Summary Cards
        if (widget.isDesktop)
          Row(
            children: [
              Expanded(
                child: buildSummaryCard(
                  'Lead → Dealer Conv.',
                  '${overallLeadToDealerRate.toStringAsFixed(1)}%',
                  Icons.filter_alt_rounded,
                  const Color(0xFF0284C7),
                  badgeText: '$effectiveBaseConverted Converted',
                  badgeBgColor: const Color(0xFFE0F2FE),
                  badgeColor: const Color(0xFF0284C7),
                  subtitle: '$effectiveBaseConverted of $totalTeamAssignedPool leads',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: buildSummaryCard(
                  'Dealer → Order Conv.',
                  '${overallDealerToOrderRate.toStringAsFixed(1)}%',
                  Icons.shopping_cart_checkout_rounded,
                  const Color(0xFF8B5CF6),
                  badgeText: '$totalDealersWithOrdersCount Ordered',
                  badgeBgColor: const Color(0xFFF3E8FF),
                  badgeColor: const Color(0xFF7E22CE),
                  subtitle: '$totalDealersWithOrdersCount of $effectiveBaseConverted dealers',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: buildSummaryCard(
                  'Total Orders',
                  '$totalTeamOrders Orders',
                  Icons.shopping_bag_rounded,
                  const Color(0xFF0EA5E9),
                  subtitle: totalTeamOrders > 0
                      ? 'Avg. ${CurrencyUtils.formatInr(totalTeamSalesAmount / totalTeamOrders)}/order'
                      : '0 orders',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: buildSummaryCard(
                  'Total Sales Revenue',
                  CurrencyUtils.formatInr(totalTeamSalesAmount),
                  Icons.currency_rupee_rounded,
                  const Color(0xFF059669),
                  subtitle: '$totalDealersWithOrdersCount purchasing dealers',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: buildSummaryCard(
                  'Active & Deleted Leads',
                  '$totalTeamActiveLeads Active',
                  Icons.people_alt_rounded,
                  const Color(0xFFF59E0B),
                  subtitle: '$totalTeamDeletedLeads deleted leads',
                ),
              ),
            ],
          )
        else
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              SizedBox(
                width: (MediaQuery.of(context).size.width - 48) / 2,
                child: buildSummaryCard(
                  'Lead → Dealer Conv.',
                  '${overallLeadToDealerRate.toStringAsFixed(1)}%',
                  Icons.filter_alt_rounded,
                  const Color(0xFF0284C7),
                  badgeText: '$effectiveBaseConverted Converted',
                  badgeBgColor: const Color(0xFFE0F2FE),
                  badgeColor: const Color(0xFF0284C7),
                  subtitle: '$effectiveBaseConverted of $totalTeamAssignedPool leads',
                ),
              ),
              SizedBox(
                width: (MediaQuery.of(context).size.width - 48) / 2,
                child: buildSummaryCard(
                  'Dealer → Order Conv.',
                  '${overallDealerToOrderRate.toStringAsFixed(1)}%',
                  Icons.shopping_cart_checkout_rounded,
                  const Color(0xFF8B5CF6),
                  badgeText: '$totalDealersWithOrdersCount Ordered',
                  badgeBgColor: const Color(0xFFF3E8FF),
                  badgeColor: const Color(0xFF7E22CE),
                  subtitle: '$totalDealersWithOrdersCount of $effectiveBaseConverted dealers',
                ),
              ),
              SizedBox(
                width: (MediaQuery.of(context).size.width - 48) / 2,
                child: buildSummaryCard(
                  'Total Orders',
                  '$totalTeamOrders Orders',
                  Icons.shopping_bag_rounded,
                  const Color(0xFF0EA5E9),
                  subtitle: totalTeamOrders > 0
                      ? 'Avg. ${CurrencyUtils.formatInr(totalTeamSalesAmount / totalTeamOrders)}/order'
                      : '0 orders',
                ),
              ),
              SizedBox(
                width: (MediaQuery.of(context).size.width - 48) / 2,
                child: buildSummaryCard(
                  'Total Sales Revenue',
                  CurrencyUtils.formatInr(totalTeamSalesAmount),
                  Icons.currency_rupee_rounded,
                  const Color(0xFF059669),
                  subtitle: '$totalDealersWithOrdersCount purchasing dealers',
                ),
              ),
              SizedBox(
                width: (MediaQuery.of(context).size.width - 48) / 2,
                child: buildSummaryCard(
                  'Active & Deleted Leads',
                  '$totalTeamActiveLeads Active',
                  Icons.people_alt_rounded,
                  const Color(0xFFF59E0B),
                  subtitle: '$totalTeamDeletedLeads deleted leads',
                ),
              ),
            ],
          ),
        const SizedBox(height: 20),
        _buildDateFilterRow(),
        const SizedBox(height: 20),

        // Search Bar
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.borderColor),
          ),
          child: Row(
            children: [
              Expanded(
                child: Container(
                  height: 42,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF9FAFB),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.borderColor),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.search,
                        size: 18,
                        color: AppTheme.textSecondary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _searchController,
                          style: GoogleFonts.outfit(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textPrimary,
                          ),
                          onChanged: (val) {
                            setState(() {
                              _searchQuery = val;
                            });
                          },
                          decoration: InputDecoration(
                            hintText:
                                'Search sales & conversion stats by sales agent...',
                            hintStyle: GoogleFonts.outfit(
                              fontSize: 14,
                              color: AppTheme.textSecondary,
                              fontWeight: FontWeight.w400,
                            ),
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                      if (_searchQuery.isNotEmpty)
                        IconButton(
                          icon: const Icon(Icons.clear, size: 16),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          onPressed: () {
                            _searchController.clear();
                            setState(() {
                              _searchQuery = '';
                            });
                          },
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // Agent Cards List
        if (filteredAgents.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(40),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppTheme.borderColor),
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.sentiment_dissatisfied_rounded,
                  size: 48,
                  color: AppTheme.textSecondary,
                ),
                const SizedBox(height: 12),
                Text(
                  'No sales agents found matching your query',
                  style: GoogleFonts.outfit(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
          )
        else if (widget.isMobile)
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: filteredAgents.length,
            separatorBuilder: (context, index) => const SizedBox(height: 14),
            itemBuilder: (context, index) {
              final agent = filteredAgents[index];
              final agentId = agent['_id']?.toString() ?? '';
              final allConvertedDealers =
                  allConvertedDealersMap[agentId] ?? [];
              final timeframeConversions =
                  timeframeConvertedDealersMap[agentId] ?? [];
              final activeLeads = activeLeadsMap[agentId] ?? [];
              final deletedLeads = deletedLeadsMap[agentId] ?? [];
              final agentOrders = agentOrdersMap[agentId] ?? [];

              final totalAssigned = (isFiltered
                      ? timeframeConversions.length
                      : allConvertedDealers.length) +
                  activeLeads.length +
                  deletedLeads.length;
              final double conversionRate = totalAssigned > 0
                  ? ((isFiltered
                              ? timeframeConversions.length
                              : allConvertedDealers.length) /
                          totalAssigned) *
                      100
                  : 0.0;

              final dealersWithOrdersSet = dealersWithOrdersMap[agentId] ?? {};
              final agentOrdersCount = agentOrdersCountMap[agentId] ?? 0;
              final double ordersPerDealer = allConvertedDealers.isNotEmpty
                  ? (agentOrdersCount / allConvertedDealers.length)
                  : 0.0;
              final double dealerOrderActivationRate =
                  allConvertedDealers.isNotEmpty
                      ? (dealersWithOrdersSet.length /
                              allConvertedDealers.length) *
                          100
                      : 0.0;

              final agentName =
                  '${agent['firstName'] ?? ''} ${agent['lastName'] ?? ''}'
                      .trim();
              final name = agentName.isNotEmpty
                  ? agentName
                  : (agent['shopName'] ?? agent['email'] ?? 'Sales Agent');

              final double agentSalesAmount =
                  agentSalesAmountMap[agentId] ?? 0.0;

              // Sort dealers: ordering dealers first, then highest sales
              final sortedDealers =
                  List<Map<String, dynamic>>.from(allConvertedDealers)
                    ..sort((a, b) {
                      final aId =
                          (a['_id'] ?? a['\$oid'] ?? a['id'])?.toString() ??
                              '';
                      final bId =
                          (b['_id'] ?? b['\$oid'] ?? b['id'])?.toString() ??
                              '';
                      final aSales = dealerSalesAmountMap[aId] ?? 0.0;
                      final bSales = dealerSalesAmountMap[bId] ?? 0.0;
                      if (aSales != bSales) return bSales.compareTo(aSales);
                      final aOrders = dealerOrdersCountMap[aId] ?? 0;
                      final bOrders = dealerOrdersCountMap[bId] ?? 0;
                      if (aOrders != bOrders) return bOrders.compareTo(aOrders);
                      return 0;
                    });

              return _buildAgentConversionCard(
                context,
                agent: agent,
                name: name,
                convertedDealers: sortedDealers,
                activeLeads: activeLeads,
                deletedLeads: deletedLeads,
                agentOrders: agentOrders,
                totalAssigned: totalAssigned,
                conversionRate: conversionRate,
                dealersWithOrdersCount: dealersWithOrdersSet.length,
                totalDealerOrders: agentOrdersCount,
                totalSalesAmount: agentSalesAmount,
                dealerSalesAmountMap: dealerSalesAmountMap,
                dealerOrdersCountMap: dealerOrdersCountMap,
                ordersPerDealer: ordersPerDealer,
                dealerOrderActivationRate: dealerOrderActivationRate,
                timeframeConversionsCount: timeframeConversions.length,
                isTimeframeFiltered: isFiltered,
              );
            },
          )
        else
          _buildAgentsDataTable(
            context,
            filteredAgents: filteredAgents,
            allConvertedDealersMap: allConvertedDealersMap,
            timeframeConvertedDealersMap: timeframeConvertedDealersMap,
            activeLeadsMap: activeLeadsMap,
            deletedLeadsMap: deletedLeadsMap,
            agentOrdersMap: agentOrdersMap,
            dealersWithOrdersMap: dealersWithOrdersMap,
            agentOrdersCountMap: agentOrdersCountMap,
            agentSalesAmountMap: agentSalesAmountMap,
            dealerSalesAmountMap: dealerSalesAmountMap,
            dealerOrdersCountMap: dealerOrdersCountMap,
            isFiltered: isFiltered,
          ),
      ],
    );
  }

  Widget _buildAgentsDataTable(
    BuildContext context, {
    required List<Map<String, dynamic>> filteredAgents,
    required Map<String, List<Map<String, dynamic>>> allConvertedDealersMap,
    required Map<String, List<Map<String, dynamic>>> timeframeConvertedDealersMap,
    required Map<String, List<Map<String, dynamic>>> activeLeadsMap,
    required Map<String, List<Map<String, dynamic>>> deletedLeadsMap,
    required Map<String, List<Map<String, dynamic>>> agentOrdersMap,
    required Map<String, Set<String>> dealersWithOrdersMap,
    required Map<String, int> agentOrdersCountMap,
    required Map<String, double> agentSalesAmountMap,
    required Map<String, double> dealerSalesAmountMap,
    required Map<String, int> dealerOrdersCountMap,
    required bool isFiltered,
  }) {
    final rowsData = filteredAgents.map((agent) {
      final agentId = agent['_id']?.toString() ?? '';
      final allConvertedDealers = allConvertedDealersMap[agentId] ?? [];
      final timeframeConversions = timeframeConvertedDealersMap[agentId] ?? [];
      final activeLeads = activeLeadsMap[agentId] ?? [];
      final deletedLeads = deletedLeadsMap[agentId] ?? [];
      final agentOrders = agentOrdersMap[agentId] ?? [];
      final convertedCount = isFiltered
          ? timeframeConversions.length
          : allConvertedDealers.length;
      final totalAssigned =
          convertedCount + activeLeads.length + deletedLeads.length;
      final double conversionRate =
          totalAssigned > 0 ? (convertedCount / totalAssigned) * 100 : 0.0;
      final dealersWithOrdersSet = dealersWithOrdersMap[agentId] ?? {};
      final agentOrdersCount = agentOrdersCountMap[agentId] ?? 0;
      final double activationRate = allConvertedDealers.isNotEmpty
          ? (dealersWithOrdersSet.length / allConvertedDealers.length) * 100
          : 0.0;
      final double salesAmount = agentSalesAmountMap[agentId] ?? 0.0;
      final double avgOrder =
          agentOrdersCount > 0 ? salesAmount / agentOrdersCount : 0.0;

      final agentName =
          '${agent['firstName'] ?? ''} ${agent['lastName'] ?? ''}'.trim();
      final name = agentName.isNotEmpty
          ? agentName
          : (agent['shopName'] ?? agent['email'] ?? 'Sales Agent').toString();

      final sortedDealers = List<Map<String, dynamic>>.from(allConvertedDealers)
        ..sort((a, b) {
          final aId = (a['_id'] ?? a['\$oid'] ?? a['id'])?.toString() ?? '';
          final bId = (b['_id'] ?? b['\$oid'] ?? b['id'])?.toString() ?? '';
          final aSales = dealerSalesAmountMap[aId] ?? 0.0;
          final bSales = dealerSalesAmountMap[bId] ?? 0.0;
          if (aSales != bSales) return bSales.compareTo(aSales);
          final aOrders = dealerOrdersCountMap[aId] ?? 0;
          final bOrders = dealerOrdersCountMap[bId] ?? 0;
          return bOrders.compareTo(aOrders);
        });

      return {
        'agent': agent,
        'name': name,
        'email': (agent['email'] ?? '').toString(),
        'phone': (agent['phoneNumber'] ?? '').toString(),
        'salesAmount': salesAmount,
        'ordersCount': agentOrdersCount,
        'avgOrder': avgOrder,
        'convertedCount': convertedCount,
        'allConvertedCount': allConvertedDealers.length,
        'conversionRate': conversionRate,
        'activeLeadsCount': activeLeads.length,
        'deletedLeadsCount': deletedLeads.length,
        'dealersWithOrdersCount': dealersWithOrdersSet.length,
        'activationRate': activationRate,
        'sortedDealers': sortedDealers,
        'activeLeads': activeLeads,
        'deletedLeads': deletedLeads,
        'agentOrders': agentOrders,
        'timeframeCount': timeframeConversions.length,
      };
    }).toList();

    rowsData.sort((a, b) {
      final aIsEram = (a['name'] as String).trim().toLowerCase() == 'eram istiyaque' ||
          (a['email'] as String).trim().toLowerCase() == 'sales6.essential@gmail.com';
      final bIsEram = (b['name'] as String).trim().toLowerCase() == 'eram istiyaque' ||
          (b['email'] as String).trim().toLowerCase() == 'sales6.essential@gmail.com';
      if (aIsEram && !bIsEram) return 1;
      if (!aIsEram && bIsEram) return -1;

      int cmp = 0;
      switch (_sortColumnIndex) {
        case 0:
          cmp = (a['name'] as String)
              .toLowerCase()
              .compareTo((b['name'] as String).toLowerCase());
          break;
        case 1:
          cmp = (a['salesAmount'] as double).compareTo(b['salesAmount'] as double);
          break;
        case 2:
          cmp = (a['ordersCount'] as int).compareTo(b['ordersCount'] as int);
          break;
        case 3:
          cmp = (a['avgOrder'] as double).compareTo(b['avgOrder'] as double);
          break;
        case 4:
          cmp = (a['convertedCount'] as int).compareTo(b['convertedCount'] as int);
          break;
        case 5:
          cmp = (a['conversionRate'] as double)
              .compareTo(b['conversionRate'] as double);
          break;
        case 6:
          cmp = (a['activeLeadsCount'] as int)
              .compareTo(b['activeLeadsCount'] as int);
          break;
        case 7:
          cmp = (a['deletedLeadsCount'] as int)
              .compareTo(b['deletedLeadsCount'] as int);
          break;
        case 8:
          cmp = (a['activationRate'] as double)
              .compareTo(b['activationRate'] as double);
          break;
      }
      return _sortAscending ? cmp : -cmp;
    });

    void onSort(int colIdx, bool asc) {
      setState(() {
        _sortColumnIndex = colIdx;
        _sortAscending = asc;
      });
    }

    final headerStyle = GoogleFonts.outfit(
      fontSize: 11,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.4,
      color: const Color(0xFF64748B),
    );

    final double sumSales = rowsData.fold(0.0, (s, r) => s + (r['salesAmount'] as double));
    final int sumOrders = rowsData.fold(0, (s, r) => s + (r['ordersCount'] as int));
    final double totalAvgOrder = sumOrders > 0 ? sumSales / sumOrders : 0.0;
    final int sumConverted = rowsData.fold(0, (s, r) => s + (r['convertedCount'] as int));
    final int sumAllConverted = rowsData.fold(0, (s, r) => s + (r['allConvertedCount'] as int));
    final int sumActive = rowsData.fold(0, (s, r) => s + (r['activeLeadsCount'] as int));
    final int sumDeleted = rowsData.fold(0, (s, r) => s + (r['deletedLeadsCount'] as int));
    final int sumWithOrders = rowsData.fold(0, (s, r) => s + (r['dealersWithOrdersCount'] as int));
    final int totalAssignedAll = sumConverted + sumActive + sumDeleted;
    final double teamConvPct = totalAssignedAll > 0 ? (sumConverted / totalAssignedAll) * 100 : 0.0;
    final double teamActPct = sumAllConverted > 0 ? (sumWithOrders / sumAllConverted) * 100 : 0.0;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.025),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: constraints.maxWidth),
              child: DataTable(
                sortColumnIndex: _sortColumnIndex,
                sortAscending: _sortAscending,
                headingRowColor: WidgetStateProperty.all(const Color(0xFFF8FAFC)),
                dividerThickness: 0.6,
                headingRowHeight: 40,
                dataRowMinHeight: 48,
                dataRowMaxHeight: 52,
                horizontalMargin: 14,
                columnSpacing: 16,
                showCheckboxColumn: false,
                columns: [
                  DataColumn(label: Text('SALES AGENT', style: headerStyle), onSort: onSort),
                  DataColumn(numeric: true, label: Text('REVENUE', style: headerStyle), onSort: onSort),
                  DataColumn(numeric: true, label: Text('ORDERS', style: headerStyle), onSort: onSort),
                  DataColumn(numeric: true, label: Text('AVG ORDER', style: headerStyle), onSort: onSort),
                  DataColumn(numeric: true, label: Text('CONVERTED', style: headerStyle), onSort: onSort),
                  DataColumn(numeric: true, label: Text('CONV. %', style: headerStyle), onSort: onSort),
                  DataColumn(numeric: true, label: Text('ACTIVE LEADS', style: headerStyle), onSort: onSort),
                  DataColumn(numeric: true, label: Text('DELETED', style: headerStyle), onSort: onSort),
                  DataColumn(numeric: true, label: Text('ACTIVATION', style: headerStyle), onSort: onSort),
                  DataColumn(label: Text('', style: headerStyle)),
                ],
                rows: [
                  ...List.generate(rowsData.length, (idx) {
                    final r = rowsData[idx];
                    final name = r['name'] as String;
                    final email = r['email'] as String;
                    final phone = r['phone'] as String;
                    final salesAmount = r['salesAmount'] as double;
                    final ordersCount = r['ordersCount'] as int;
                    final avgOrder = r['avgOrder'] as double;
                    final convertedCount = r['convertedCount'] as int;
                    final allConvertedCount = r['allConvertedCount'] as int;
                    final conversionRate = r['conversionRate'] as double;
                    final activeLeadsCount = r['activeLeadsCount'] as int;
                    final deletedLeadsCount = r['deletedLeadsCount'] as int;
                    final dealersWithOrdersCount = r['dealersWithOrdersCount'] as int;
                    final activationRate = r['activationRate'] as double;

                    final convColor = conversionRate >= 35
                        ? const Color(0xFF059669)
                        : (conversionRate >= 15 ? const Color(0xFFD97706) : const Color(0xFF64748B));
                    final actColor = activationRate >= 50
                        ? const Color(0xFF7C3AED)
                        : (activationRate >= 25 ? const Color(0xFF8B5CF6) : const Color(0xFF94A3B8));

                    void openModal() {
                      _showAgentBreakdownModal(
                        context,
                        agent: r['agent'] as Map<String, dynamic>,
                        name: name,
                        convertedDealers: r['sortedDealers'] as List<Map<String, dynamic>>,
                        activeLeads: r['activeLeads'] as List<Map<String, dynamic>>,
                        deletedLeads: r['deletedLeads'] as List<Map<String, dynamic>>,
                        agentOrders: r['agentOrders'] as List<Map<String, dynamic>>,
                        dealerSalesAmountMap: dealerSalesAmountMap,
                        dealerOrdersCountMap: dealerOrdersCountMap,
                        totalSalesAmount: salesAmount,
                        conversionRate: conversionRate,
                        dealersWithOrdersCount: dealersWithOrdersCount,
                        totalDealerOrders: ordersCount,
                        isTimeframeFiltered: isFiltered,
                        timeframeConversionsCount: r['timeframeCount'] as int,
                      );
                    }

                    final bool isTop3 = !_sortAscending && _sortColumnIndex == 1 && idx < 3 && salesAmount > 0;
                    final Color rankBg = idx == 0
                        ? const Color(0xFFFEF3C7)
                        : (idx == 1 ? const Color(0xFFF1F5F9) : const Color(0xFFFFEDD5));
                    final Color rankFg = idx == 0
                        ? const Color(0xFFB45309)
                        : (idx == 1 ? const Color(0xFF475569) : const Color(0xFFC2410C));

                    return DataRow(
                      color: idx.isOdd
                          ? WidgetStateProperty.all(const Color(0xFFFAFCFF))
                          : null,
                      onSelectChanged: (_) => openModal(),
                      cells: [
                        DataCell(
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 22,
                                alignment: Alignment.center,
                                padding: const EdgeInsets.symmetric(vertical: 2),
                                decoration: BoxDecoration(
                                  color: isTop3 ? rankBg : Colors.transparent,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  '${idx + 1}',
                                  style: GoogleFonts.outfit(
                                    fontSize: 11,
                                    fontWeight: isTop3 ? FontWeight.w800 : FontWeight.w500,
                                    color: isTop3 ? rankFg : const Color(0xFF94A3B8),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              CircleAvatar(
                                radius: 13,
                                backgroundColor: AppTheme.primaryColor.withValues(alpha: 0.1),
                                child: Text(
                                  name.isNotEmpty ? name[0].toUpperCase() : 'A',
                                  style: GoogleFonts.outfit(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.primaryColor,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    style: GoogleFonts.outfit(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.textPrimary,
                                    ),
                                  ),
                                  Text(
                                    phone.isNotEmpty ? phone : email,
                                    style: GoogleFonts.outfit(
                                      fontSize: 10.5,
                                      color: const Color(0xFF94A3B8),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        DataCell(Text(
                          CurrencyUtils.formatInr(salesAmount),
                          style: GoogleFonts.outfit(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: salesAmount > 0 ? const Color(0xFF065F46) : const Color(0xFF94A3B8),
                          ),
                        )),
                        DataCell(Text(
                          '$ordersCount',
                          style: GoogleFonts.outfit(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: ordersCount > 0 ? AppTheme.textPrimary : const Color(0xFF94A3B8),
                          ),
                        )),
                        DataCell(Text(
                          CurrencyUtils.formatInr(avgOrder),
                          style: GoogleFonts.outfit(
                            fontSize: 12,
                            color: const Color(0xFF64748B),
                          ),
                        )),
                        DataCell(Text(
                          '$convertedCount',
                          style: GoogleFonts.outfit(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: convertedCount > 0 ? const Color(0xFF0284C7) : const Color(0xFF94A3B8),
                          ),
                        )),
                        DataCell(
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: convColor.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '${conversionRate.toStringAsFixed(1)}%',
                              style: GoogleFonts.outfit(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: convColor,
                              ),
                            ),
                          ),
                        ),
                        DataCell(Text(
                          '$activeLeadsCount',
                          style: GoogleFonts.outfit(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textPrimary,
                          ),
                        )),
                        DataCell(Text(
                          '$deletedLeadsCount',
                          style: GoogleFonts.outfit(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: deletedLeadsCount > 0 ? Colors.red.shade600 : const Color(0xFF94A3B8),
                          ),
                        )),
                        DataCell(
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                '$dealersWithOrdersCount/$allConvertedCount (${activationRate.toStringAsFixed(0)}%)',
                                style: GoogleFonts.outfit(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: actColor,
                                ),
                              ),
                              const SizedBox(height: 3),
                              SizedBox(
                                width: 72,
                                height: 4,
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(2),
                                  child: LinearProgressIndicator(
                                    value: (activationRate / 100).clamp(0.0, 1.0),
                                    backgroundColor: const Color(0xFFF1F5F9),
                                    valueColor: AlwaysStoppedAnimation<Color>(actColor),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        DataCell(
                          InkWell(
                            onTap: openModal,
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                              decoration: BoxDecoration(
                                color: AppTheme.primaryColor.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.analytics_outlined, size: 13, color: AppTheme.primaryColor),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Breakdown',
                                    style: GoogleFonts.outfit(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.primaryColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  }),
                  // Team Total Summary Footer Row
                  DataRow(
                    color: WidgetStateProperty.all(const Color(0xFFF1F5F9)),
                    cells: [
                      DataCell(Text(
                        'Team Total (${rowsData.length} agents)',
                        style: GoogleFonts.outfit(fontSize: 12, fontWeight: FontWeight.w800, color: AppTheme.textPrimary),
                      )),
                      DataCell(Text(
                        CurrencyUtils.formatInr(sumSales),
                        style: GoogleFonts.outfit(fontSize: 12.5, fontWeight: FontWeight.w800, color: const Color(0xFF065F46)),
                      )),
                      DataCell(Text(
                        '$sumOrders',
                        style: GoogleFonts.outfit(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppTheme.textPrimary),
                      )),
                      DataCell(Text(
                        CurrencyUtils.formatInr(totalAvgOrder),
                        style: GoogleFonts.outfit(fontSize: 12, fontWeight: FontWeight.w700, color: AppTheme.textSecondary),
                      )),
                      DataCell(Text(
                        '$sumConverted',
                        style: GoogleFonts.outfit(fontSize: 12.5, fontWeight: FontWeight.w800, color: const Color(0xFF0284C7)),
                      )),
                      DataCell(Text(
                        '${teamConvPct.toStringAsFixed(1)}%',
                        style: GoogleFonts.outfit(fontSize: 12, fontWeight: FontWeight.w800, color: AppTheme.textPrimary),
                      )),
                      DataCell(Text(
                        '$sumActive',
                        style: GoogleFonts.outfit(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppTheme.textPrimary),
                      )),
                      DataCell(Text(
                        '$sumDeleted',
                        style: GoogleFonts.outfit(fontSize: 12.5, fontWeight: FontWeight.w800, color: Colors.red.shade600),
                      )),
                      DataCell(Text(
                        '$sumWithOrders/$sumAllConverted (${teamActPct.toStringAsFixed(0)}%)',
                        style: GoogleFonts.outfit(fontSize: 12, fontWeight: FontWeight.w800, color: const Color(0xFF7C3AED)),
                      )),
                      const DataCell(SizedBox.shrink()),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Detailed Breakdown Dialog with structured tabs
class _AgentBreakdownDialog extends StatefulWidget {
  final Map<String, dynamic> agent;
  final String name;
  final List<Map<String, dynamic>> convertedDealers;
  final List<Map<String, dynamic>> activeLeads;
  final List<Map<String, dynamic>> deletedLeads;
  final List<Map<String, dynamic>> agentOrders;
  final Map<String, double> dealerSalesAmountMap;
  final Map<String, int> dealerOrdersCountMap;
  final double totalSalesAmount;
  final double conversionRate;
  final int dealersWithOrdersCount;
  final int totalDealerOrders;
  final bool isTimeframeFiltered;
  final int? timeframeConversionsCount;

  const _AgentBreakdownDialog({
    required this.agent,
    required this.name,
    required this.convertedDealers,
    required this.activeLeads,
    required this.deletedLeads,
    required this.agentOrders,
    required this.dealerSalesAmountMap,
    required this.dealerOrdersCountMap,
    required this.totalSalesAmount,
    required this.conversionRate,
    required this.dealersWithOrdersCount,
    required this.totalDealerOrders,
    required this.isTimeframeFiltered,
    required this.timeframeConversionsCount,
  });

  @override
  State<_AgentBreakdownDialog> createState() => _AgentBreakdownDialogState();
}

class _AgentBreakdownDialogState extends State<_AgentBreakdownDialog>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _itemSearchController = TextEditingController();
  String _itemSearchQuery = '';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _itemSearchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _itemSearchQuery.toLowerCase();

    final filteredDealers = widget.convertedDealers.where((d) {
      final name =
          '${d['firstName'] ?? ''} ${d['lastName'] ?? ''}'.toLowerCase();
      final shop = (d['shopName'] ?? '').toLowerCase();
      final phone = (d['phoneNumber'] ?? d['phone'] ?? '').toLowerCase();
      return name.contains(query) ||
          shop.contains(query) ||
          phone.contains(query);
    }).toList();

    final filteredLeads = widget.activeLeads.where((l) {
      final name =
          '${l['firstName'] ?? ''} ${l['lastName'] ?? ''}'.toLowerCase();
      final shop = (l['shopName'] ?? '').toLowerCase();
      final phone = (l['phoneNumber'] ?? l['phone'] ?? '').toLowerCase();
      return name.contains(query) ||
          shop.contains(query) ||
          phone.contains(query);
    }).toList();

    final filteredDeleted = widget.deletedLeads.where((l) {
      final name =
          '${l['firstName'] ?? ''} ${l['lastName'] ?? ''}'.toLowerCase();
      final phone = (l['phoneNumber'] ?? l['phone'] ?? '').toLowerCase();
      return name.contains(query) || phone.contains(query);
    }).toList();

    final filteredOrders = widget.agentOrders.where((o) {
      final orderId = (o['_id'] ?? o['id'] ?? '').toString().toLowerCase();
      final userObj = o['user'];
      final userName = (userObj is Map
              ? '${userObj['firstName'] ?? ''} ${userObj['lastName'] ?? ''}'
              : '')
          .toLowerCase();
      return orderId.contains(query) || userName.contains(query);
    }).toList();

    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 850, maxHeight: 720),
        child: Column(
          children: [
            // Modal Header
            Container(
              padding: const EdgeInsets.fromLTRB(24, 20, 20, 16),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: AppTheme.borderColor)),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor:
                        AppTheme.primaryColor.withValues(alpha: 0.12),
                    radius: 20,
                    child: Text(
                      widget.name.isNotEmpty
                          ? widget.name[0].toUpperCase()
                          : 'S',
                      style: GoogleFonts.outfit(
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryColor,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${widget.name} • Detailed Breakdown',
                          style: GoogleFonts.outfit(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        Text(
                          '${CurrencyUtils.formatInr(widget.totalSalesAmount)} Total Sales · ${widget.totalDealerOrders} Orders · ${widget.conversionRate.toStringAsFixed(1)}% Conversion Rate',
                          style: GoogleFonts.outfit(
                            fontSize: 12,
                            color: AppTheme.textSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),

            // Tabs & Search Header
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              color: const Color(0xFFF8FAFC),
              child: Column(
                children: [
                  // Tab Bar
                  TabBar(
                    controller: _tabController,
                    isScrollable: true,
                    tabAlignment: TabAlignment.start,
                    labelColor: AppTheme.primaryColor,
                    unselectedLabelColor: AppTheme.textSecondary,
                    indicatorColor: AppTheme.primaryColor,
                    indicatorWeight: 3,
                    labelStyle: GoogleFonts.outfit(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                    unselectedLabelStyle: GoogleFonts.outfit(
                      fontWeight: FontWeight.w500,
                      fontSize: 13,
                    ),
                    tabs: [
                      Tab(
                        text: 'Converted Dealers (${widget.convertedDealers.length})',
                      ),
                      Tab(
                        text: 'Active Leads (${widget.activeLeads.length})',
                      ),
                      Tab(
                        text: 'Deleted Leads (${widget.deletedLeads.length})',
                      ),
                      Tab(
                        text: 'Orders (${widget.agentOrders.length})',
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // Search Box
                  Container(
                    height: 38,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppTheme.borderColor),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.search,
                          size: 16,
                          color: AppTheme.textSecondary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _itemSearchController,
                            style: GoogleFonts.outfit(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                            onChanged: (val) {
                              setState(() => _itemSearchQuery = val);
                            },
                            decoration: InputDecoration(
                              hintText: 'Filter current tab records...',
                              hintStyle: GoogleFonts.outfit(
                                fontSize: 13,
                                color: AppTheme.textSecondary,
                              ),
                              border: InputBorder.none,
                              isDense: true,
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                        ),
                        if (_itemSearchQuery.isNotEmpty)
                          IconButton(
                            icon: const Icon(Icons.clear, size: 14),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            onPressed: () {
                              _itemSearchController.clear();
                              setState(() => _itemSearchQuery = '');
                            },
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Tab Views
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  // Tab 1: Converted Dealers
                  _buildDealersList(filteredDealers),

                  // Tab 2: Active Leads
                  _buildLeadsList(filteredLeads),

                  // Tab 3: Deleted Leads
                  _buildDeletedList(filteredDeleted),

                  // Tab 4: Orders
                  _buildOrdersList(filteredOrders),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDealersList(List<Map<String, dynamic>> dealers) {
    if (dealers.isEmpty) {
      return Center(
        child: Text(
          'No converted dealers found',
          style: GoogleFonts.outfit(color: AppTheme.textSecondary),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: dealers.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final d = dealers[index];
        final dId = (d['_id'] ?? d['\$oid'] ?? d['id'])?.toString() ?? '';
        final firstName = d['firstName'] ?? '';
        final lastName = d['lastName'] ?? '';
        final personName = '$firstName $lastName'.trim();
        final shop = (d['shopName'] ?? '').toString();
        final phone = (d['phoneNumber'] ?? d['phone'] ?? '').toString();
        final title = personName.isNotEmpty
            ? personName
            : (shop.isNotEmpty ? shop : phone);

        final sales = widget.dealerSalesAmountMap[dId] ?? 0.0;
        final ordersCount = widget.dealerOrdersCountMap[dId] ?? 0;

        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.verified_rounded,
                size: 18,
                color: Color(0xFF10B981),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.outfit(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    if (shop.isNotEmpty && shop != title)
                      Text(
                        shop,
                        style: GoogleFonts.outfit(
                          fontSize: 11,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              if (phone.isNotEmpty) ...[
                Text(
                  phone,
                  style: GoogleFonts.outfit(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textSecondary,
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: ordersCount > 0
                      ? const Color(0xFFF3E8FF)
                      : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  ordersCount > 0 ? '$ordersCount Orders' : '0 Orders',
                  style: GoogleFonts.outfit(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: ordersCount > 0
                        ? const Color(0xFF7E22CE)
                        : AppTheme.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: sales > 0
                      ? const Color(0xFFECFDF5)
                      : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  sales > 0 ? CurrencyUtils.formatInr(sales) : '₹0 Sales',
                  style: GoogleFonts.outfit(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: sales > 0
                        ? const Color(0xFF059669)
                        : AppTheme.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildLeadsList(List<Map<String, dynamic>> leads) {
    if (leads.isEmpty) {
      return Center(
        child: Text(
          'No active leads found',
          style: GoogleFonts.outfit(color: AppTheme.textSecondary),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: leads.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final l = leads[index];
        final firstName = l['firstName'] ?? '';
        final lastName = l['lastName'] ?? '';
        final personName = '$firstName $lastName'.trim();
        final shop = (l['shopName'] ?? '').toString();
        final phone = (l['phoneNumber'] ?? l['phone'] ?? '').toString();
        final title = personName.isNotEmpty
            ? personName
            : (shop.isNotEmpty ? shop : phone);

        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.campaign_outlined,
                size: 18,
                color: Color(0xFF0284C7),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.outfit(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    if (shop.isNotEmpty && shop != title)
                      Text(
                        shop,
                        style: GoogleFonts.outfit(
                          fontSize: 11,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              if (phone.isNotEmpty)
                Text(
                  phone,
                  style: GoogleFonts.outfit(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textSecondary,
                  ),
                ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'Active Lead',
                  style: GoogleFonts.outfit(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF1D4ED8),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDeletedList(List<Map<String, dynamic>> deleted) {
    if (deleted.isEmpty) {
      return Center(
        child: Text(
          'No deleted leads found',
          style: GoogleFonts.outfit(color: AppTheme.textSecondary),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: deleted.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final d = deleted[index];
        final firstName = d['firstName'] ?? '';
        final lastName = d['lastName'] ?? '';
        final personName = '$firstName $lastName'.trim();
        final phone = (d['phoneNumber'] ?? d['phone'] ?? '').toString();
        final title = personName.isNotEmpty
            ? personName
            : (phone.isNotEmpty ? phone : 'Deleted Lead');

        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF1F2),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFFECDD3)),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.remove_circle_outline_rounded,
                size: 16,
                color: Color(0xFFE11D48),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: GoogleFonts.outfit(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFFBE123C),
                  ),
                ),
              ),
              if (phone.isNotEmpty)
                Text(
                  phone,
                  style: GoogleFonts.outfit(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFFBE123C),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildOrdersList(List<Map<String, dynamic>> orders) {
    if (orders.isEmpty) {
      return Center(
        child: Text(
          'No orders found for this sales agent',
          style: GoogleFonts.outfit(color: AppTheme.textSecondary),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: orders.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final o = orders[index];
        final orderId = (o['_id'] ?? o['id'] ?? '').toString();
        final userObj = o['user'];
        String userName = 'Client';
        if (userObj is Map) {
          final fn = userObj['firstName'] ?? '';
          final ln = userObj['lastName'] ?? '';
          final name = '$fn $ln'.trim();
          if (name.isNotEmpty) userName = name;
        }

        final double amount = CurrencyUtils.parse(
          o['totalAmount'] ??
              o['grandTotal'] ??
              o['total'] ??
              o['payableAmount'] ??
              0,
        );
        final status = (o['orderStatus'] ?? 'Completed').toString();

        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.shopping_bag_outlined,
                size: 18,
                color: Color(0xFF7E22CE),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      userName,
                      style: GoogleFonts.outfit(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    Text(
                      '#${orderId.length > 8 ? orderId.substring(orderId.length - 8) : orderId}',
                      style: GoogleFonts.outfit(
                        fontSize: 11,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFF3E8FF),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  status.toUpperCase(),
                  style: GoogleFonts.outfit(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF7E22CE),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                CurrencyUtils.formatInr(amount),
                style: GoogleFonts.outfit(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF059669),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
