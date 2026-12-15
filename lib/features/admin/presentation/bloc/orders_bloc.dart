import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:kd_pannel/core/network/websocket_service.dart';
import 'package:kd_pannel/core/repositories/order_repository.dart';
import '../../data/models/order_model.dart';
import 'package:kd_pannel/features/admin/presentation/bloc/orders_event.dart';
import 'package:kd_pannel/features/admin/presentation/bloc/orders_state.dart';

class OrdersBloc extends Bloc<OrdersEvent, OrdersState> {
  StreamSubscription? _wsSubscription;
  Timer? _wsDebounce;
  final OrderRepository _orderRepo = OrderRepository();

  OrdersBloc() : super(const OrdersState()) {
    on<FetchOrdersEvent>(_onFetchOrders);
    on<UpdateOrdersFilterEvent>(_onUpdateOrdersFilter);
    on<ClearOrdersMessageEvent>(_onClearOrdersMessage);
    on<ResetOrdersEvent>(_onResetOrders);
    on<UpdateSingleOrderEvent>(_onUpdateSingleOrder);

    _wsSubscription = WebSocketService().ordersUpdates.listen((_) {
      if (isClosed) return;
      _wsDebounce?.cancel();
      _wsDebounce = Timer(const Duration(seconds: 2), () {
        if (!isClosed) {
          add(const FetchOrdersEvent(forceRefresh: true));
        }
      });
    });
  }

  @override
  Future<void> close() {
    _wsDebounce?.cancel();
    _wsSubscription?.cancel();
    return super.close();
  }

  void _onResetOrders(ResetOrdersEvent event, Emitter<OrdersState> emit) {
    _wsDebounce?.cancel();
    emit(const OrdersState());
  }

  Future<void> _onFetchOrders(
    FetchOrdersEvent event,
    Emitter<OrdersState> emit,
  ) async {
    if (state.status == OrdersStatus.loading && !event.showLoading) return;

    final hasExistingOrders = state.orders.isNotEmpty;
    if (!hasExistingOrders || !event.forceRefresh) {
      emit(state.copyWith(
        status: OrdersStatus.loading,
        isFilterLoading: true,
        errorMessage: null,
      ));
    } else if (event.showLoading) {
      emit(state.copyWith(isFilterLoading: true, errorMessage: null));
    }
    try {
      String queryParams = '';
      if (state.selectedRange != null && state.selectedRange!.startDate != null) {
        final s = state.selectedRange!.startDate!;
        final e = state.selectedRange!.endDate ?? s;
        final start = DateTime(s.year, s.month, s.day, 0, 0, 0).toUtc().toIso8601String();
        final end = DateTime(e.year, e.month, e.day, 23, 59, 59, 999).toUtc().toIso8601String();
        queryParams = '?startDate=$start&endDate=$end';
      } else if (state.selectedTimeframe != 'All Time') {
        final now = DateTime.now();
        DateTime? startDate;
        DateTime? endDate;
        switch (state.selectedTimeframe) {
          case 'Today':
            startDate = DateTime(now.year, now.month, now.day, 0, 0, 0);
            endDate = DateTime(now.year, now.month, now.day, 23, 59, 59, 999);
            break;
          case 'Yesterday':
            startDate = DateTime(now.year, now.month, now.day - 1, 0, 0, 0);
            endDate = DateTime(now.year, now.month, now.day - 1, 23, 59, 59, 999);
            break;
          case 'Last 1 Week':
            startDate = now.subtract(const Duration(days: 7));
            break;
          case 'Last 1 Month':
            startDate = DateTime(now.year, now.month - 1, now.day);
            break;
          case 'Last 3 Months':
            startDate = DateTime(now.year, now.month - 3, now.day);
            break;
        }
        if (startDate != null) {
          queryParams = '?startDate=${startDate.toUtc().toIso8601String()}';
          if (endDate != null) {
            queryParams += '&endDate=${endDate.toUtc().toIso8601String()}';
          }
        }
      }

      final rawOrders = await _orderRepo.fetchAdminOrders(queryParams);
      final List<OrderModel> parsedOrders = [];
      for (final o in rawOrders) {
        try {
          parsedOrders.add(OrderModel.fromJson(o));
        } catch (err) {
          // Ignore single malformed order and keep loading the rest
        }
      }
      emit(state.copyWith(
        status: OrdersStatus.success,
        orders: parsedOrders,
        isFilterLoading: false,
      ));
    } catch (e) {
      if (hasExistingOrders) {
        emit(state.copyWith(
          status: OrdersStatus.success,
          isFilterLoading: false,
        ));
      } else {
        emit(state.copyWith(
          status: OrdersStatus.failure,
          isFilterLoading: false,
          errorMessage: 'Connection error: ${e.toString().replaceAll('Exception: ', '')}',
        ));
      }
    }
  }

  void _onUpdateOrdersFilter(
    UpdateOrdersFilterEvent event,
    Emitter<OrdersState> emit,
  ) {
    if (event.resetRange) {
      emit(state.copyWithResetRange(
        searchQuery: event.searchQuery,
        selectedOrderStatus: event.selectedOrderStatus,
        selectedPaymentStatus: event.selectedPaymentStatus,
        selectedPaymentMethod: event.selectedPaymentMethod,
        selectedOrderSource: event.selectedOrderSource,
        selectedAgent: event.selectedAgent,
        selectedTimeframe: event.selectedTimeframe,
        currentPage: event.currentPage,
        pageSize: event.pageSize,
      ));
    } else {
      emit(state.copyWith(
        searchQuery: event.searchQuery,
        selectedOrderStatus: event.selectedOrderStatus,
        selectedPaymentStatus: event.selectedPaymentStatus,
        selectedPaymentMethod: event.selectedPaymentMethod,
        selectedOrderSource: event.selectedOrderSource,
        selectedAgent: event.selectedAgent,
        selectedTimeframe: event.selectedTimeframe,
        selectedRange: event.selectedRange,
        currentPage: event.currentPage,
        pageSize: event.pageSize,
      ));
    }

    // If timeframe or range changed, trigger a fresh fetch with visible loading state
    if (event.selectedTimeframe != null || event.selectedRange != null || event.resetRange) {
      add(const FetchOrdersEvent(forceRefresh: true, showLoading: true));
    }
  }

  void _onClearOrdersMessage(
    ClearOrdersMessageEvent event,
    Emitter<OrdersState> emit,
  ) {
    emit(state.copyWith(errorMessage: null));
  }

  void _onUpdateSingleOrder(
    UpdateSingleOrderEvent event,
    Emitter<OrdersState> emit,
  ) {
    final updatedList = state.orders.map((o) {
      return (o.id == event.updatedOrder.id || o.orderId == event.updatedOrder.orderId)
          ? event.updatedOrder
          : o;
    }).toList();
    emit(state.copyWith(orders: updatedList));
  }
}
