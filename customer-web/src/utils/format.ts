export function formatRupiah(amount: number): string {
  return new Intl.NumberFormat('id-ID', {
    style: 'currency',
    currency: 'IDR',
    maximumFractionDigits: 0,
  }).format(amount);
}

export function randomSecret(): string {
  const bytes = crypto.getRandomValues(new Uint8Array(32));
  return Array.from(bytes, b => b.toString(16).padStart(2, '0')).join('');
}

export interface StoredOrderSession {
  orderId: string;
  outletId: number;
  orderType: 'DINE_IN' | 'TAKE_AWAY';
  tableNumber?: string | null;
  customerName?: string | null;
  createdAt: number;
}

const STORAGE_KEY = 'qr_order_active_session';

export function saveActiveOrder(session: StoredOrderSession): void {
  try {
    sessionStorage.setItem(STORAGE_KEY, JSON.stringify(session));
  } catch (err) {
    console.warn('Failed to save order session to sessionStorage', err);
  }
}

export function getActiveOrder(): StoredOrderSession | null {
  try {
    const raw = sessionStorage.getItem(STORAGE_KEY);
    if (!raw) return null;
    const session = JSON.parse(raw) as StoredOrderSession;
    // Expire session after 24 hours
    if (Date.now() - session.createdAt > 24 * 60 * 60 * 1000) {
      clearActiveOrder();
      return null;
    }
    return session;
  } catch {
    return null;
  }
}

export function clearActiveOrder(): void {
  try {
    sessionStorage.removeItem('qr_order_access');
    sessionStorage.removeItem(STORAGE_KEY);
  } catch (err) {
    console.warn('Failed to clear order session', err);
  }
}
