// src/services/api.js
// Real APIs only (no mocks). Components expect objects named inventoryService, ordersService, deliveryService
// and they expect each call to resolve to { data: ... }.

const INVENTORY_API = import.meta.env.VITE_INVENTORY_API || '/api/inventory';
const ORDERS_API    = import.meta.env.VITE_ORDERS_API    || '/api/orders';
const DELIVERY_API  = import.meta.env.VITE_DELIVERY_API  || '/api/delivery';

const DEFAULT_TIMEOUT = Number(import.meta.env.VITE_API_TIMEOUT_MS || 10000);

// Build query string from an object
function qs(obj = {}) {
  const entries = Object.entries(obj).filter(([, v]) => v !== undefined && v !== null && v !== '');
  const s = new URLSearchParams(entries).toString();
  return s ? `?${s}` : '';
}

// Unified fetch: timeout + consistent { data } shape for the components
async function apiFetch(base, path, { method = 'GET', body, headers = {} } = {}) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(new Error('Request timed out')), DEFAULT_TIMEOUT);

  let res;
  try {
    res = await fetch(`${base}${path}`, {
      method,
      headers: { 'Content-Type': 'application/json', ...headers },
      body: body ? JSON.stringify(body) : undefined,
      signal: controller.signal,
    });
  } catch (err) {
    clearTimeout(timer);
    throw new Error(`Network error: ${err?.message || err}`);
  }

  clearTimeout(timer);

  const text = await res.text().catch(() => '');
  const json = text ? (() => { try { return JSON.parse(text); } catch { return text; } })() : null;

  if (!res.ok) {
    const msg = typeof json === 'string' ? json : JSON.stringify(json);
    throw new Error(`${res.status} ${res.statusText}${msg ? ` — ${msg}` : ''}`);
  }

  // 🔧 Normalize responses: if server returns { data: X }, unwrap to X
  const normalized = (json && typeof json === 'object' && 'data' in json) ? json.data : json;
  return { data: normalized };
}

/* ========================= INVENTORY SERVICE (5002) ========================= */

export const inventoryService = {
  // GET /api/products?search=&category=&limit=&offset=
  getProducts: (params = {}) => apiFetch(INVENTORY_API, `/products${qs(params)}`),

  // GET /api/products/:id
  getProductById: (id) => apiFetch(INVENTORY_API, `/products/${encodeURIComponent(id)}`),

  // GET /api/inventory/check/:productId?quantity=QTY
  checkInventory: (productId, quantity) =>
    apiFetch(INVENTORY_API, `/inventory/check/${encodeURIComponent(productId)}${qs({ quantity })}`),
};

/* =========================== ORDERS SERVICE (5001) ========================== */

export const ordersService = {
  // POST /api/orders
  // payload shape expected by backend:
  // { name, email, phone, address, city, state, zipCode, cardNumber,
  //   items: [{ productId, productName, quantity, price }] }
  createOrder: (payload) => apiFetch(ORDERS_API, `/orders`, { method: 'POST', body: payload }),

  // GET /api/orders/:orderId
  getOrderById: (orderId) => apiFetch(ORDERS_API, `/orders/${encodeURIComponent(orderId)}`),

  // GET /api/orders?skip=&limit=&status=
  listOrders: (params = {}) => apiFetch(ORDERS_API, `/orders${qs(params)}`),

  // GET /api/orders/user/:userId
  getOrdersForUser: (userId) => apiFetch(ORDERS_API, `/orders/user/${encodeURIComponent(userId)}`),

  // PUT /api/orders/:orderId/status  { status }
  updateOrderStatus: (orderId, status) =>
    apiFetch(ORDERS_API, `/orders/${encodeURIComponent(orderId)}/status`, {
      method: 'PUT',
      body: { status },
    }),

  // DELETE /api/orders/:orderId
  cancelOrder: (orderId) => apiFetch(ORDERS_API, `/orders/${encodeURIComponent(orderId)}`, { method: 'DELETE' }),

  // Admin endpoints
  adminLogin: (email, password) => 
    apiFetch(ORDERS_API, `/admin/login`, {
      method: 'POST',
      body: { email, password }
    }),
  
  getAdminOrders: (params = {}) => 
    apiFetch(ORDERS_API, `/admin/orders${qs(params)}`),
  
  adminUpdateOrderStatus: (orderId, status) =>
    apiFetch(ORDERS_API, `/admin/orders/${encodeURIComponent(orderId)}/status?admin_id=1`, {
      method: 'PUT',
      body: { status }
    }),
};

/* ========================== DELIVERY SERVICE (5003) ========================= */

export const deliveryService = {
  // GET /api/delivery/:orderId
  getByOrder: (orderId) => apiFetch(DELIVERY_API, `/delivery/${encodeURIComponent(orderId)}`),

  // GET /api/delivery/track/:trackingNumber
  trackByNumber: (trackingNumber) =>
    apiFetch(DELIVERY_API, `/delivery/track/${encodeURIComponent(trackingNumber)}`),
};

// Export bases (handy for debugging in the UI/devtools)
export const API_BASES = { INVENTORY_API, ORDERS_API, DELIVERY_API };
