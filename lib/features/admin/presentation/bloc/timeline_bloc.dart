import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:kd_pannel/features/admin/data/repositories/timeline_repository.dart';
import 'package:kd_pannel/features/admin/presentation/bloc/timeline_event.dart';
import 'package:kd_pannel/features/admin/presentation/bloc/timeline_state.dart';

class TimelineBloc extends Bloc<TimelineEvent, TimelineState> {
  final TimelineRepository _repository;
  String? _lastPhone;
  String? _lastUserId;

  TimelineBloc({TimelineRepository? repository})
      : _repository = repository ?? TimelineRepository(),
        super(const TimelineInitial()) {
    on<FetchTimelineEvent>(_onFetch);
    on<RefreshTimelineEvent>(_onRefresh);
    on<FilterTimelineTypeEvent>(_onFilterType);
    on<SearchTimelineEvent>(_onSearch);
  }

  Future<void> _onFetch(
    FetchTimelineEvent event,
    Emitter<TimelineState> emit,
  ) async {
    _lastPhone = event.phone;
    _lastUserId = event.userId;
    emit(const TimelineLoading());
    try {
      final data = await _repository.fetchTimeline(
        phone: event.phone,
        userId: event.userId,
      );
      emit(TimelineLoaded(data: data));
    } catch (e) {
      emit(TimelineError(e.toString().replaceFirst('Exception: ', '')));
    }
  }

  Future<void> _onRefresh(
    RefreshTimelineEvent event,
    Emitter<TimelineState> emit,
  ) async {
    final current = state;
    if (current is TimelineLoaded) {
      emit(current.copyWith(isRefreshing: true));
      try {
        final data = await _repository.fetchTimeline(
          phone: _lastPhone,
          userId: _lastUserId,
        );
        emit(current.copyWith(data: data, isRefreshing: false));
      } catch (e) {
        emit(TimelineError(e.toString().replaceFirst('Exception: ', '')));
      }
    } else {
      add(FetchTimelineEvent(phone: _lastPhone, userId: _lastUserId));
    }
  }

  void _onFilterType(
    FilterTimelineTypeEvent event,
    Emitter<TimelineState> emit,
  ) {
    final current = state;
    if (current is TimelineLoaded) {
      emit(current.copyWith(selectedType: event.selectedType));
    }
  }

  void _onSearch(
    SearchTimelineEvent event,
    Emitter<TimelineState> emit,
  ) {
    final current = state;
    if (current is TimelineLoaded) {
      emit(current.copyWith(searchQuery: event.query));
    }
  }
}
