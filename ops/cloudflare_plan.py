"""Render local tunnel and zone rule inputs offline. No credentials or API calls."""

import argparse
import json
from pathlib import Path
import re
import uuid


def plan(host, tunnel, credentials_file, ca_file=None):
    host = host.lower()
    if (len(host) > 253 or len(host.split(".")) < 3 or
            not all(re.fullmatch(r"[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?", part)
                    for part in host.split("."))):
        raise ValueError("Supply a dedicated API subdomain")
    origin = {"originServerName": host, "noTLSVerify": False, "connectTimeout": "5s"}
    if ca_file:
        origin["caPool"] = str(ca_file.resolve())
    config = {
        "tunnel": str(uuid.UUID(tunnel)),
        "credentials-file": str(credentials_file.resolve()),
        "ingress": [
            {"hostname": host, "path": "^/api/v1/.*", "service": "https://127.0.0.1:8080",
             "originRequest": origin},
            {"service": "http_status:404"},
        ],
    }
    scope = f'(http.host eq "{host}")'
    rules = {
        "http_request_firewall_custom": {
            "description": f"QR Order - restrict {host} to HTTPS API requests",
            "action": "block",
            "expression": scope + ' and (not ssl or not starts_with(http.request.uri.path, "/api/v1/")'
                          ' or not http.request.method in {"GET" "POST" "PATCH" "OPTIONS"}'
                          ' or (http.request.uri.path eq "/api/v1/payments/webhook"'
                          ' and http.request.method ne "POST"))',
        },
        "http_request_cache_settings": {
            "description": f"QR Order - bypass API cache on {host}",
            "action": "set_cache_settings",
            "action_parameters": {"cache": False},
            "expression": scope,
        },
    }
    return config, rules


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("host")
    parser.add_argument("tunnel_id")
    parser.add_argument("credentials_file", type=Path)
    parser.add_argument("--ca-file", type=Path)
    parser.add_argument("--out", type=Path, default=Path(__file__).parent / "private")
    args = parser.parse_args()
    config, rules = plan(args.host, args.tunnel_id, args.credentials_file, args.ca_file)
    args.out.mkdir(parents=True, exist_ok=True)
    # JSON is also valid YAML. Keep the output independent of third-party packages.
    for name, data in [("config.yml", config), ("rules.json", rules)]:
        with (args.out / name).open("x", encoding="utf-8") as output:
            json.dump(data, output, indent=2)
