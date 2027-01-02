class CustomerMenuItem {
  final int id;
  final String name;
  final String category;
  final String description;
  final int price;
  final String? imageUrl;
  final bool isAvailable;

  const CustomerMenuItem({
    required this.id,
    required this.name,
    required this.category,
    required this.description,
    required this.price,
    this.imageUrl,
    this.isAvailable = true,
  });

  factory CustomerMenuItem.fromJson(Map<String, dynamic> json) {
    return CustomerMenuItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name'] as String? ?? 'Menu',
      category: json['category'] as String? ?? 'Makanan',
      description: json['description'] as String? ?? '',
      price: (json['price'] as num?)?.toInt() ?? 0,
      imageUrl: json['imageUrl'] as String?,
      isAvailable: json['isAvailable'] as bool? ?? true,
    );
  }
}

class OutletContextModel {
  final int outletId;
  final String outletName;
  final bool outletIsOpen;
  final int taxRate; // basis points (1000 = 10%)
  final int serviceChargeRate; // basis points (500 = 5%)
  final String? tableNumber;
  final bool tableIsActive;
  final bool qrisEnabled;

  const OutletContextModel({
    required this.outletId,
    required this.outletName,
    required this.outletIsOpen,
    required this.taxRate,
    required this.serviceChargeRate,
    this.tableNumber,
    this.tableIsActive = false,
    this.qrisEnabled = false,
  });

  factory OutletContextModel.fromJson(Map<String, dynamic> json) {
    return OutletContextModel(
      outletId: (json['outletId'] as num).toInt(),
      outletName: json['outletName'] as String,
      outletIsOpen: json['outletIsOpen'] == true,
      taxRate: (json['taxRate'] as num).toInt(),
      serviceChargeRate: (json['serviceChargeRate'] as num).toInt(),
      tableNumber: json['tableNumber'] as String?,
      tableIsActive: json['tableIsActive'] == true,
      qrisEnabled: json['qrisEnabled'] == true,
    );
  }
}

class CustomerCartItem {
  final CustomerMenuItem menuItem;
  final int quantity;
  final String notes;

  const CustomerCartItem({
    required this.menuItem,
    required this.quantity,
    this.notes = '',
  });

  String get compositeKey => '${menuItem.id}::${notes.trim()}';
  int get lineTotal => menuItem.price * quantity;

  CustomerCartItem copyWith({
    int? quantity,
    String? notes,
  }) {
    return CustomerCartItem(
      menuItem: menuItem,
      quantity: quantity ?? this.quantity,
      notes: notes ?? this.notes,
    );
  }
}

class CustomerOrderLine {
  final int id;
  final int menuItemId;
  final String itemName;
  final int unitPrice;
  final int quantity;
  final int subtotal;
  final String? notes;

  const CustomerOrderLine({
    required this.id,
    required this.menuItemId,
    required this.itemName,
    required this.unitPrice,
    required this.quantity,
    required this.subtotal,
    this.notes,
  });

  factory CustomerOrderLine.fromJson(Map<String, dynamic> json) {
    return CustomerOrderLine(
      id: (json['id'] as num?)?.toInt() ?? 0,
      menuItemId: (json['menuItemId'] as num?)?.toInt() ?? 0,
      itemName: json['itemName'] as String? ?? 'Menu',
      unitPrice: (json['unitPrice'] as num?)?.toInt() ??
          (json['price'] as num?)?.toInt() ??
          0,
      quantity: (json['quantity'] as num?)?.toInt() ?? 1,
      subtotal: (json['subtotal'] as num?)?.toInt() ?? 0,
      notes: json['notes'] as String?,
    );
  }
}

class OrderQuote {
  final int subtotal, discount, tax, service, total;
  final int? promotionId;
  final String? promotionName;

  OrderQuote.fromJson(Map<String, dynamic> value)
      : subtotal = value['subtotal'] as int,
        discount = value['discountAmount'] as int,
        tax = value['taxAmount'] as int,
        service = value['serviceCharge'] as int,
        total = value['total'] as int,
        promotionId = value['promotionId'] as int?,
        promotionName = value['promotionName'] as String?;
}

class CustomerOrderModel {
  final String id;
  final int outletId;
  final String orderType;
  final String? tableNumber;
  final int? queueNumber;
  final String? customerName;
  final int subtotal;
  final int discountAmount;
  final String? promotionName;
  final int taxAmount;
  final int serviceCharge;
  final int total;
  final String status;
  final String? notes;
  final int version;
  final DateTime createdAt;
  final List<CustomerOrderLine> items;

  const CustomerOrderModel({
    required this.id,
    required this.outletId,
    required this.orderType,
    this.tableNumber,
    this.queueNumber,
    this.customerName,
    required this.subtotal,
    this.discountAmount = 0,
    this.promotionName,
    required this.taxAmount,
    required this.serviceCharge,
    required this.total,
    required this.status,
    this.notes,
    required this.version,
    required this.createdAt,
    required this.items,
  });

  factory CustomerOrderModel.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'] as List<dynamic>? ?? [];
    final rawStatus = json['status'] as String?;
    final normalizedStatus = rawStatus == 'READY_FOR_PICKUP'
        ? 'READY'
        : (rawStatus ?? 'PENDING_PAYMENT');

    return CustomerOrderModel(
      id: json['id'] as String? ?? '',
      outletId: (json['outletId'] as num?)?.toInt() ?? 1,
      orderType: json['orderType'] as String? ?? 'DINE_IN',
      tableNumber: json['tableNumber'] as String?,
      queueNumber: (json['queueNumber'] as num?)?.toInt(),
      customerName: json['customerName'] as String?,
      promotionName: json['promotionName'] as String?,
      discountAmount: json['discountAmount'] as int? ?? 0,
      subtotal: (json['subtotal'] as num?)?.toInt() ?? 0,
      taxAmount: (json['taxAmount'] as num?)?.toInt() ?? 0,
      serviceCharge: (json['serviceCharge'] as num?)?.toInt() ?? 0,
      total: (json['total'] as num?)?.toInt() ?? 0,
      status: normalizedStatus,
      notes: json['notes'] as String?,
      version: (json['version'] as num?)?.toInt() ?? 1,
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'] as String)?.toLocal() ??
              DateTime.now()
          : DateTime.now(),
      items: rawItems
          .map((e) => CustomerOrderLine.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  bool get isDineIn => orderType == 'DINE_IN';
  bool get isTakeAway => orderType == 'TAKE_AWAY';
  bool get isTerminal => status == 'COMPLETED' || status == 'CANCELLED';

  String get statusLabel {
    switch (status) {
      case 'PENDING_PAYMENT':
        return 'Menunggu Pembayaran';
      case 'PAID':
        return 'Lunas • Masuk Antrean Dapur';
      case 'PREPARING':
        return 'Sedang Dimasak';
      case 'READY':
        return isTakeAway ? 'Siap Diambil di Konter' : 'Siap Diantar ke Meja';
      case 'COMPLETED':
        return 'Selesai';
      case 'CANCELLED':
        return 'Dibatalkan';
      default:
        return status;
    }
  }
}

class CustomerPaymentModel {
  final int id;
  final String orderId;
  final String provider;
  final String reference;
  final String status;
  final int amount;
  final String? qrImageUrl;
  final DateTime? expiresAt;

  const CustomerPaymentModel({
    required this.id,
    required this.orderId,
    required this.provider,
    required this.reference,
    required this.status,
    required this.amount,
    this.qrImageUrl,
    this.expiresAt,
  });

  factory CustomerPaymentModel.fromJson(Map<String, dynamic> json) {
    return CustomerPaymentModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      orderId: json['orderId']?.toString() ?? '',
      provider: json['provider']?.toString() ?? 'MIDTRANS',
      reference: json['reference'] as String? ?? '',
      status: json['status']?.toString() ?? 'PENDING',
      amount: (json['amount'] as num?)?.toInt() ?? 0,
      qrImageUrl: json['qrImageUrl'] as String?,
      expiresAt: json['expiresAt'] != null
          ? DateTime.tryParse(json['expiresAt'] as String)?.toLocal()
          : null,
    );
  }
}
