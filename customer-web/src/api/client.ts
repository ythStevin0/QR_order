import type {
  MenuItem,
  TableContext,
  CreateOrderRequest,
  OrderQuote,
  Promotion,
  OrderResponse,
  PaymentResponse,
  WebResponse,
} from '../types/api';
import { randomSecret } from '../utils/format';

// Keep visit credentials private to this tab. The printed QR is not an order token.
function visitToken(outlet: number, table: string) {
  const key = 'visit:' + outlet + ':' + table;
  const token = sessionStorage.getItem(key) ?? randomSecret();
  sessionStorage.setItem(key, token);
  return token;
}

let pending: { body: string; key: string; token: string } | undefined;
function guestHeaders(orderId: string) {
  const access = JSON.parse(sessionStorage.getItem('qr_order_access') ?? 'null');
  if (!access || access.id !== orderId) throw new Error('Sesi pesanan tidak tersedia.');
  return { 'X-Order-Token': access.token as string };
}

const BASE_URL = '/api/v1';

export class ApiHttpError extends Error {
  status: number;
  constructor(status: number, message: string) {
    super(message);
    this.name = 'ApiHttpError';
    this.status = status;
  }
}

async function fetchJson<T>(
  url: string,
  options?: RequestInit
): Promise<T> {
  const response = await fetch(url, {
    ...options,
    headers: { 'Content-Type': 'application/json', Accept: 'application/json', ...options?.headers },
  });
  if (!response.ok) {
    const error = await response.json().catch(() => ({}));
    throw new ApiHttpError(response.status, error.detail || error.message || 'HTTP ' + response.status);
  }
  const result: WebResponse<T> = await response.json();
  return result.data;
}

export const api = {
  // 1. Context APIs
  async getOutletContext(outletId: number): Promise<TableContext> {
    return await fetchJson<TableContext>(`${BASE_URL}/outlets/${outletId}`);
  },

  async getTableContext(outletId: number, tableNumber: string): Promise<TableContext> {
    const code = new URLSearchParams(window.location.hash.slice(1)).get('qr');
    if (!code) throw new Error('Pindai QR resmi di meja. Nomor meja saja tidak berlaku.');
    const path = `${BASE_URL}/outlets/${outletId}/tables/${encodeURIComponent(tableNumber)}`;
    const context = await fetchJson<TableContext>(path);
    const token = visitToken(outletId, tableNumber);
    try {
      const visit = await fetchJson<{ orderId?: string }>(path + '/open', {
        method: 'POST',
        headers: { 'X-Table-Code': code, 'X-Order-Token': token },
      });
      if (visit.orderId) sessionStorage.setItem('qr_order_access', JSON.stringify({id: visit.orderId, token}));
    } catch (error) {
      if (error instanceof ApiHttpError && error.status === 403) {
        throw new Error('QR meja tidak berlaku. Pindai QR resmi yang ada di meja.');
      }
      throw error;
    }
    return context;
  },

  // 2. Menu Catalog
  async getActiveMenu(outletId: number): Promise<MenuItem[]> {
    return await fetchJson<MenuItem[]>(`${BASE_URL}/outlets/${outletId}/menu`);
  },

  // 3. Ordering
  promotions(outletId: number) {
    return fetchJson<Promotion[]>(BASE_URL + '/outlets/' + outletId + '/promotions');
  },

  quote(request: CreateOrderRequest, signal: AbortSignal) {
    return fetchJson<OrderQuote>(BASE_URL + '/orders/quote', {
      method: 'POST', body: JSON.stringify(request), signal,
    });
  },

  async createOrder(request: CreateOrderRequest): Promise<OrderResponse> {
    const body = JSON.stringify(request);
    if (pending?.body !== body) {
      const token = request.orderType === 'DINE_IN' && request.tableNumber
        ? visitToken(request.outletId, request.tableNumber) : randomSecret();
      pending = { body, key: randomSecret(), token };
    }
    const { key, token } = pending;
    const order = await fetchJson<OrderResponse>(BASE_URL + '/orders', {
      method: 'POST',
      headers: { 'Idempotency-Key': key, 'X-Order-Token': token },
      body,
    });
    sessionStorage.setItem('qr_order_access', JSON.stringify({ id: order.id, token }));
    return order;
  },

  finishCheckout() {
    pending = undefined;
  },

  async getOrderById(orderId: string): Promise<OrderResponse> {
    return await fetchJson<OrderResponse>(`${BASE_URL}/orders/${orderId}`, { headers: guestHeaders(orderId) });
  },

  // 4. Payment
  async createPayment(orderId: string, provider: 'MIDTRANS' = 'MIDTRANS'): Promise<PaymentResponse> {
    return await fetchJson<PaymentResponse>(`${BASE_URL}/orders/${orderId}/payment`, {
      method: 'POST',
      headers: guestHeaders(orderId),
      body: JSON.stringify({ provider }),
    });
  },

  // 6. SSE Real-time Order Stream
  subscribeOrderStatus(
    orderId: string,
    onStatusUpdate: (order: OrderResponse) => void,
    onError?: (error: Event) => void
  ): () => void {
    const controller = new AbortController();
    const { signal } = controller;
    let timer: ReturnType<typeof setTimeout>;
    const connect = async () => {
      let reader: ReadableStreamDefaultReader<string> | undefined;
      try {
        const response = await fetch(BASE_URL + '/orders/' + orderId + '/stream', {
          headers: { Accept: 'text/event-stream', ...guestHeaders(orderId) },
          signal,
        });
        if (!response.ok || !response.body) {
          onError?.(new Event('error'));
          if (response.status === 401 || response.status === 403) return;
          timer = setTimeout(connect, response.status === 429 ? 60000 : 5000);
          return;
        }
        reader = response.body.pipeThrough(new TextDecoderStream()).getReader();
        let buffer = '';
        while (!signal.aborted) {
          const { done, value } = await reader.read();
          if (done) break;
          buffer += value;
          const frames = buffer.split(/\r?\n\r?\n/);
          buffer = frames.pop() ?? '';
          if (frames.some(frame => /^event:\s*(INIT|STATUS_CHANGE|status)\s*$/m.test(frame))) {
            const order = await api.getOrderById(orderId);
            if (!signal.aborted) onStatusUpdate(order);
          }
        }
      } catch {
        if (!signal.aborted) onError?.(new Event('error'));
      } finally {
        await reader?.cancel().catch(() => {});
      }
      if (!signal.aborted) timer = setTimeout(connect, 3000);
    };
    void connect();
    return () => {
      controller.abort();
      clearTimeout(timer);
    };
  },
};
