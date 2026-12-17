import { test, expect, type Page } from '@playwright/test';
import fs from 'node:fs';
import { randomBytes } from 'node:crypto';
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

test.describe('QR Order End-to-End Flow (Dynamic Table QR Scan + Backend + Flutter KDS)', () => {
  test.beforeAll(async ({ request }) => {
    fs.mkdirSync(ARTIFACT_SCREENSHOT_DIR, { recursive: true });
    // Avoid running the checkout against the offline catalog during backend startup.
    await expect.poll(async () => {
      const response = await request.get('http://127.0.0.1:3001/api/v1/outlets/1');
      return response.status();
    }, { timeout: 45_000, message: 'Backend outlet 1 belum siap' }).toBe(200);
  });

  test('Dynamic QR Scan Flow: Real ISO QR Decode -> Direct Table Routing (Meja 05) + Invalid QR Rejection + Dine-In Order -> KDS', async ({
    context,
  }) => {
    const page = await context.newPage();
    const errors: string[] = [];
    page.on('pageerror', (err) => errors.push(err.message));

    // 1. Open QR Table Sheet (?screen=qr), enlarge Meja 05 QR modal, & optically decode the rendered QR image!
    await page.goto('http://127.0.0.1:3001/?screen=qr');
    await ensureFlutterSemantics(page, 'Panel Kode QR Meja & Take Away');
    await page.waitForTimeout(400);
    await page.screenshot({ path: path.join(ARTIFACT_SCREENSHOT_DIR, 'ui-00-qr-sheet.png') });

    await flutterByLabelOrText(page, 'Meja 05').click();
    await expect(page.getByRole('dialog')).toBeVisible({ timeout: 10_000 });
    await page.waitForTimeout(300);

    const modalShot = await page.screenshot();
    const modalBase64 = `data:image/png;base64,${modalShot.toString('base64')}`;
    const decodedQrUrl = await page.evaluate(async (dataUrl) => {
      const resp = await fetch('http://127.0.0.1:3001/__decode_qr', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ image: dataUrl }),
      });
      const json = (await resp.json()) as { codes?: string[] };
      return json.codes && json.codes.length > 0 ? json.codes[0] : '';
    }, modalBase64);

    // Prove the rendered Flutter QR code for Meja 05 optically decodes to table=05!
    expect(decodedQrUrl).toContain('outlet=1');
    expect(decodedQrUrl).toContain('table=05');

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

    // 4. Simulate smartphone scanning QR for Meja 05 directly via URL (skips onboarding, binds to Meja 05)
    await page.goto('http://127.0.0.1:3001/?outlet=1&table=05');
    await ensureFlutterSemantics(page, 'Mau Makan Apa Hari Ini?');
    await expect(flutterByLabelOrText(page, 'Outlet Utama • Meja 05')).toBeVisible({
      timeout: 15_000,
    });
    await expect(flutterByLabelOrText(page, 'Mie Hompimpa (Pedas Gurih)')).toBeVisible({
      timeout: 15_000,
    });
    await page.screenshot({ path: path.join(ARTIFACT_SCREENSHOT_DIR, 'ui-03-home-meja05.png') });

    // 5. Order Mie Gacoan from Meja 05 -> Cart -> Checkout -> QRIS -> Order Done
    await page.getByRole('button', { name: /Kategori/i }).last().click();
    await expect(flutterByLabelOrText(page, 'Kategori Menu')).toBeVisible({ timeout: 10_000 });
    await flutterByLabelOrText(page, 'Mie Gacoan (Pedas Manis)').click();
    await expect(flutterByLabelOrText(page, 'Detail Menu')).toBeVisible({ timeout: 10_000 });
    await flutterByLabelOrText(page, 'Level 2 (Pedas Sedang)').click();
    await flutterByLabelOrText(page, 'Tambah ke Keranjang').click();

    await page.getByRole('button', { name: /Keranjang/i }).last().click();
    await expect(flutterByLabelOrText(page, 'Keranjang Saya')).toBeVisible({ timeout: 10_000 });
    await flutterByLabelOrText(page, 'Lanjut ke Checkout').click();

    await expect(flutterByLabelOrText(page, 'Checkout')).toBeVisible({ timeout: 10_000 });
    await expect(flutterByLabelOrText(page, 'Meja 05 • Outlet Utama')).toBeVisible();
    await page.screenshot({ path: path.join(ARTIFACT_SCREENSHOT_DIR, 'ui-07-checkout-meja05.png') });

    await flutterByLabelOrText(page, 'Konfirmasi Pembayaran').click();
    await expect(flutterByLabelOrText(page, 'QRIS Pembayaran Instan')).toBeVisible({
      timeout: 15_000,
    });
    await flutterByLabelOrText(page, 'Simulasi Bayar Berhasil (Mode Demo)').click();

    await expect(page.getByRole('dialog')).toBeVisible({ timeout: 15_000 });
    await expect(page.getByRole('button', { name: 'OK' })).toBeVisible();
    await page.screenshot({ path: path.join(ARTIFACT_SCREENSHOT_DIR, 'ui-08-order-done-meja05.png') });
    await page.getByRole('button', { name: 'OK' }).click();

    await expect(flutterByLabelOrText(page, 'Outlet Utama • Meja 05')).toBeVisible({
      timeout: 10_000,
    });
    expect(errors).toEqual([]);
  });

  test('Full order lifecycle: Customer Web Takeaway -> QRIS -> Flutter KDS -> SSE real-time updates -> Completed', async ({
    context,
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

    await customerPage.getByRole('button', { name: /Lanjut Bayar QRIS/i }).click();

    // 3. Payment Modal -> Simulate QRIS Webhook
    await expect(customerPage.getByText('QRIS Standar Pembayaran Nasional')).toBeVisible();
    await customerPage.getByRole('button', { name: /Simulasi Bayar Berhasil/i }).click();

    await expect(customerPage.getByText('Nomor Antrean Anda')).toBeVisible();
    await expect(customerPage.getByText(customerName)).toBeVisible();
    await expect(customerPage.getByText('Terhubung Real-Time (SSE)')).toBeVisible();
    await expectActiveOrderStep(customerPage, 'Lunas');

    // 4. The KDS link must require staff authentication.
    await loginStaff(kdsPage, 'kds', process.env.KITCHEN_USERNAME ?? 'kitchen1',
      process.env.KITCHEN_PASSWORD ?? 'admin123');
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

  test('Cashier confirms a guest order, restores the session and signs out', async ({page, request}) => {
    const response = await request.post('http://127.0.0.1:3001/api/v1/orders', {
      headers: { 'X-Order-Token': randomBytes(32).toString('hex'), 'Idempotency-Key': randomBytes(32).toString('hex') },
      data: {outletId: 1, orderType: 'TAKE_AWAY', customerName: 'PW_Cashier',
        items: [{menuItemId: 3, quantity: 1}]},
    });
    expect(response.status()).toBe(201);
    const {data: order} = await response.json();
    await loginStaff(page, 'cashier', process.env.CASHIER_USERNAME ?? 'cashier1',
      process.env.CASHIER_PASSWORD ?? 'admin123');
    await expect(flutterByLabelOrText(page, 'Dashboard Kasir')).toBeVisible();
    await expect(flutterByLabelOrText(page, order.id.substring(0, 8).toUpperCase())).toBeVisible();
    await page.getByRole('button', {name: 'Terima pembayaran'}).first().click();
    const tender = page.getByRole('textbox', {name: 'Uang diterima (Rp)'});
    await tender.click();
    await tender.pressSequentially(String(order.total), {delay: 40});
    await expect(flutterByLabelOrText(page, 'Kembalian Rp 0')).toBeVisible();
    const paid = page.waitForResponse(r => r.url().endsWith('/orders/' + order.id + '/payment/cash'));
    await page.getByRole('button', {name: 'Konfirmasi lunas'}).click();
    expect((await paid).status()).toBe(200);
    await page.reload();
    await ensureFlutterSemantics(page, 'Dashboard Kasir');
    await page.getByRole('button', {name: 'Keluar'}).click();
    await expect(flutterByLabelOrText(page, 'Masuk Akun')).toBeVisible();
    await page.reload();
    await ensureFlutterSemantics(page, 'Masuk Akun');
  });

  test('Admin can open the kitchen and cashier dashboards', async ({page}) => {
    await loginStaff(page, 'admin', process.env.ADMIN_USERNAME ?? 'admin',
      process.env.ADMIN_PASSWORD ?? 'admin123');
    await expect(flutterByLabelOrText(page, 'Dashboard Admin')).toBeVisible();
    await flutterByLabelOrText(page, 'Buka Kasir').click();
    await expect(flutterByLabelOrText(page, 'Dashboard Kasir')).toBeVisible();
    await page.getByRole('button', {name: 'Dashboard Admin'}).click();
    await flutterByLabelOrText(page, 'Layar Dapur').click();
    await expect(flutterByLabelOrText(page, 'Layar Dapur (KDS)')).toBeVisible();
    await page.getByRole('button', {name: 'Keluar'}).click();
    await expect(flutterByLabelOrText(page, 'Masuk Akun')).toBeVisible();
  });
});
