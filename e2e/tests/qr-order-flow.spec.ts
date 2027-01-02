import { test, expect, type Page } from '@playwright/test';
import fs from 'node:fs';
import path from 'node:path';

const ARTIFACT_SCREENSHOT_DIR = path.resolve('test-results/screenshots');

async function ensureFlutterSemantics(page: Page, expectedLabel = 'Layar Dapur (KDS)') {
  const placeholder = page.locator('flt-semantics-placeholder');
  try {
    await placeholder.waitFor({ state: 'attached', timeout: 8_000 });
    await page.evaluate(() => {
      const el = document.querySelector('flt-semantics-placeholder') as HTMLElement | null;
      if (el) el.click();
    });
  } catch {
    // Semantics may already be active via SemanticsBinding.instance.ensureSemantics()
  }

  await expect(
    page
      .locator(`[aria-label*="${expectedLabel}"]`)
      .or(page.getByText(expectedLabel))
      .first()
  ).toBeVisible({ timeout: 45_000 });
}

function flutterByLabelOrText(page: Page, text: string) {
  return page
    .locator(`[aria-label*="${text}"]`)
    .or(page.getByText(text))
    .first();
}

async function loginStaff(page: Page, screen: string, username: string, password: string) {
  await page.goto(`http://127.0.0.1:3001/?screen=${screen}`);
  await ensureFlutterSemantics(page, 'Masuk Akun');
  const user = page.getByRole('textbox', { name: /Contoh: kitchen1/ });
  const secret = page.getByRole('textbox', { name: 'Masukkan kata sandi' });
  await user.click();
  await user.pressSequentially(username, { delay: 35 });
  await secret.click();
  await secret.pressSequentially(password, { delay: 35 });
  await page.getByRole('button', { name: 'Masuk', exact: true }).click();
}

async function expectActiveOrderStep(page: Page, stepLabel: string) {
  const stepHeader = page.locator('div.justify-between', {
    has: page.getByRole('heading', { name: stepLabel, exact: true }),
  });
  await expect(stepHeader.getByText('Sekarang')).toBeVisible({ timeout: 20_000 });
}

async function scrollFlutterIntoViewport(page: Page, locator: ReturnType<Page['locator']>) {
  await page.mouse.move(640, 450);
  for (let i = 0; i < 8; i++) {
    const count = await locator.count();
    if (count > 0) {
      const box = await locator.first().boundingBox();
      if (box && box.y >= 60 && box.y + box.height <= 780) {
        return;
      }
    }
    await page.mouse.wheel(0, 380);
    await page.waitForTimeout(250);
  }
}

const tableCodes = new Map<string, string>();
function tableRoute(table: string) {
  const code = tableCodes.get(table);
  if (!code) throw new Error('No QR for table ' + table);
  return `/?outlet=1&table=${table}#qr=${code}`;
}

async function openTableCheckout(page: Page, table: string, route = tableRoute(table)) {
  // The QR may advertise the LAN host. Keep the browser on the isolated test server.
  await page.goto(`http://127.0.0.1:3001${route}`);
  await ensureFlutterSemantics(page, 'Mau Makan Apa Hari Ini?');
  await expect(flutterByLabelOrText(page, `Outlet Utama • Meja ${table}`)).toBeVisible({
    timeout: 15_000,
  });
  await expect(flutterByLabelOrText(page, 'Mie Hompimpa (Pedas Gurih)')).toBeVisible({
    timeout: 15_000,
  });
  if (table === '05') {
    await page.screenshot({ path: path.join(ARTIFACT_SCREENSHOT_DIR, 'ui-03-home-meja05.png') });
  }

  await page.getByRole('button', { name: /Kategori/i }).last().click();
  await expect(flutterByLabelOrText(page, 'Kategori Menu')).toBeVisible({ timeout: 10_000 });
  await flutterByLabelOrText(page, 'Mie Gacoan (Pedas Manis)').click();
  await expect(flutterByLabelOrText(page, 'Detail Menu')).toBeVisible({ timeout: 10_000 });
  await flutterByLabelOrText(page, 'Level 2 (Pedas Sedang)').click();
  await flutterByLabelOrText(page, 'Tambah ke Keranjang').click();

  await page.getByRole('button', { name: /Keranjang/i }).last().click();
  await expect(flutterByLabelOrText(page, 'Keranjang Saya')).toBeVisible({ timeout: 10_000 });
  await expect(flutterByLabelOrText(page, 'Total Pembayaran')).toBeVisible();
  await flutterByLabelOrText(page, 'Lanjut ke Checkout').click();

  await expect(flutterByLabelOrText(page, 'Checkout')).toBeVisible({ timeout: 10_000 });
  await expect(flutterByLabelOrText(page, `Meja ${table} • Outlet Utama`)).toBeVisible();
}

test.describe('QR Order End-to-End Flow (Dynamic Table QR Scan + Backend + Flutter KDS)', () => {
  test.beforeAll(async ({ request }) => {
    for (const key of ['ADMIN_PASSWORD', 'KITCHEN_PASSWORD', 'CASHIER_PASSWORD']) {
      if (!process.env[key]) throw new Error('Run backend/test-security.ps1 -Browser with isolated accounts.');
    }
    fs.mkdirSync(ARTIFACT_SCREENSHOT_DIR, { recursive: true });
    // Avoid running the checkout against the offline catalog during backend startup.
    await expect.poll(async () => {
      const response = await request.get('http://127.0.0.1:3001/api/v1/outlets/1');
      return response.status();
    }, { timeout: 45_000, message: 'Backend outlet 1 belum siap' }).toBe(200);
    const base = 'http://127.0.0.1:3001/api/v1';
    const auth = await request.post(base + '/auth/login', {data: {
      username: process.env.ADMIN_USERNAME ?? 'admin', password: process.env.ADMIN_PASSWORD,
    }});
    expect(auth.ok()).toBeTruthy();
    const codes = await request.get(base + '/outlets/1/table-codes', {
      headers: {Authorization: 'Bearer ' + (await auth.json()).token},
    });
    expect(codes.ok()).toBeTruthy();
    for (const row of (await codes.json()).data) tableCodes.set(row.tableNumber, row.code);
  });

  test('Meja 05 QR opens the real catalog, rejects unknown tables and offers counter payment', async ({
    context, browser,
  }) => {
    const page = await context.newPage();
    const errors: string[] = [];
    page.on('pageerror', (err) => errors.push(err.message));

    // 1. Open QR Table Sheet (?screen=qr), enlarge Meja 05 QR modal, & optically decode the rendered QR image!
    const panel = await browser.newPage({viewport:{width:1280,height:800}});
    await loginStaff(panel, 'qr', process.env.ADMIN_USERNAME ?? 'admin', process.env.ADMIN_PASSWORD!);
    await expect(flutterByLabelOrText(panel, 'Panel Kode QR Meja & Take Away')).toBeVisible();
    await flutterByLabelOrText(panel, 'Meja 05').click();
    await expect(panel.getByRole('dialog')).toBeVisible({ timeout: 10_000 });
    await panel.waitForTimeout(400);

    // Keep neighbouring table codes out of the decoder's frame.
    const modalShot = await panel.screenshot({clip:{x:450,y:150,width:380,height:500}});
    const modalBase64 = `data:image/png;base64,${modalShot.toString('base64')}`;
    const decodedQrUrl = await panel.evaluate(async (dataUrl) => {
      const resp = await fetch('http://127.0.0.1:3001/__decode_qr', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ image: dataUrl }),
      });
      const json = (await resp.json()) as { codes?: string[] };
      return json.codes && json.codes.length > 0 ? json.codes[0] : '';
    }, modalBase64);
    await panel.close();

    // Prove the rendered Flutter QR code for Meja 05 optically decodes to table=05!
    const scanned = new URL(decodedQrUrl);
    expect(scanned.searchParams.get('outlet')).toBe('1');
    expect(scanned.searchParams.get('table')).toBe('05');
    expect(scanned.hash).toBe('#qr=' + tableCodes.get('05'));

    // 2. Verify invalid table QR URL (?outlet=1&table=99) is cleanly rejected (FR-C2)
    await page.goto('http://127.0.0.1:3001/?outlet=1&table=99');
    await ensureFlutterSemantics(page, 'QR Meja Tidak Dikenali');
    await expect(flutterByLabelOrText(page, 'Scan Ulang QR Meja')).toBeVisible();

    // 3. Verify root flow without QR URL goes Splash -> Onboarding -> SignIn -> Scan QR Meja (never hardcoded Meja 12)
    await page.goto('http://127.0.0.1:3001/');
    await ensureFlutterSemantics(page, 'Pilih Menu Favoritmu!');
    await flutterByLabelOrText(page, 'Lewati').click();
    await expect(flutterByLabelOrText(page, 'Masuk Akun')).toBeVisible({ timeout: 15_000 });
    await flutterByLabelOrText(page, 'Lewati').click();
    await expect(flutterByLabelOrText(page, 'Pindai Barcode / QR Meja Anda')).toBeVisible({
      timeout: 15_000,
    });
    await page.screenshot({ path: path.join(ARTIFACT_SCREENSHOT_DIR, 'ui-02-scan-qr.png') });
    const manual = page.getByRole('textbox');
    await manual.click();
    await manual.pressSequentially('05');
    await page.getByRole('button', {name: 'Buka Meja'}).click();
    await expect(flutterByLabelOrText(page, 'Nomor meja saja tidak berlaku')).toBeVisible();

    // 4. Follow the QR for Meja 05 directly via URL (skips onboarding, binds to Meja 05)
    await openTableCheckout(page, '05', scanned.pathname + scanned.search + scanned.hash);
    await page.screenshot({ path: path.join(ARTIFACT_SCREENSHOT_DIR, 'ui-07-checkout-meja05.png') });

    await expect(flutterByLabelOrText(page, 'Pesan dan Bayar di Kasir')).toBeVisible();
    await expect(flutterByLabelOrText(page, 'QRIS (e-Wallet')).toHaveCount(0);
    await expect(flutterByLabelOrText(page, 'Simulasi')).toHaveCount(0);
    expect(errors).toEqual([]);
  });

  test('Phone shows a retry instead of example items during a catalog outage', async ({ page }) => {
    await page.setViewportSize({ width: 390, height: 844 });
    await page.route('**/api/v1/outlets/1/menu', route => route.fulfill({status: 503, body: '{}'}));
    await page.goto('http://127.0.0.1:3001' + tableRoute('08'));
    await ensureFlutterSemantics(page, 'Menu belum tersedia');
    await expect(flutterByLabelOrText(page, 'Mie Hompimpa')).toHaveCount(0);
    await page.unroute('**/api/v1/outlets/1/menu');
    await page.getByRole('button', { name: 'Coba lagi', exact: true }).click({ timeout: 8000 });
    await expect(flutterByLabelOrText(page, 'Outlet Utama • Meja 08')).toBeVisible();
    await expect(flutterByLabelOrText(page, 'Mie Hompimpa')).toBeVisible();
  });

  test('One table accepts one tab, rejects guessed links, and survives refresh', async ({page, browser}) => {
    const base = 'http://127.0.0.1:3001';
    const route = tableRoute('03');
    await page.setViewportSize({width:390, height:844});
    await page.goto(base + route);
    await ensureFlutterSemantics(page, 'Outlet Utama • Meja 03');
    await page.reload();
    await expect(flutterByLabelOrText(page, 'Outlet Utama • Meja 03')).toBeVisible();
    const second = await browser.newPage({viewport:{width:360,height:800}});
    try {
      await second.goto(base + '/?outlet=1&table=03');
      await ensureFlutterSemantics(second, 'QR Meja Tidak Dikenali');
      await second.goto(base + '/');
      await second.goto(base + route);
      await expect(flutterByLabelOrText(second, 'Meja sedang digunakan')).toBeVisible();
      await expect(flutterByLabelOrText(second, 'Mau Makan Apa Hari Ini?')).toHaveCount(0);
      await second.goto('http://localhost:5173' + route);
      await expect(second.getByText(/Meja sedang digunakan/)).toBeVisible();
    } finally { await second.close(); }
  });

  test('Takeaway waits for cashier confirmation before KDS and queue number', async ({
    context, request,
  }) => {
    const customerName = `PW_${Date.now().toString().slice(-5)}`;
    const customerPage = await context.newPage();
    const kdsPage = await context.newPage();

    const customerErrors: string[] = [];
    const kdsErrors: string[] = [];
    customerPage.on('pageerror', (err) => customerErrors.push(err.message));
    kdsPage.on('pageerror', (err) => kdsErrors.push(err.message));

    // 1. Open Customer Web in Take Away mode
    await customerPage.goto('http://localhost:5173/?outlet=1&type=takeaway');
    await expect(customerPage.getByText('Mie Gacoan (Pedas Manis)')).toBeVisible();
    await expect(customerPage.getByText(/Mode Demo Aktif/i)).toHaveCount(0);

    // 2. Select item & add item note
    const mieCard = customerPage
      .locator('div.bg-white', {
        has: customerPage.getByRole('heading', { name: 'Mie Gacoan (Pedas Manis)' }),
      })
      .first();
    await mieCard.getByRole('button', { name: 'Tambah' }).click();

    await customerPage.getByRole('button', { name: '+ Level 2' }).click();
    await customerPage.getByRole('button', { name: /Tambahkan ke Pesanan/i }).click();

    // Open cart drawer
    await customerPage.getByRole('button', { name: /Lihat Pesanan/i }).click();
    await expect(customerPage.getByText('Keranjang Pesanan')).toBeVisible();

    // Fill customer name & order-level note
    await customerPage
      .getByPlaceholder(/Masukkan nama Anda untuk dipanggil di kasir/i)
      .fill(customerName);
    await customerPage
      .getByPlaceholder(/Contoh: Jangan terlalu asin/i)
      .fill('Sumpit ekstra 2 pasang');

    await expect(customerPage.getByText(/Lanjut Bayar QRIS|Simulasi Bayar/i)).toHaveCount(0);
    const pending = customerPage.waitForResponse(r =>
      r.url().endsWith('/api/v1/orders') && r.request().method() === 'POST');
    await customerPage.getByRole('button', { name: /Pesan dan Bayar di Kasir/i }).click();
    const {data: order} = await (await pending).json();
    expect(order.status).toBe('PENDING_PAYMENT');
    await expect(customerPage.getByText('Menunggu pembayaran')).toBeVisible();
    await expect(customerPage.getByText(order.id.slice(0, 8).toUpperCase())).toBeVisible();
    await expect(customerPage.getByText('Nomor Antrean Anda')).toHaveCount(0);

    const base = 'http://127.0.0.1:3001/api/v1';
    const signIn = await request.post(base + '/auth/login', { data: {
      username: process.env.CASHIER_USERNAME ?? 'cashier1', password: process.env.CASHIER_PASSWORD,
    }});
    expect(signIn.ok()).toBeTruthy();
    const token = (await signIn.json()).token;
    const receipt = await request.post(base + '/orders/' + order.id + '/payment/cash', {
      headers: {Authorization: 'Bearer ' + token}, data: {tenderedAmount: order.total},
    });
    expect(receipt.status()).toBe(200);
    expect((await receipt.json()).data.status).toBe('PAID');
    await expect(customerPage.getByText('Nomor Antrean Anda')).toBeVisible();
    await expect(customerPage.getByText(customerName)).toBeVisible();
    await expect(customerPage.getByText('Terhubung Real-Time (SSE)')).toBeVisible();
    await expectActiveOrderStep(customerPage, 'Lunas');

    // 4. The KDS link must require staff authentication.
    await loginStaff(kdsPage, 'kds', process.env.KITCHEN_USERNAME ?? 'kitchen1',
      process.env.KITCHEN_PASSWORD!);
    await expect(flutterByLabelOrText(kdsPage, 'Layar Dapur (KDS)')).toBeVisible();

    await expect(
      flutterByLabelOrText(kdsPage, 'Outlet Utama • Terhubung (Auto-Sync)')
    ).toBeVisible();

    await flutterByLabelOrText(kdsPage, 'Menunggu Masak').click();

    const orderCard = kdsPage
      .locator(`[aria-label*="Pesanan Take Away"][aria-label*="(${customerName})"]`)
      .first();

    const startCookBtn = orderCard.getByRole('button', { name: 'Mulai Masak' });
    await scrollFlutterIntoViewport(kdsPage, startCookBtn);
    await expect(orderCard).toBeVisible({ timeout: 20_000 });

    // 5. KDS: PAID -> PREPARING ("Mulai Masak")
    await startCookBtn.click();

    await flutterByLabelOrText(kdsPage, 'Sedang Dimasak').click();
    const markReadyBtn = orderCard.getByRole('button', { name: 'Tandai Siap Saji' });
    await scrollFlutterIntoViewport(kdsPage, markReadyBtn);
    await expect(markReadyBtn).toBeVisible({ timeout: 15_000 });

    await expectActiveOrderStep(customerPage, 'Dimasak');

    // 6. KDS: PREPARING -> READY ("Tandai Siap Saji")
    await markReadyBtn.click();

    await flutterByLabelOrText(kdsPage, 'Siap Saji').click();
    const completeBtn = orderCard.getByRole('button', { name: 'Selesai Diantar' });
    await scrollFlutterIntoViewport(kdsPage, completeBtn);
    await expect(completeBtn).toBeVisible({ timeout: 15_000 });

    await expectActiveOrderStep(customerPage, 'Siap');

    // 7. KDS: READY -> COMPLETED ("Selesai Diantar")
    await completeBtn.click();
    await expect(orderCard).toHaveCount(0, { timeout: 15_000 });
    await expectActiveOrderStep(customerPage, 'Selesai');

    expect(customerErrors).toEqual([]);
    expect(kdsErrors).toEqual([]);
  });

  for (const [method, table] of [['cash', '06'], ['edc', '07']] as const) {
    test(`Dine-in ${method}: guest checkout, live cashier and kitchen, session restore`, async ({ page, browser }) => {
      test.setTimeout(120_000);
      // Separate profiles keep staff sessions independent from the guest and each other.
      const cashier = await browser.newPage();
      const kitchen = await browser.newPage();
      try {
        await Promise.all([
          openTableCheckout(page, table),
          loginStaff(cashier, 'cashier', process.env.CASHIER_USERNAME ?? 'cashier1',
            process.env.CASHIER_PASSWORD!),
          loginStaff(kitchen, 'kds', process.env.KITCHEN_USERNAME ?? 'kitchen1',
            process.env.KITCHEN_PASSWORD!),
        ]);
        await expect(flutterByLabelOrText(cashier, 'Dashboard Kasir')).toBeVisible();
        await flutterByLabelOrText(kitchen, 'Menunggu Masak').click();
        const card = flutterByLabelOrText(kitchen, `Pesanan Meja ${table}`);
        const choice = flutterByLabelOrText(page,
          method === 'cash' ? 'Tunai di Kasir (Cash)' : 'Kartu Debit / Kredit (EDC)');
        await scrollFlutterIntoViewport(page, choice);
        await choice.click();
        const created = page.waitForResponse(r =>
          r.url().endsWith('/api/v1/orders') && r.request().method() === 'POST');
        await flutterByLabelOrText(page, 'Pesan dan Bayar di Kasir').click();
        const response = await created;
        expect(response.status()).toBe(201);
        const { data: order } = await response.json();
        expect(order.status).toBe('PENDING_PAYMENT');
        const code = order.id.slice(0, 8).toUpperCase();
        await expect(flutterByLabelOrText(page, `Tunjukkan kode ${code}`)).toBeVisible();
        await page.getByRole('button', { name: 'OK' }).click();
        await expect(flutterByLabelOrText(page, 'Pesanan aktif (PENDING_PAYMENT)')).toBeVisible();
        await page.reload();
        await expect(flutterByLabelOrText(page, 'Pesanan aktif (PENDING_PAYMENT)')).toBeVisible();
        await expect(flutterByLabelOrText(cashier, code)).toBeVisible();
        await expect(card).toHaveCount(0);
        await cashier.getByRole('button', { name: 'Terima pembayaran' }).click();
        const enter = async (name: string, value: string) => {
          const field = cashier.getByRole('textbox', { name });
          await field.click();
          await field.pressSequentially(value, { delay: 40 });
        };
        if (method === 'cash') {
          await enter('Uang diterima (Rp)', String(order.total));
          await expect(flutterByLabelOrText(cashier, 'Kembalian Rp 0')).toBeVisible();
        } else {
          await flutterByLabelOrText(cashier, 'EDC').click();
          await enter('Bank', 'Bank Uji');
          await enter('Kode persetujuan EDC', 'TEST-' + code);
          await enter('4 digit terakhir kartu', '1234');
        }
        const paid = cashier.waitForResponse(r =>
          r.url().endsWith(`/orders/${order.id}/payment/${method}`) && r.request().method() === 'POST');
        await cashier.getByRole('button', { name: 'Konfirmasi lunas' }).click();
        const receipt = await paid;
        expect(receipt.status()).toBe(200);
        expect((await receipt.json()).data).toMatchObject({
          orderId: order.id, status: 'PAID', amount: order.total,
        });
        await expect(flutterByLabelOrText(page, 'Pesanan aktif (PAID)')).toBeVisible();
        await expect(card).toBeVisible();
        await card.getByRole('button', { name: 'Mulai Masak' }).click();
        await expect(flutterByLabelOrText(page, 'Pesanan aktif (PREPARING)')).toBeVisible();
        await expect(flutterByLabelOrText(cashier, 'Sedang Dimasak')).toBeVisible();
        await cashier.screenshot({ path: path.join(ARTIFACT_SCREENSHOT_DIR, `cashier-${method}.png`) });
        await flutterByLabelOrText(kitchen, 'Sedang Dimasak').click();
        await card.getByRole('button', { name: 'Tandai Siap Saji' }).click();
        await expect(flutterByLabelOrText(page, 'Pesanan aktif (READY)')).toBeVisible();
        await expect(flutterByLabelOrText(cashier, 'Siap Diantar ke Meja')).toBeVisible();
        await flutterByLabelOrText(kitchen, 'Siap Saji').click();
        const completed = page.waitForResponse(async r =>
          r.url().endsWith('/orders/' + order.id) && r.ok() && (await r.json()).data.status === 'COMPLETED');
        await card.getByRole('button', { name: 'Selesai Diantar' }).click();
        await completed;
        await expect(card).toHaveCount(0);
        const nextGuest = await browser.newPage();
        await nextGuest.goto('http://127.0.0.1:3001' + tableRoute(table));
        await expect(flutterByLabelOrText(nextGuest, 'Outlet Utama • Meja ' + table)).toBeVisible();
        await nextGuest.close();
        await expect(flutterByLabelOrText(page, 'Pesanan aktif (')).toHaveCount(0);
        await expect(flutterByLabelOrText(cashier, 'Siap Diantar ke Meja')).toHaveCount(0);
        await cashier.reload();
        await ensureFlutterSemantics(cashier, 'Dashboard Kasir');
        await cashier.getByRole('button', { name: 'Keluar' }).click();
        await expect(flutterByLabelOrText(cashier, 'Masuk Akun')).toBeVisible();
        await cashier.reload();
        await ensureFlutterSemantics(cashier, 'Masuk Akun');
      } finally {
        await Promise.all([cashier.close(), kitchen.close()]);
      }
    });
  }

  test('Admin can open the kitchen and cashier dashboards', async ({page}) => {
    await loginStaff(page, 'admin', process.env.ADMIN_USERNAME ?? 'admin',
      process.env.ADMIN_PASSWORD!);
    await expect(flutterByLabelOrText(page, 'Dashboard Admin')).toBeVisible();
    await flutterByLabelOrText(page, 'Buka Kasir').click();
    await expect(flutterByLabelOrText(page, 'Dashboard Kasir')).toBeVisible();
    await page.getByRole('button', {name: 'Dashboard Admin'}).click();
    await flutterByLabelOrText(page, 'Layar Dapur').click();
    await expect(flutterByLabelOrText(page, 'Layar Dapur (KDS)')).toBeVisible();
    await page.getByRole('button', {name: 'Keluar'}).click();
    await expect(flutterByLabelOrText(page, 'Masuk Akun')).toBeVisible();
  });

  test('Admin creates a capped promo and a guest sees the same price at checkout', async ({page, browser}) => {
    await loginStaff(page, 'admin', process.env.ADMIN_USERNAME ?? 'admin', process.env.ADMIN_PASSWORD!);
    await flutterByLabelOrText(page, 'Kelola Promo').click();
    await expect(flutterByLabelOrText(page, 'Belum ada promo')).toBeVisible();
    await flutterByLabelOrText(page, 'Buat Promo').click();
    const fields = page.getByRole('textbox');
    for (const [i, value] of ['Hemat Siang', '20', '10000', '2500', '5'].entries()) {
      const input = fields.nth(i);
      await input.click();
      await input.press('Control+a');
      await input.pressSequentially(value, {delay: 40});
    }
    const save = flutterByLabelOrText(page, 'Simpan Promo');
    await scrollFlutterIntoViewport(page, save);
    const saved = page.waitForResponse(r => r.request().method() === 'POST' && r.url().endsWith('/promotions'));
    await save.click();
    expect((await saved).status()).toBe(200);
    await expect(flutterByLabelOrText(page, 'Sisa 5 dari 5 pesanan')).toBeVisible();
    await page.screenshot({path: path.join(ARTIFACT_SCREENSHOT_DIR,'promo-admin.png')});
    const guest = await browser.newPage({viewport:{width:390,height:844}});
    try {
      await openTableCheckout(guest, '18');
      await expect(flutterByLabelOrText(guest, 'Promo Hemat Siang')).toBeVisible();
      await guest.screenshot({path:path.join(ARTIFACT_SCREENSHOT_DIR,'promo-phone.png')});
      const created = guest.waitForResponse(r => r.request().method() === 'POST' && r.url().endsWith('/orders'));
      await flutterByLabelOrText(guest, 'Pesan dan Bayar di Kasir').click();
      const {data} = await (await created).json();
      expect(data.discountAmount).toBe(2500);
      expect(data.total).toBe(14950);
      await page.getByRole('button', {name:'Muat ulang'}).click();
      await expect(flutterByLabelOrText(page, 'Sisa 4 dari 5 pesanan')).toBeVisible();

      // A takeaway customer must be able to review a new price if admin pauses the offer.
      const web = guest;
      await web.goto('http://localhost:5173/?outlet=1&type=takeaway');
      await expect(web.locator('summary').filter({hasText:'Hemat Siang'})).toBeVisible();
      const card = web.locator('div.bg-white', {
        has: web.getByRole('heading', {name:'Mie Gacoan (Pedas Manis)'}),
      }).first();
      await card.getByRole('button', {name:'Tambah'}).click();
      await web.getByRole('button', {name:/Tambahkan ke Pesanan/i}).click();
      await web.getByRole('button', {name:/Lihat Pesanan/i}).click();
      await expect(web.getByText('Promo Hemat Siang')).toBeVisible();
      await web.getByPlaceholder(/Masukkan nama Anda untuk dipanggil di kasir/i).fill('Tamu');
      await flutterByLabelOrText(page, 'Aktifkan promo Hemat Siang').click();
      await expect(flutterByLabelOrText(page, 'Dijeda')).toBeVisible();
      const conflict = web.waitForResponse(r => r.url().endsWith('/orders') && r.request().method() === 'POST');
      const updated = web.waitForResponse(r => r.url().endsWith('/orders/quote') && r.ok());
      await web.getByRole('button', {name:/Pesan dan Bayar di Kasir/i}).click();
      expect((await conflict).status()).toBe(409);
      expect((await (await updated).json()).data.discountAmount).toBe(0);
      await expect(web.getByText(/Promo atau harga berubah/)).toBeVisible();
      await expect(web.getByText('Promo Hemat Siang')).toHaveCount(0);
      await expect(web.getByRole('button', {name:/Pesan dan Bayar di Kasir/i})).toBeEnabled();
    } finally {
      await guest.close();
    }
  });
});
