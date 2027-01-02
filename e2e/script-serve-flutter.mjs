import http from 'node:http';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { execFile } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const phoneLan = process.env.QR_PHONE_LAN === '1';
const rootDir = path.resolve(__dirname, phoneLan ? '../mobile/build/web-lan' : '../mobile/build/web');
const port = Number(process.env.PORT || 3001);
const backendHost = process.env.BACKEND_HOST || '127.0.0.1';
const backendPort = Number(process.env.BACKEND_PORT || 8080);

function detectLanIp() {
  const interfaces = os.networkInterfaces();
  const candidates = [];
  for (const [name, list] of Object.entries(interfaces)) {
    if (!list) continue;
    const lowerName = name.toLowerCase();
    const isVirtual =
      lowerName.includes('wsl') ||
      lowerName.includes('vethernet') ||
      lowerName.includes('docker') ||
      lowerName.includes('podman') ||
      lowerName.includes('vmware') ||
      lowerName.includes('virtualbox');
    if (isVirtual) continue;

    for (const addr of list) {
      if (addr.family === 'IPv4' && !addr.internal &&
          /^(10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.)/.test(addr.address)) {
        candidates.push({
          ip: addr.address,
          score:
            (lowerName.includes('wi-fi') || lowerName.includes('wlan') ? 50 : 0) +
            (addr.address.startsWith('192.168.') ? 20 : 0),
        });
      }
    }
  }
  candidates.sort((a, b) => b.score - a.score);
  return candidates.length > 0 ? candidates[0].ip : '127.0.0.1';
}

const MIME_TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'application/javascript; charset=utf-8',
  '.mjs': 'application/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.wasm': 'application/wasm',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.svg': 'image/svg+xml',
  '.ico': 'image/x-icon',
  '.ttf': 'font/ttf',
  '.otf': 'font/otf',
  '.woff': 'font/woff',
  '.woff2': 'font/woff2',
};

const lanIp = phoneLan ? detectLanIp() : '127.0.0.1';
function handleRequest(req, res) {
  const rawUrl = req.url || '/';
  // Only the laptop needs the staff API and QR image decoder over the local network.
  if (phoneLan && req.socket.localAddress !== '127.0.0.1') {
    const route = rawUrl.split('?')[0];
    const guestRead = req.method === 'GET' &&
      /^\/api\/v1\/(outlets\/\d+(\/(menu|promotions|tables(\/\d+)?))?|orders\/[a-f0-9-]+(\/stream)?)$/.test(route);
    const guestWrite = req.method === 'POST' &&
      /^\/api\/v1\/(orders(\/quote|\/[a-f0-9-]+\/payment)?|outlets\/\d+\/tables\/[A-Za-z0-9_-]+\/open)$/.test(route);
    if (route.startsWith('/__') || (route.startsWith('/api/') && !guestRead && !guestWrite)) {
      res.writeHead(403);
      res.end('Use the laptop for staff access.');
      return;
    }
  }

  // 1. Helper endpoint so the PC QR panel auto-fills the real Wi-Fi LAN IP
  if (rawUrl.startsWith('/__lan_info')) {
    const body = JSON.stringify({
      lanIp,
      port,
      lanOrigin: `http://${lanIp}:${port}`,
    });
    res.writeHead(200, {
      'Content-Type': 'application/json; charset=utf-8',
      'Access-Control-Allow-Origin': '*',
      'Cache-Control': 'no-store',
    });
    res.end(body);
    return;
  }

  // 1b. Server-side QR image decoder fallback (for iOS Safari & Windows Desktop Chrome)
  if (rawUrl.startsWith('/__decode_qr') && req.method === 'POST') {
    let rawBody = '';
    req.on('data', (chunk) => {
      if (rawBody.length < 10 * 1024 * 1024) rawBody += chunk;
    });
    req.on('end', () => {
      try {
        const parsed = JSON.parse(rawBody || '{}');
        const b64 = String(parsed.image || '').replace(/^data:image\/[a-zA-Z0-9+.-]+;base64,/, '');
        if (!b64) {
          res.writeHead(200, { 'Content-Type': 'application/json' });
          res.end(JSON.stringify({ codes: [] }));
          return;
        }
        const tmpFile = path.join(os.tmpdir(), `qr_decode_${Date.now()}_${Math.random().toString(36).slice(2)}.png`);
        fs.writeFileSync(tmpFile, Buffer.from(b64, 'base64'));
        const pyScript = [
          'import sys, json, cv2',
          'img = cv2.imread(sys.argv[1])',
          'det = cv2.QRCodeDetector()',
          'codes = []',
          'if img is not None:',
          '    v, _, _ = det.detectAndDecode(img)',
          '    if v: codes.append(v)',
          '    else:',
          '        ok, vals, _, _ = det.detectAndDecodeMulti(img)',
          '        if ok: codes = [x for x in vals if x]',
          'print(json.dumps(codes))',
        ].join('\n');
        execFile('python', ['-c', pyScript, tmpFile], { timeout: 5000 }, (err, stdout) => {
          try { fs.unlinkSync(tmpFile); } catch {}
          let codes = [];
          if (!err && stdout) {
            try { codes = JSON.parse(stdout.trim()); } catch {}
          }
          res.writeHead(200, {
            'Content-Type': 'application/json; charset=utf-8',
            'Access-Control-Allow-Origin': '*',
          });
          res.end(JSON.stringify({ codes }));
        });
      } catch {
        res.writeHead(200, { 'Content-Type': 'application/json' });
        res.end(JSON.stringify({ codes: [] }));
      }
    });
    return;
  }

  // 2. Reverse-proxy /api/* directly to Spring Boot (:8080) so phones on Wi-Fi
  //    only need port 3001 and never hit localhost/CORS issues.
  if (rawUrl.startsWith('/api/')) {
    const proxyReq = http.request(
      {
        hostname: backendHost,
        port: backendPort,
        path: rawUrl,
        method: req.method,
        headers: {
          ...req.headers,
          // Preserve the browser-facing host for same-origin requests over LAN.
          host: req.headers.host || `${backendHost}:${backendPort}`,
        },
      },
      (proxyRes) => {
        res.writeHead(proxyRes.statusCode || 502, proxyRes.headers);
        proxyRes.pipe(res);
      }
    );
    proxyReq.on('error', (err) => {
      if (!res.headersSent) {
        res.writeHead(502, { 'Content-Type': 'application/json; charset=utf-8' });
      }
      res.end(
        JSON.stringify({
          message: `Backend Spring Boot (${backendHost}:${backendPort}) belum aktif: ${err.message}`,
        })
      );
    });
    req.pipe(proxyReq);
    return;
  }

  // 3. Serve Flutter Web static bundle with SPA fallback for /o/:outletId/meja/:table
  const urlPath = rawUrl.split('?')[0];
  let filePath = path.join(rootDir, urlPath === '/' ? 'index.html' : urlPath);

  if (filePath !== rootDir && !filePath.startsWith(rootDir + path.sep)) {
    res.writeHead(403);
    res.end('Forbidden');
    return;
  }

  if (!fs.existsSync(filePath) || fs.statSync(filePath).isDirectory()) {
    filePath = path.join(rootDir, 'index.html');
  }

  const ext = path.extname(filePath).toLowerCase();
  res.writeHead(200, {
    'Content-Type': MIME_TYPES[ext] || 'application/octet-stream',
    'Cache-Control': 'no-cache',
  });
  fs.createReadStream(filePath).pipe(res);
}

if (phoneLan && lanIp !== '127.0.0.1') {
  http.createServer(handleRequest).listen(port, lanIp);
}
http.createServer(handleRequest).listen(port, '127.0.0.1', () => {
  if (phoneLan) return; // The launcher prints the verified links after its API check.
  console.log(`Flutter Web + API Proxy listening on:`);
  console.log(`  - Local PC        : http://127.0.0.1:${port}`);
  console.log(`  - Panel QR Meja   : http://127.0.0.1:${port}/?screen=qr`);
  console.log(`  - Layar Dapur KDS : http://127.0.0.1:${port}/?screen=kds`);
});
