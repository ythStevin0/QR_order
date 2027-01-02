import { useState, useEffect, useMemo } from 'react';
import {
  Utensils,
  Search,
  AlertCircle,
  RefreshCw,
} from 'lucide-react';
import type {
  MenuItem,
  TableContext,
  CartItem,
  OrderType,
  OrderResponse,
  OrderQuote,
  Promotion,
  PaymentResponse,
} from './types/api';
import { api } from './api/client';
import { saveActiveOrder, getActiveOrder, clearActiveOrder, formatRupiah } from './utils/format';
import { Header } from './components/Header';
import { CategoryNav } from './components/CategoryNav';
import { MenuItemCard } from './components/MenuItemCard';
import { ItemCustomizeModal } from './components/ItemCustomizeModal';
import { FloatingCartBar } from './components/FloatingCartBar';
import { CartDrawer } from './components/CartDrawer';
import { PaymentModal } from './components/PaymentModal';
import { OrderStatusModal } from './components/OrderStatusModal';

function parseInitialQrRoute(): {
  outletId: number;
  orderType: OrderType;
  tableNumber: string;
} {
  const pathname = window.location.pathname;
  const search = new URLSearchParams(window.location.search);
  const hash = window.location.hash;
  const pathOrHash = hash ? hash.replace('#', '') : pathname;

  const dineInMatch = pathOrHash.match(/\/o\/(\d+)\/meja\/([^/?#]+)/i);
  if (dineInMatch) {
    return {
      outletId: Number(dineInMatch[1]),
      orderType: 'DINE_IN',
      tableNumber: decodeURIComponent(dineInMatch[2]),
    };
  }

  const takeawayMatch = pathOrHash.match(/\/o\/(\d+)\/takeaway/i);
  if (takeawayMatch) {
    return {
      outletId: Number(takeawayMatch[1]),
      orderType: 'TAKE_AWAY',
      tableNumber: '',
    };
  }

  const outletParam = Number(search.get('outlet') || '1') || 1;
  const typeParam = (search.get('type') || '').toLowerCase();
  const tableParam = (search.get('table') || search.get('meja') || '').trim();

  if (typeParam === 'takeaway' || typeParam === 'take_away') {
    return { outletId: outletParam, orderType: 'TAKE_AWAY', tableNumber: '' };
  }
  if (tableParam) {
    const normalized =
      /^[1-9]$/.test(tableParam) ? tableParam.padStart(2, '0') : tableParam;
    return { outletId: outletParam, orderType: 'DINE_IN', tableNumber: normalized };
  }

  return { outletId: outletParam, orderType: 'DINE_IN', tableNumber: '' };
}

export function App() {
  const initialRoute = useMemo(() => parseInitialQrRoute(), []);
  // 1. Route / Context Parsing (no hardcoded Meja 12)
  const [outletId, setOutletId] = useState<number>(initialRoute.outletId);
  const [orderType, setOrderType] = useState<OrderType>(initialRoute.orderType);
  const [tableNumber, setTableNumber] = useState<string>(initialRoute.tableNumber);
  const [tableHash, setTableHash] = useState(window.location.hash);

  // 2. Data State
  const [context, setContext] = useState<TableContext | null>(null);
  const [menu, setMenu] = useState<MenuItem[]>([]);
  const [offers, setOffers] = useState<Promotion[]>([]);
  const [isLoading, setIsLoading] = useState<boolean>(true);
  const [error, setError] = useState<string | null>(null);

  // 3. Filter & Search
  const [selectedCategory, setSelectedCategory] = useState<string>('Semua');
  const [searchQuery, setSearchQuery] = useState<string>('');

  // 4. Cart State
  const [cart, setCart] = useState<CartItem[]>([]);

  // 5. Active Order & Modals
  const [activeOrder, setActiveOrder] = useState<OrderResponse | null>(null);
  const [activePayment, setActivePayment] = useState<PaymentResponse | null>(null);

  const [customizingItem, setCustomizingItem] = useState<MenuItem | null>(null);
  const [isCartOpen, setIsCartOpen] = useState<boolean>(false);
  const [isPaymentOpen, setIsPaymentOpen] = useState<boolean>(false);
  const [isStatusOpen, setIsStatusOpen] = useState<boolean>(false);
  const [isSubmitting, setIsSubmitting] = useState<boolean>(false);
  const [submitError, setSubmitError] = useState<string | null>(null);

  // Keep URL listener for hash navigation changes
  useEffect(() => {
    const onPopOrHash = () => {
      const next = parseInitialQrRoute();
      setOutletId(next.outletId);
      setOrderType(next.orderType);
      setTableNumber(next.tableNumber);
      setTableHash(window.location.hash);
    };
    window.addEventListener('hashchange', onPopOrHash);
    window.addEventListener('popstate', onPopOrHash);
    return () => {
      window.removeEventListener('hashchange', onPopOrHash);
      window.removeEventListener('popstate', onPopOrHash);
    };
  }, []);

  // Restore Active Order session from sessionStorage if present
  useEffect(() => {
    const stored = getActiveOrder();
    if (stored) {
      api.getOrderById(stored.orderId)
        .then((orderData) => {
          if (orderData.status !== 'COMPLETED' && orderData.status !== 'CANCELLED') {
            setActiveOrder(orderData);
          } else {
            clearActiveOrder();
          }
        })
        .catch((error) => {
          if ([401, 403, 404].includes(error.status)) clearActiveOrder();
        });
    }
  }, []);

  // Fetch Outlet Context & Menu
  const loadData = async () => {
    try {
      setIsLoading(true);
      setError(null);
      setContext(null);
      setMenu([]);

      // 1. Require scanned table QR if Dine-In has no table
      if (orderType === 'DINE_IN' && !tableNumber) {
        setError('Pindai QR resmi di meja Anda atau QR Take Away di kasir.');
        setIsLoading(false);
        return;
      }

      // 2. Fetch context
      let ctx: TableContext;
      if (orderType === 'DINE_IN' && tableNumber) {
        ctx = await api.getTableContext(outletId, tableNumber);
      } else {
        ctx = await api.getOutletContext(outletId);
      }
      if (ctx.outletId !== outletId || (orderType === 'DINE_IN' && (!ctx.tableIsActive || ctx.tableNumber !== tableNumber))) {
        throw new Error('Meja tidak aktif atau tidak sesuai. Pindai ulang QR meja.');
      }
      setContext(ctx);

      // 2. Fetch active menu
      const items = await api.getActiveMenu(outletId);
      setMenu(items.filter(item => item.isAvailable));
    } catch (err: any) {
      console.error('Failed to load menu/context', err);
      setError(err.message || 'Gagal memuat menu outlet');
    } finally {
      setIsLoading(false);
    }
  };

  useEffect(() => {
    loadData();
  }, [outletId, orderType, tableNumber, tableHash]);

  // Categories list & counts
  const categories = useMemo(() => {
    const set = new Set<string>();
    menu.forEach((item) => {
      if (item.category) set.add(item.category);
    });
    return ['Semua', ...Array.from(set)];
  }, [menu]);

  const categoryCounts = useMemo(() => {
    const counts: Record<string, number> = { Semua: menu.length };
    menu.forEach((item) => {
      counts[item.category] = (counts[item.category] || 0) + 1;
    });
    return counts;
  }, [menu]);

  // Filtered menu
  const filteredMenu = useMemo(() => {
    return menu.filter((item) => {
      const matchCategory =
        selectedCategory === 'Semua' || item.category === selectedCategory;
      const matchSearch =
        !searchQuery.trim() ||
        item.name.toLowerCase().includes(searchQuery.toLowerCase()) ||
        item.description?.toLowerCase().includes(searchQuery.toLowerCase());
      return matchCategory && matchSearch;
    });
  }, [menu, selectedCategory, searchQuery]);

  // Cart operations
  const handleAddToCart = (item: MenuItem) => {
    setCustomizingItem(item);
  };

  const handleConfirmCustomize = (item: MenuItem, quantity: number, notes: string) => {
    setCart((prev) => {
      const existingIdx = prev.findIndex(
        (c) => c.menuItem.id === item.id && (c.notes || '') === (notes || '')
      );
      if (existingIdx >= 0) {
        const updated = [...prev];
        updated[existingIdx].quantity += quantity;
        return updated;
      }
      return [...prev, { menuItem: item, quantity, notes: notes || undefined }];
    });
    setCustomizingItem(null);
  };

  const handleUpdateQuantity = (menuItemId: number, delta: number, notes?: string) => {
    setCart((prev) => {
      let targetIdx = -1;
      if (notes !== undefined) {
        targetIdx = prev.findIndex(
          (item) => item.menuItem.id === menuItemId && (item.notes || '') === notes
        );
      } else {
        for (let i = prev.length - 1; i >= 0; i--) {
          if (prev[i].menuItem.id === menuItemId) {
            targetIdx = i;
            break;
          }
        }
      }
      if (targetIdx < 0) return prev;
      return prev
        .map((item, idx) => {
          if (idx === targetIdx) {
            const nextQty = item.quantity + delta;
            return nextQty > 0 ? { ...item, quantity: nextQty } : null;
          }
          return item;
        })
        .filter(Boolean) as CartItem[];
    });
  };

  const handleRemoveItem = (menuItemId: number, notes?: string) => {
    setCart((prev) => {
      if (notes !== undefined) {
        return prev.filter(
          (i) => !(i.menuItem.id === menuItemId && (i.notes || '') === notes)
        );
      }
      return prev.filter((i) => i.menuItem.id !== menuItemId);
    });
  };

  const cartTotalItems = useMemo(
    () => cart.reduce((sum, item) => sum + item.quantity, 0),
    [cart]
  );

  const cartSubtotal = useMemo(
    () => cart.reduce((sum, item) => sum + item.menuItem.price * item.quantity, 0),
    [cart]
  );

  useEffect(() => {
    let current = true;
    if (context?.outletIsOpen) {
      api.promotions(outletId).then(data => { if (current) setOffers(data); })
        .catch(() => { if (current) setOffers([]); });
    }
    return () => { current = false; };
  }, [outletId, context]);

  const handleSubmitOrder = async (customerName: string, notes: string, payWithQris: boolean, quote: OrderQuote) => {
    if (!context?.outletIsOpen || isSubmitting || (payWithQris && !context.qrisEnabled)) return;
    try {
      setIsSubmitting(true);
      setSubmitError(null);

      const orderPayload = {
        expectedPrice: { promotionId: quote.promotionId, total: quote.total },
        outletId,
        orderType,
        tableNumber: orderType === 'DINE_IN' ? tableNumber : null,
        customerName: customerName || null,
        notes: notes || null,
        items: cart.map((c) => ({
          menuItemId: c.menuItem.id,
          quantity: c.quantity,
          notes: c.notes || null,
        })),
      };

      // 1. Create order
      const createdOrder = await api.createOrder(orderPayload);
      setActiveOrder(createdOrder);

      // Save to sessionStorage
      saveActiveOrder({
        orderId: createdOrder.id,
        outletId: createdOrder.outletId,
        orderType: createdOrder.orderType,
        tableNumber: createdOrder.tableNumber,
        customerName: createdOrder.customerName,
        createdAt: Date.now(),
      });

      const payment = payWithQris ? await api.createPayment(createdOrder.id) : null;
      if (payWithQris && (!payment?.qrImageUrl || payment.orderId !== createdOrder.id ||
          payment.amount !== createdOrder.total || payment.status !== 'PENDING')) {
        throw new Error('QRIS belum dapat diverifikasi. Periksa status pesanan sebelum membayar.');
      }
      setActivePayment(payment);
      api.finishCheckout();
      setCart([]);
      setIsCartOpen(false);
      if (payment) setIsPaymentOpen(true);
      else setIsStatusOpen(true);
    } catch (err: any) {
      console.error('Order checkout failed', err);
      setSubmitError(err.message || 'Gagal membuat pesanan');
    } finally {
      setIsSubmitting(false);
    }
  };

  const handlePaymentUpdate = (updatedOrder: OrderResponse) => {
    setActiveOrder(updatedOrder);
    setActivePayment(null);
    setIsPaymentOpen(false);
    setIsStatusOpen(true);
  };

  return (
    <div className="min-h-screen bg-stone-100 flex flex-col justify-between">
      <div className="w-full max-w-md mx-auto bg-stone-50 min-h-screen shadow-2xl flex flex-col pb-28 relative">
        {/* Header */}
        <Header
          context={context}
          orderType={orderType}
          activeOrderId={activeOrder?.id}
          onViewActiveOrder={() => activePayment ? setIsPaymentOpen(true) : setIsStatusOpen(true)}
        />

        {/* Loading Screen */}
        {isLoading && (
          <div className="flex-1 flex flex-col items-center justify-center py-20 px-4 text-center">
            <div className="w-12 h-12 border-3 border-orange-200 border-t-orange-600 rounded-full animate-spin mb-4" />
            <h3 className="font-bold text-stone-800 text-sm">Menyiapkan Menu Outlet...</h3>
            <p className="text-xs text-stone-400 mt-1">Mohon tunggu sebentar</p>
          </div>
        )}

        {/* Error Screen */}
        {!isLoading && error && (
          <div className="flex-1 flex flex-col items-center justify-center py-16 px-6 text-center">
            <div className="w-14 h-14 rounded-2xl bg-red-50 text-red-600 flex items-center justify-center mb-4">
              <AlertCircle className="w-8 h-8" />
            </div>
            <h3 className="font-extrabold text-stone-900 text-base">Tidak Dapat Membuka Menu</h3>
            <p className="text-xs text-stone-500 mt-2 max-w-xs">{error}</p>
            <button
              onClick={loadData}
              className="mt-6 px-5 py-2.5 bg-orange-600 hover:bg-orange-700 text-white font-bold text-xs rounded-xl flex items-center gap-2 shadow-md shadow-orange-600/30 cursor-pointer active:scale-95 transition"
            >
              <RefreshCw className="w-4 h-4" />
              <span>Coba Lagi</span>
            </button>
          </div>
        )}

        {/* Main Content */}
        {!isLoading && !error && (
          <>
            {/* Search Input */}
            <div className="px-4 pt-3 pb-1">
              <div className="relative">
                <Search className="w-4 h-4 text-stone-400 absolute left-3.5 top-1/2 -translate-y-1/2" />
                <input
                  type="text"
                  value={searchQuery}
                  onChange={(e) => setSearchQuery(e.target.value)}
                  placeholder="Cari makanan atau minuman..."
                  className="w-full pl-9 pr-4 py-2.5 bg-white border border-stone-200/90 rounded-2xl text-xs placeholder:text-stone-400 focus:outline-hidden focus:border-orange-500 focus:ring-2 focus:ring-orange-500/20 shadow-2xs"
                />
                {searchQuery && (
                  <button
                    onClick={() => setSearchQuery('')}
                    className="text-xs text-stone-400 hover:text-stone-600 absolute right-3 top-1/2 -translate-y-1/2 font-bold px-1"
                  >
                    ×
                  </button>
                )}
              </div>
            </div>

            {offers.length > 0 && (
              <details className="mx-4 mt-2 rounded-xl bg-orange-50 text-orange-950 text-sm">
                <summary className="p-3 cursor-pointer font-bold">
                  {offers.length === 1 ? offers[0].name + ' · ' + offers[0].percentOff + '%' : offers.length + ' promo tersedia'}
                </summary>
                <p className="px-3 pb-2">Diskon terbaik otomatis di keranjang selama kuota tersedia.</p>
                {offers.map((offer, i) => (
                  <div key={i} className="border-t border-orange-200 p-3">
                    <strong>{offer.name} · {offer.percentOff}% hingga {formatRupiah(offer.discountCap)}</strong>
                    <p>{offer.menuIds.length ? menu.filter(m => offer.menuIds.includes(m.id)).map(m => m.name).join(', ') : 'Semua menu'}</p>
                    <p>Min. {formatRupiah(offer.minimum)} untuk menu promo. Berlaku sampai {new Date(offer.endsAt).toLocaleString('id-ID')}.</p>
                  </div>
                ))}
              </details>
            )}
            {/* Category Navigation */}
            <CategoryNav
              categories={categories}
              selectedCategory={selectedCategory}
              onSelectCategory={setSelectedCategory}
              categoryCounts={categoryCounts}
            />

            {/* Menu List */}
            <main className="px-4 py-3 flex-1">
              {filteredMenu.length === 0 ? (
                <div className="text-center py-16 text-stone-400">
                  <Utensils className="w-10 h-10 mx-auto opacity-30 stroke-1 mb-2" />
                  <p className="text-sm font-semibold text-stone-600">Menu tidak ditemukan</p>
                  <p className="text-xs mt-1">Coba kata kunci atau kategori lainnya</p>
                </div>
              ) : (
                <div className="space-y-3">
                  {filteredMenu.map((item) => {
                    const cartQty = cart
                      .filter((c) => c.menuItem.id === item.id)
                      .reduce((sum, c) => sum + c.quantity, 0);

                    return (
                      <MenuItemCard
                        key={item.id}
                        item={item}
                        cartQuantity={cartQty}
                        onAddToCart={handleAddToCart}
                        onUpdateQuantity={(it, delta) => handleUpdateQuantity(it.id, delta)}
                      />
                    );
                  })}
                </div>
              )}
            </main>

          </>
        )}

        {/* Floating Bottom Cart Bar */}
        <FloatingCartBar
          totalItems={cartTotalItems}
          subtotal={cartSubtotal}
          onOpenCart={() => setIsCartOpen(true)}
        />

        {/* Modals */}
        <ItemCustomizeModal
          item={customizingItem}
          onClose={() => setCustomizingItem(null)}
          onConfirm={handleConfirmCustomize}
        />

        <CartDrawer
          isOpen={isCartOpen}
          onClose={() => setIsCartOpen(false)}
          cart={cart}
          context={context}
          orderType={orderType}
          onUpdateQuantity={handleUpdateQuantity}
          onRemoveItem={handleRemoveItem}
          onSubmitOrder={handleSubmitOrder}
          isSubmitting={isSubmitting}
          submitError={submitError}
        />

        <PaymentModal
          isOpen={isPaymentOpen}
          onClose={() => setIsPaymentOpen(false)}
          order={activeOrder}
          payment={activePayment}
          onStatusChange={handlePaymentUpdate}
        />

        <OrderStatusModal
          isOpen={isStatusOpen}
          onClose={() => setIsStatusOpen(false)}
          order={activeOrder}
          onNewOrder={() => {
            setIsStatusOpen(false);
            clearActiveOrder();
            setActiveOrder(null);
            setActivePayment(null);
          }}
        />
      </div>
    </div>
  );
}
