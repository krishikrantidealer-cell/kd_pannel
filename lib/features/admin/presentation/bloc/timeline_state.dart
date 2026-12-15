import 'package:equatable/equatable.dart';
import 'package:kd_pannel/features/admin/domain/models/customer_timeline_model.dart';

abstract class TimelineState extends Equatable {
  const TimelineState();

  @override
  List<Object?> get props => [];
}

class TimelineInitial extends TimelineState {
  const TimelineInitial();
}

class TimelineLoading extends TimelineState {
  const TimelineLoading();
}

class TimelineLoaded extends TimelineState {
  final CustomerTimelineData data;
  final String selectedType;
  final String searchQuery;
  final bool isRefreshing;

  const TimelineLoaded({
    required this.data,
    this.selectedType = 'all',
    this.searchQuery = '',
    this.isRefreshing = false,
  });

  List<TimelineItem> get filteredItems {
    return data.items.where((item) {
      final matchesType =
          selectedType == 'all' || item.type == selectedType;
      final matchesSearch = item.matchesQuery(searchQuery);
      return matchesType && matchesSearch;
    }).toList();
  }

  TimelineLoaded copyWith({
    CustomerTimelineData? data,
    String? selectedType,
    String? searchQuery,
    bool? isRefreshing,
  }) {
    return TimelineLoaded(
      data: data ?? this.data,
      selectedType: selectedType ?? this.selectedType,
      searchQuery: searchQuery ?? this.searchQuery,
      isRefreshing: isRefreshing ?? this.isRefreshing,
    );
  }

  @override
  List<Object?> get props => [data, selectedType, searchQuery, isRefreshing];
}

class TimelineError extends TimelineState {
  final String message;

  const TimelineError(this.message);

  @override
  List<Object?> get props => [message];
}
