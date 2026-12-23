#!/usr/bin/env python3
import json
import secrets
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path


BASE_URL = sys.argv[1].rstrip("/")
SETUP_TOKEN = sys.argv[2]
BESZEL_PASSWORD_FILE = Path(sys.argv[3])


def request(method, path, body=None, token=None, task=None, text=False):
    headers = {"Content-Type": "application/json"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    if task:
        headers["X-Stone-Task"] = task
    data = None if body is None else json.dumps(body).encode()
    req = urllib.request.Request(
        BASE_URL + path, data=data, headers=headers, method=method
    )
    try:
        with urllib.request.urlopen(req, timeout=20) as response:
            raw = response.read()
            if text:
                return response.status, raw.decode()
            return response.status, json.loads(raw) if raw else None
    except urllib.error.HTTPError as error:
        raw = error.read().decode(errors="replace")
        try:
            detail = json.loads(raw)
        except json.JSONDecodeError:
            detail = raw[:300]
        raise RuntimeError(f"{method} {path} returned {error.code}: {detail}") from None


def wait_until(description, probe, timeout=90, interval=2):
    deadline = time.monotonic() + timeout
    last_error = None
    while time.monotonic() < deadline:
        try:
            result = probe()
            if result:
                return result
        except Exception as error:
            last_error = error
        time.sleep(interval)
    suffix = f": {last_error}" if last_error else ""
    raise RuntimeError(f"Timed out waiting for {description}{suffix}")


def stone_ready():
    try:
        status, _ = request("GET", "/v1/setup/status")
        return status == 200
    except Exception:
        return False


wait_until("Stone", stone_ready)
_, page = request("GET", "/", text=True)
if "基石" not in page:
    raise RuntimeError("The web root is not the Stone user interface")

admin_password = secrets.token_urlsafe(32)
_, initialized = request(
    "POST",
    "/v1/auth/init",
    {
        "username": "admin",
        "password": admin_password,
        "setup_token": SETUP_TOKEN,
    },
)
session_token = initialized["token"]

wait_until(
    "Stone administrator initialization",
    lambda: (
        value
        if (value := request("GET", "/v1/setup/status", token=session_token)[1]).get(
            "admin_configured"
        )
        else None
    ),
)

_, task = request(
    "POST",
    "/v1/ops-tasks",
    {
        "title": "验证容器内监控",
        "goal": "验证 Stone 可读取当前 Docker 容器的真实资源数据",
    },
    token=session_token,
)
task_id = task["id"]

request(
    "POST",
    "/v1/monitor/sources",
    {
        "name": "Docker · docker.592059.xyz",
        "url": "http://127.0.0.1:8090",
        "identity": "stone-monitor@stone.local",
        "password": BESZEL_PASSWORD_FILE.read_text().strip(),
    },
    token=session_token,
    task=task_id,
)


def live_monitor_data():
    _, monitor = request("GET", "/v1/monitor", token=session_token, task=task_id)
    systems = monitor.get("systems") or []
    if systems and systems[0].get("status") == "up":
        if isinstance(systems[0].get("cpu"), (int, float)):
            return systems[0]
    return None


system = wait_until("live Beszel metrics", live_monitor_data, timeout=120)
if not isinstance(system.get("mem_pct"), (int, float)):
    raise RuntimeError("Beszel did not return memory metrics")
if not isinstance(system.get("disk_pct"), (int, float)):
    raise RuntimeError("Beszel did not return disk metrics")

_, detail = request(
    "GET",
    f"/v1/monitor/system?range=1h&system={system['id']}",
    token=session_token,
    task=task_id,
)
history = detail.get("history") or []
if not history:
    raise RuntimeError("Beszel did not return disk history")
latest = history[-1]
if abs(latest.get("disk_total", 0) - 15.0) > 0.02:
    raise RuntimeError(
        f"Expected the configured 15 GiB volume quota, got {latest.get('disk_total')} GiB"
    )
if not 0 < latest.get("disk_used", 0) < latest["disk_total"]:
    raise RuntimeError(
        f"Expected allocated usage inside the quota, got {latest.get('disk_used')} GiB"
    )
if abs(latest.get("swap_total", 0) - 0.25) > 0.02:
    raise RuntimeError(
        f"Expected the configured 256 MiB swap limit, got {latest.get('swap_total')} GiB"
    )
if not 0 <= latest.get("swap_used", -1) <= latest["swap_total"]:
    raise RuntimeError(
        f"Expected cgroup-scoped swap usage, got {latest.get('swap_used')} GiB"
    )

request(
    "POST",
    f"/v1/ops-tasks/{task_id}/complete",
    {
        "summary": (
            "容器内 Beszel 已自动接入。Stone 读取到当前实例的实时 CPU、内存、"
            "磁盘、网络与运行时间数据。"
        )
    },
    token=session_token,
    task=task_id,
)

print(
    json.dumps(
        {
            "stone": "ok",
            "admin_initialized": True,
            "monitor_status": system["status"],
            "monitor_system": system["name"],
            "agent_version": system.get("agent_version"),
            "cpu_percent": system["cpu"],
            "memory_percent": system["mem_pct"],
            "disk_percent": system["disk_pct"],
            "disk_used_gib": latest["disk_used"],
            "disk_total_gib": latest["disk_total"],
            "swap_used_gib": latest["swap_used"],
            "swap_total_gib": latest["swap_total"],
        },
        ensure_ascii=False,
    )
)
