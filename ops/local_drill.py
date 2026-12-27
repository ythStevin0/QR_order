"""Only invoked by backend/test-security.ps1 -Drill with disposable resources."""

from concurrent.futures import ThreadPoolExecutor
import http.client
import os
from pathlib import Path
import re
import secrets
import ssl
import subprocess
import sys
import tempfile
import time

from postgres_backup import backup, verify


def run_https(directory):
    env = os.environ.copy()
    env["SERVER_SSL_KEY_STORE_PASSWORD"] = secrets.token_hex(24)
    env["SPRING_DATASOURCE_PASSWORD"] = env["SPRING_DATA_REDIS_PASSWORD"] = env["QR_TEST_PASSWORD"]
    env["JWT_SECRET"] = secrets.token_hex(32)
    tools = Path(env["JAVA_HOME"]) / "bin"
    store = directory / "test.p12"
    ca = directory / "test.crt"
    common = ["-alias", "local", "-keystore", store, "-storetype", "PKCS12",
              "-storepass:env", "SERVER_SSL_KEY_STORE_PASSWORD"]
    subprocess.run([tools / "keytool.exe", "-genkeypair", *common, "-keyalg", "RSA",
                    "-dname", "CN=localhost", "-ext", "SAN=IP:127.0.0.1", "-validity", "1"],
                   env=env, check=True, timeout=30)
    subprocess.run([tools / "keytool.exe", "-exportcert", *common, "-rfc", "-file", ca],
                   env=env, check=True, timeout=30)
    context = ssl.create_default_context(cafile=str(ca))
    context.minimum_version = ssl.TLSVersion.TLSv1_2
    jar = max(Path("target").glob("qr-order-api-*.jar"), key=lambda f: f.stat().st_mtime)
    pg = int(env["QR_TEST_PG_PORT"])
    redis = int(env["QR_TEST_REDIS_PORT"])
    server = subprocess.Popen([tools / "java.exe", "-jar", jar, "--spring.profiles.active=local",
        "--app.qris.mode=DISABLED", "--server.address=127.0.0.1", "--server.port=18089",
        "--server.ssl.enabled=true", f"--server.ssl.key-store={store.as_uri()}",
        f"--spring.datasource.url=jdbc:postgresql://127.0.0.1:{pg}/qr_security_test",
        "--spring.datasource.username=qr_test", "--spring.data.redis.host=127.0.0.1",
        f"--spring.data.redis.port={redis}"], env=env, stdout=subprocess.DEVNULL)
    try:
        def connection():
            return http.client.HTTPSConnection("127.0.0.1", 18089, context=context, timeout=5)

        for _ in range(60):
            if server.poll() is not None:
                raise RuntimeError("Test API exited")
            probe = connection()
            try:
                probe.request("GET", "/actuator/health/readiness")
                if probe.getresponse().status == 200:
                    break
            except ConnectionRefusedError:
                pass
            finally:
                probe.close()
            time.sleep(1)
        else:
            raise TimeoutError("Test API not ready")

        def sample(_):
            client = connection()
            timings = []
            try:
                for _ in range(25):
                    start = time.monotonic()
                    client.request("GET", "/api/v1/outlets/1")
                    response = client.getresponse()
                    response.read()
                    if response.status != 200:
                        raise RuntimeError("Unexpected test response")
                    timings.append((time.monotonic() - start) * 1000)
                return timings
            finally:
                client.close()

        with ThreadPoolExecutor(max_workers=4) as pool:
            times = sorted(value for group in pool.map(sample, range(4)) for value in group)
        print(f"DRILL HTTPS requests={len(times)} concurrency=4 p95_ms={times[94]:.1f}")
    finally:
        server.terminate()
        server.wait(timeout=15)


if __name__ == "__main__":
    if not re.fullmatch("[a-f0-9]{64}", sys.argv[1]) or not os.environ.get("QR_TEST_PASSWORD"):
        raise SystemExit("Use backend/test-security.ps1 -Drill")
    with tempfile.TemporaryDirectory(dir=Path("target").resolve()) as tmp:
        folder = Path(tmp)
        archive = folder / "recovery.dump"
        backup(archive, sys.argv[1], "qr_test", "qr_security_test")
        verify(archive)
        run_https(folder)
