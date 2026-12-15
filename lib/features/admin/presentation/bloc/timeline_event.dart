import 'package:equatable/equatable.dart';

abstract class TimelineEvent extends Equatable {
  const TimelineEvent();

  @override
  List<Object?> get props => [];
}

class FetchTimelineEvent extends TimelineEvent {
  final String? phone;
  final String? userId;

  const FetchTimelineEvent({this.phone, this.userId});

  @override
  List<Object?> get props => [phone, userId];
}

class RefreshTimelineEvent extends TimelineEvent {
  const RefreshTimelineEvent();
}

class FilterTimelineTypeEvent extends TimelineEvent {
  final String selectedType;

  const FilterTimelineTypeEvent(this.selectedType);

  @override
  List<Object?> get props => [selectedType];
}

class SearchTimelineEvent extends TimelineEvent {
  final String query;

  const SearchTimelineEvent(this.query);

  @override
  List<Object?> get props => [query];
}
