import type {
  MenuItem,
  TableContext,
  CreateOrderRequest,
  OrderResponse,
  PaymentResponse,
  WebResponse,
} from '../types/api';
import { mockApi } from './mockData';
import { randomSecret } from '../utils/format';

// One secret per checkout. Never place credentials in the URL or an SSE query string.
let pending: { body: string; key: string; token: string } | undefined;
function guestHeaders(orderId: string) {
  const access = JSON.parse(sessionStorage.getItem('qr_order_access') ?? 'null');
  if (!access || access.id !== orderId) throw new Error('Sesi pesanan tidak tersedia.');
  return { 'X-Order-Token': access.token as string };
}

const BASE_URL = '/api/v1';

const isMockMode = import.meta.env.DEV && import.meta.env.VITE_DEMO === 'true';

export function isUsingMock(): boolean {
  return isMockMode;
}

class ApiHttpError extends Error {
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
  if (isMockMode) throw new Error('FORCE_MOCK');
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
    try {
      return await fetchJson<TableContext>(`${BASE_URL}/outlets/${outletId}`);
    } catch (err) {
      if (isMockMode) return mockApi.getOutletContext(outletId);
      throw err;
    }
  },

  async getTableContext(outletId: number, tableNumber: string): Promise<TableContext> {
    try {
      return await fetchJson<TableContext>(
        `${BASE_URL}/outlets/${outletId}/tables/${encodeURIComponent(tableNumber)}`
      );
    } catch (err) {
      if (isMockMode) return mockApi.getTableContext(outletId, tableNumber);
      throw err;
    }
  },

  // 2. Menu Catalog
  async getActiveMenu(outletId: number): Promise<MenuItem[]> {
    try {
      return await fetchJson<MenuItem[]>(`${BASE_URL}/outlets/${outletId}/menu`);
    } catch (err) {
      if (isMockMode) return mockApi.getActiveMenu(outletId);
      throw err;
    }
  },

  // 3. Ordering
  async createOrder(request: CreateOrderRequest): Promise<OrderResponse> {
    try {
      const body = JSON.stringify(request);
      if (pending?.body !== body) pending = { body, key: randomSecret(), token: randomSecret() };
      const { key, token } = pending;
      const order = await fetchJson<OrderResponse>(BASE_URL + '/orders', {
        method: 'POST',
        headers: { 'Idempotency-Key': key, 'X-Order-Token': token },
        body,
      });
      sessionStorage.setItem('qr_order_access', JSON.stringify({ id: order.id, token }));
      return order;
    } catch (err) {
      if (isMockMode) return mockApi.createOrder(request);
      throw err;
    }
  },

  finishCheckout() {
    pending = undefined;
  },

  async getOrderById(orderId: string): Promise<OrderResponse> {
    try {
      return await fetchJson<OrderResponse>(`${BASE_URL}/orders/${orderId}`, { headers: guestHeaders(orderId) });
    } catch (err) {
      if (isMockMode) return mockApi.getOrderById(orderId);
      throw err;
    }
  },

  // 4. Payment
  async createPayment(orderId: string, provider: 'MIDTRANS' | 'XENDIT' = 'MIDTRANS'): Promise<PaymentResponse> {
    try {
      return await fetchJson<PaymentResponse>(`${BASE_URL}/orders/${orderId}/payment`, {
        method: 'POST',
        headers: guestHeaders(orderId),
        body: JSON.stringify({ provider }),
      });
    } catch (err) {
      if (isMockMode) return mockApi.createPayment(orderId);
      throw err;
    }
  },

  async simulatePaymentWebhook(orderId: string, reference: string): Promise<void> {
    if (isMockMode) return mockApi.simulatePaymentWebhook(reference);
    const response = await fetch(BASE_URL + '/orders/' + orderId + '/payment/simulate', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', ...guestHeaders(orderId) },
      body: JSON.stringify({ reference }),
    });
    if (!response.ok) throw new ApiHttpError(response.status, 'Simulasi ditolak');
  },

  // 6. SSE Real-time Order Stream
  subscribeOrderStatus(
    orderId: string,
    onStatusUpdate: (order: OrderResponse) => void,
    onError?: (error: Event) => void
  ): () => void {
    if (isMockMode) {
      return mockApi.subscribeOrderStatus(orderId, onStatusUpdate);
    }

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
