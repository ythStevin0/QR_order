import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/utils/qr_code_matrix.dart';
import '../models/customer_models.dart';
import '../services/customer_api_service.dart';

class CustomerState {
  final int outletId;
  final String orderType; // 'DINE_IN' or 'TAKE_AWAY'
  final String tableNumber;
  final bool hasScannedContext;
  final String? contextError;
  final List<String> availableTables;
  final String customerName;
  final String orderNotes;
  final OutletContextModel? outletContext;
  final List<CustomerMenuItem> menuItems;
  final bool isLoadingMenu;
  final bool isOfflineFallback;
  final String selectedCategory;
  final String searchQuery;
  final Set<int> favoriteIds;
  final int selectedTabIndex;
  final List<CustomerCartItem> cart;
  final CustomerOrderModel? activeOrder;
  final List<CustomerOrderModel> recentOrders;

  const CustomerState({
    this.outletId = 1,
    this.orderType = 'DINE_IN',
    this.tableNumber = '',
    this.hasScannedContext = false,
    this.contextError,
    this.availableTables = const [],
    this.customerName = '',
    this.orderNotes = '',
    this.outletContext,
    this.menuItems = const [],
    this.isLoadingMenu = false,
    this.isOfflineFallback = false,
    this.selectedCategory = 'Semua',
    this.searchQuery = '',
    this.favoriteIds = const {3, 4},
    this.selectedTabIndex = 0,
    this.cart = const [],
    this.activeOrder,
    this.recentOrders = const [],
  });

  CustomerState copyWith({
    int? outletId,
    String? orderType,
    String? tableNumber,
    bool? hasScannedContext,
    String? contextError,
    bool clearContextError = false,
    List<String>? availableTables,
    String? customerName,
    String? orderNotes,
    OutletContextModel? outletContext,
    bool clearOutletContext = false,
    List<CustomerMenuItem>? menuItems,
    bool? isLoadingMenu,
    bool? isOfflineFallback,
    String? selectedCategory,
    String? searchQuery,
    Set<int>? favoriteIds,
    int? selectedTabIndex,
    List<CustomerCartItem>? cart,
    CustomerOrderModel? activeOrder,
    bool clearActiveOrder = false,
    List<CustomerOrderModel>? recentOrders,
  }) {
    return CustomerState(
      outletId: outletId ?? this.outletId,
      orderType: orderType ?? this.orderType,
      tableNumber: tableNumber ?? this.tableNumber,
      hasScannedContext: hasScannedContext ?? this.hasScannedContext,
      contextError:
          clearContextError ? null : (contextError ?? this.contextError),
      availableTables: availableTables ?? this.availableTables,
      customerName: customerName ?? this.customerName,
      orderNotes: orderNotes ?? this.orderNotes,
      outletContext:
          clearOutletContext ? null : (outletContext ?? this.outletContext),
      menuItems: menuItems ?? this.menuItems,
      isLoadingMenu: isLoadingMenu ?? this.isLoadingMenu,
      isOfflineFallback: isOfflineFallback ?? this.isOfflineFallback,
      selectedCategory: selectedCategory ?? this.selectedCategory,
      searchQuery: searchQuery ?? this.searchQuery,
      favoriteIds: favoriteIds ?? this.favoriteIds,
      selectedTabIndex: selectedTabIndex ?? this.selectedTabIndex,
      cart: cart ?? this.cart,
      activeOrder:
          clearActiveOrder ? null : (activeOrder ?? this.activeOrder),
      recentOrders: recentOrders ?? this.recentOrders,
    );
  }

  bool get hasValidContext {
    if (!hasScannedContext || contextError != null) return false;
    if (orderType == 'DINE_IN') return tableNumber.trim().isNotEmpty;
    return orderType == 'TAKE_AWAY';
  }

  List<String> get categories {
    final set = <String>{};
    for (final item in menuItems) {
      if (item.category.trim().isNotEmpty) {
        set.add(item.category);
      }
    }
    return ['Semua', ...set];
  }

  List<CustomerMenuItem> get filteredMenu {
    return menuItems.where((item) {
      final matchCat =
          selectedCategory == 'Semua' || item.category == selectedCategory;
      final q = searchQuery.trim().toLowerCase();
      final matchQuery = q.isEmpty ||
          item.name.toLowerCase().contains(q) ||
          item.description.toLowerCase().contains(q);
      return matchCat && matchQuery;
    }).toList();
  }

  String get contextLabel {
    if (!hasScannedContext) {
      return 'Belum Scan QR Meja';
    }
    if (orderType == 'TAKE_AWAY') {
      return 'Bawa Pulang (Take Away)';
    }
    return 'Makan di Tempat • Meja $tableNumber';
  }

  String get shortBadgeLabel {
    if (!hasScannedContext) return 'QR';
    if (orderType == 'TAKE_AWAY') return 'TA';
    return 'M$tableNumber';
  }

  int get totalCartCount =>
      cart.fold<int>(0, (sum, item) => sum + item.quantity);

  int get subtotal => cart.fold<int>(0, (sum, item) => sum + item.lineTotal);
  int get taxRateBps => outletContext?.taxRate ?? 1000;
  int get serviceRateBps => outletContext?.serviceChargeRate ?? 500;
  int get taxAmount => (subtotal * taxRateBps) ~/ 10000;
  int get serviceAmount => (subtotal * serviceRateBps) ~/ 10000;
  int get taxAndServiceAmount => taxAmount + serviceAmount;
  int get grandTotal => subtotal + taxAndServiceAmount;

  int quantityForMenu(int menuItemId) {
    return cart
        .where((c) => c.menuItem.id == menuItemId)
        .fold<int>(0, (s, c) => s + c.quantity);
  }
}

class CustomerNotifier extends Notifier<CustomerState> {
  Timer? _orderPollingTimer;

  @override
  CustomerState build() {
    ref.onDispose(() {
      _orderPollingTimer?.cancel();
    });

    final initialQr = QrPayloadParser.fromUri(Uri.base);
    Future.microtask(loadInitialData);

    if (initialQr != null) {
      return CustomerState(
        outletId: initialQr.outletId,
        orderType: initialQr.orderType,
        tableNumber: initialQr.tableNumber,
        hasScannedContext: true,
        isLoadingMenu: true,
      );
    }

    return const CustomerState(
      hasScannedContext: false,
      tableNumber: '',
      isLoadingMenu: true,
    );
  }

  CustomerApiService get api => ref.read(customerApiServiceProvider);

  Future<void> loadCatalog() => loadInitialData();

  Future<void> loadInitialData() async {
    state = state.copyWith(isLoadingMenu: true, clearContextError: true);
    final result = await api.fetchCatalog(
      outletId: state.outletId,
      orderType: state.hasScannedContext ? state.orderType : 'TAKE_AWAY',
      tableNumber: state.hasScannedContext ? state.tableNumber : '',
    );

    if (state.hasScannedContext && result.invalidContextError != null) {
      state = state.copyWith(
        clearOutletContext: true,
        menuItems: const [],
        availableTables: result.availableTables,
        isLoadingMenu: false,
        isOfflineFallback: result.isOfflineFallback,
        contextError: result.invalidContextError,
      );
      return;
    }

    state = state.copyWith(
      outletContext: result.context,
      menuItems: result.menu,
      availableTables: result.availableTables,
      isLoadingMenu: false,
      isOfflineFallback: result.isOfflineFallback,
      clearContextError: true,
    );
  }

  /// Parses & validates a scanned QR code (URL or barcode string) against backend.
  Future<bool> applyScannedQr(String rawPayload) async {
    final parsed = QrPayloadParser.parseRaw(
      rawPayload,
      defaultOutletId: state.outletId,
    );
    if (parsed == null) {
      state = state.copyWith(
        contextError:
            'Format kode QR tidak dikenali. Silakan pindai QR resmi yang tertera di meja atau konter.',
      );
      return false;
    }

    state = state.copyWith(
      outletId: parsed.outletId,
      orderType: parsed.orderType,
      tableNumber: parsed.tableNumber,
      hasScannedContext: true,
      isLoadingMenu: true,
      clearContextError: true,
    );

    final result = await api.fetchCatalog(
      outletId: parsed.outletId,
      orderType: parsed.orderType,
      tableNumber: parsed.tableNumber,
    );

    if (result.invalidContextError != null) {
      state = state.copyWith(
        hasScannedContext: false,
        tableNumber: '',
        availableTables: result.availableTables,
        isLoadingMenu: false,
        isOfflineFallback: result.isOfflineFallback,
        contextError: result.invalidContextError,
      );
      return false;
    }

    state = state.copyWith(
      outletContext: result.context,
      menuItems: result.menu,
      availableTables: result.availableTables,
      isLoadingMenu: false,
      isOfflineFallback: result.isOfflineFallback,
      clearContextError: true,
    );
    return true;
  }

  void clearContextError() {
    if (state.contextError != null) {
      state = state.copyWith(clearContextError: true);
    }
  }

  void clearOrderContext() {
    state = state.copyWith(
      hasScannedContext: false,
      tableNumber: '',
      clearContextError: true,
    );
  }

  void setTab(int index) {
    state = state.copyWith(selectedTabIndex: index);
  }

  void setSelectedCategory(String category) {
    state = state.copyWith(selectedCategory: category);
  }

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  void toggleFavorite(int menuItemId) {
    final next = Set<int>.from(state.favoriteIds);
    if (next.contains(menuItemId)) {
      next.remove(menuItemId);
    } else {
      next.add(menuItemId);
    }
    state = state.copyWith(favoriteIds: next);
  }

  Future<bool> setOrderContext({
    required String orderType,
    String? tableNumber,
    int? outletId,
  }) async {
    final targetOutlet = outletId ?? state.outletId;
    if (orderType == 'TAKE_AWAY') {
      return applyScannedQr('TAKEAWAY:$targetOutlet');
    }
    final cleanTable = QrPayloadParser.normalizeTableCode(tableNumber ?? '');
    if (cleanTable.isEmpty) {
      clearOrderContext();
      return false;
    }
    return applyScannedQr('MEJA:$targetOutlet:$cleanTable');
  }

  void setCustomerName(String name) {
    state = state.copyWith(customerName: name);
  }

  void setOrderNotes(String notes) {
    state = state.copyWith(orderNotes: notes);
  }

  void addToCart({
    required CustomerMenuItem item,
    int quantity = 1,
    String notes = '',
  }) {
    final cleanNotes = notes.trim();
    final key = '${item.id}::$cleanNotes';
    final updated = List<CustomerCartItem>.from(state.cart);
    final idx = updated.indexWhere((c) => c.compositeKey == key);
    if (idx >= 0) {
      updated[idx] = updated[idx].copyWith(
        quantity: updated[idx].quantity + quantity,
      );
    } else {
      updated.add(
        CustomerCartItem(
          menuItem: item,
          quantity: quantity,
          notes: cleanNotes,
        ),
      );
    }
    state = state.copyWith(cart: updated);
  }

  void updateCartQty(String compositeKey, int delta) {
    final updated = <CustomerCartItem>[];
    for (final item in state.cart) {
      if (item.compositeKey == compositeKey) {
        final nextQty = item.quantity + delta;
        if (nextQty > 0) {
          updated.add(item.copyWith(quantity: nextQty));
        }
      } else {
        updated.add(item);
      }
    }
    state = state.copyWith(cart: updated);
  }

  void quickAdjustMenuQty(CustomerMenuItem menuItem, int delta) {
    final matchingIdx =
        state.cart.lastIndexWhere((c) => c.menuItem.id == menuItem.id);
    if (matchingIdx < 0 && delta > 0) {
      addToCart(item: menuItem, quantity: delta);
      return;
    }
    if (matchingIdx >= 0) {
      updateCartQty(state.cart[matchingIdx].compositeKey, delta);
    }
  }

  void removeFromCart(String compositeKey) {
    state = state.copyWith(
      cart: state.cart.where((c) => c.compositeKey != compositeKey).toList(),
    );
  }

  void clearCart() {
    state = state.copyWith(cart: const [], orderNotes: '');
  }

  Future<CustomerOrderModel> submitOrder({required String customerName}) async {
    state = state.copyWith(customerName: customerName);
    return api.createOrder(
      outletId: state.outletId,
      orderType: state.orderType,
      tableNumber: state.orderType == 'DINE_IN' ? state.tableNumber : null,
      customerName: customerName,
      notes: state.orderNotes,
      items: state.cart,
    );
  }

  Future<CustomerPaymentModel> createQrisPayment(String orderId) {
    return api.createQrisPayment(orderId);
  }

  Future<CustomerOrderModel> completeQrisSandbox(
    String orderId,
    String reference,
  ) async {
    await api.simulateQrisWebhook(reference);
    final updated = await api.getOrderById(orderId);
    registerConfirmedOrder(updated);
    return updated;
  }

  Future<CustomerOrderModel> completeCashPayment(
    String orderId,
    int tenderedAmount,
  ) async {
    await api.payWithCash(orderId, tenderedAmount);
    final updated = await api.getOrderById(orderId);
    registerConfirmedOrder(updated);
    return updated;
  }

  Future<CustomerOrderModel> completeEdcPayment(String orderId) async {
    await api.payWithEdc(orderId);
    final updated = await api.getOrderById(orderId);
    registerConfirmedOrder(updated);
    return updated;
  }

  void registerConfirmedOrder(CustomerOrderModel order) {
    final history = [
      order,
      ...state.recentOrders.where((o) => o.id != order.id),
    ];
    state = state.copyWith(
      activeOrder: order,
      recentOrders: history,
      cart: const [],
      orderNotes: '',
    );
    _startActiveOrderPolling();
  }

  void _startActiveOrderPolling() {
    _orderPollingTimer?.cancel();
    _orderPollingTimer = Timer.periodic(const Duration(seconds: 3), (_) async {
      await refreshActiveOrder();
    });
  }

  Future<void> refreshActiveOrder() async {
    final current = state.activeOrder;
    if (current == null || current.id.isEmpty) return;
    try {
      final latest = await api.getOrderById(current.id);
      final updatedHistory = state.recentOrders
          .map((o) => o.id == latest.id ? latest : o)
          .toList();
      state = state.copyWith(
        activeOrder: latest,
        recentOrders: updatedHistory,
      );
      if (latest.isTerminal) {
        _orderPollingTimer?.cancel();
      }
    } catch (_) {
      // Keep last known status silently
    }
  }
}

final customerApiServiceProvider =
    Provider<CustomerApiService>((ref) => CustomerApiService());

final customerProvider =
    NotifierProvider<CustomerNotifier, CustomerState>(CustomerNotifier.new);
