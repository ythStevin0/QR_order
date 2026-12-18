"""Custom-format PostgreSQL archive and isolated restore verification via Podman."""

import argparse
import hashlib
import os
from pathlib import Path
import re
import secrets
import subprocess
import time


def podman(*args, **kwargs):
    return subprocess.run(["podman", *args], check=True, stderr=subprocess.DEVNULL,
                          timeout=kwargs.pop("timeout", 600), **kwargs)


def checksum(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def backup(path, container, user, database):
    if not all(re.fullmatch(r"[a-zA-Z0-9_][a-zA-Z0-9_.-]*", name)
               for name in (container, user, database)):
        raise ValueError("Expected simple container, role and database names")
    digest = Path(str(path) + ".sha256")
    if digest.exists():
        raise FileExistsError("Choose a fresh backup name")
    with os.fdopen(os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), "wb") as archive:
        podman("exec", container, "pg_dump", "-w", "-U", user, "-Fc", "-d", database, stdout=archive)
        archive.flush()
        os.fsync(archive.fileno())
    with digest.open("x", encoding="ascii") as out:
        out.write(checksum(path) + "\n")


def verify(path):
    if checksum(path) != Path(str(path) + ".sha256").read_text(encoding="ascii").strip():
        raise ValueError("Backup checksum mismatch")
    # Never restore to a supplied host or the source database.
    env = dict(os.environ, POSTGRES_PASSWORD=secrets.token_hex(32))
    cid = podman("run", "-d", "--rm", "--pull=never", "--network=none",
                 "-e", "POSTGRES_PASSWORD", "docker.io/library/postgres:16-alpine",
                 env=env, stdout=subprocess.PIPE).stdout.decode().strip()
    if not re.fullmatch("[a-f0-9]{64}", cid):
        raise RuntimeError("Missing recovery container ID")
    try:
        for _ in range(45):
            try:
                podman("exec", cid, "pg_isready", "-h", "127.0.0.1", "-U", "postgres",
                       stdout=subprocess.DEVNULL, timeout=10)
                break
            except subprocess.CalledProcessError:
                time.sleep(1)
        else:
            raise TimeoutError("Temporary database unavailable")
        with path.open("rb") as archive:
            podman("exec", "-i", cid, "pg_restore", "-U", "postgres", "-d", "postgres",
                   "--single-transaction", "--no-owner", "--no-privileges", stdin=archive)
        sql = """SELECT EXISTS(SELECT FROM public.flyway_schema_history WHERE version='13' AND success)
                    AND to_regclass('public.ux_payment_paid_order') IS NOT NULL
                    AND NOT EXISTS(SELECT order_id FROM public.payment WHERE status='PAID'
                                   GROUP BY order_id HAVING count(*)>1)
                    AND NOT EXISTS(SELECT FROM public.payment p LEFT JOIN public.orders o ON o.id=p.order_id
                                   WHERE o.id IS NULL)"""
        result = podman("exec", cid, "psql", "-XAt", "-U", "postgres", "-d", "postgres",
                        "-c", sql, stdout=subprocess.PIPE)
        if result.stdout.strip() != b"t":
            raise RuntimeError("Restore integrity checks failed")
        print("DRILL restore verified")
    finally:
        podman("stop", "--time", "2", cid, stdout=subprocess.DEVNULL)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("action", choices=["backup", "verify"])
    parser.add_argument("archive", type=Path)
    parser.add_argument("--container", default="qrorder-postgres")
    parser.add_argument("--user", default="qrorder")
    parser.add_argument("--database", default="qrorder")
    args = parser.parse_args()
    if args.action == "backup":
        backup(args.archive, args.container, args.user, args.database)
    else:
        verify(args.archive)
