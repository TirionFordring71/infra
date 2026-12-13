#!/usr/bin/env python3
"""
Внешний контроллер горизонтального масштабирования (Auto-Scaler) по метрике CPU
для пула серверов приложений в Cloud.ru Evolution (OpenStack API / Terraform).
"""

import argparse
import json
import os
import re
import subprocess
import sys
import time
import urllib.error
import urllib.request


def parse_tfvars(tfvars_path: str) -> dict:
    """Читает креды доступа из terraform.tfvars."""
    data = {}
    if not os.path.exists(tfvars_path):
        return data
    with open(tfvars_path, "r", encoding="utf-8") as f:
        for line in f:
            match = re.match(r'^\s*([a-zA-Z0-9_]+)\s*=\s*"([^"]*)"', line)
            if match:
                data[match.group(1)] = match.group(2)
    return data


def get_cpu_usage(metrics_url: str, prev_idle: float, prev_total: float):
    """Считывает node_cpu_seconds_total с Node Exporter и считает % загрузки CPU."""
    req = urllib.request.urlopen(metrics_url, timeout=5)
    body = req.read().decode("utf-8")

    idle = 0.0
    total = 0.0
    for line in body.splitlines():
        if line.startswith("node_cpu_seconds_total{"):
            parts = line.split()
            if len(parts) == 2:
                val = float(parts[1])
                total += val
                if 'mode="idle"' in line:
                    idle += val

    if prev_total == 0.0:
        return None, idle, total

    diff_idle = idle - prev_idle
    diff_total = total - prev_total
    if not (diff_total > 0):
        return 0.0, idle, total

    usage = (1.0 - (diff_idle / diff_total)) * 100.0
    return round(max(0.0, min(100.0, usage)), 2), idle, total


def openstack_auth(auth_url: str, access_key: str, secret_key: str, project_id: str):
    """Получает токен OpenStack Keystone и эндпоинт Nova Compute API."""
    payload = {
        "auth": {
            "identity": {
                "methods": ["password"],
                "password": {
                    "user": {
                        "name": access_key,
                        "domain": {"id": "Default"},
                        "password": secret_key,
                    }
                },
            },
            "scope": {
                "project": {
                    "id": project_id,
                    "domain": {"id": "Default"},
                }
            },
        }
    }
    req = urllib.request.Request(
        f"{auth_url.rstrip('/')}/auth/tokens",
        data=json.dumps(payload).encode("utf-8"),
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=10) as resp:
        token = resp.headers.get("X-Subject-Token")
        catalog = json.loads(resp.read().decode("utf-8"))["token"]["catalog"]

    compute_url = None
    for svc in catalog:
        if svc.get("type") == "compute":
            for ep in svc.get("endpoints", []):
                if ep.get("interface") == "public":
                    compute_url = ep["url"]
                    break
    return token, compute_url


def find_server_id(compute_url: str, token: str, server_name: str) -> str:
    """Находит UUID виртуальной машины по имени."""
    req = urllib.request.Request(
        f"{compute_url.rstrip('/')}/servers?name={server_name}",
        headers={"X-Auth-Token": token},
    )
    with urllib.request.urlopen(req, timeout=10) as resp:
        servers = json.loads(resp.read().decode("utf-8")).get("servers", [])
    for srv in servers:
        if srv.get("name") == server_name:
            return srv["id"]
    raise RuntimeError(f"Сервер '{server_name}' не найден в Cloud.ru Evolution")


def server_power_action(compute_url: str, token: str, server_id: str, action: str):
    """Отправляет команду os-start или os-stop в Nova Compute API."""
    body = {"os-start": None} if action == "start" else {"os-stop": None}
    req = urllib.request.Request(
        f"{compute_url.rstrip('/')}/servers/{server_id}/action",
        data=json.dumps(body).encode("utf-8"),
        headers={
            "X-Auth-Token": token,
            "Content-Type": "application/json",
        },
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=15) as resp:
        return resp.status


def main():
    parser = argparse.ArgumentParser(description="CPU Auto-Scaler для пула Tornado App")
    parser.add_argument("--metrics-url", default="http://10.0.0.14:9100/metrics", help="URL Node Exporter")
    parser.add_argument("--scale-out-threshold", type=float, default=15.0, help="Порог CPU (%) для добавления ноды")
    parser.add_argument("--scale-in-threshold", type=float, default=5.0, help="Порог CPU (%) для уменьшения нод")
    parser.add_argument("--interval", type=int, default=5, help="Интервал опроса метрик (сек)")
    parser.add_argument("--mode", choices=["api", "terraform", "ssh"], default="api", help="Режим управления нодой")
    parser.add_argument("--target-node", default="app-server-2")
    parser.add_argument("--target-ip", default="10.0.0.15", help="Имя резервной ноды")
    parser.add_argument("--tfvars", default="terraform.tfvars", help="Путь к terraform.tfvars")
    args = parser.parse_args()

    print("=== ЗАПУСК КОНТРОЛЛЕРА АВТОМАСШТАБИРОВАНИЯ ПО CPU ===")
    print(f"Источник метрик: {args.metrics_url}")
    print(f"Порог Scale-Out: > {args.scale_out_threshold}% | Порог Scale-In: < {args.scale_in_threshold}%")
    print(f"Режим оркестрации: {args.mode} (целевая нода: {args.target_node})\n")

    token = None
    compute_url = None
    server_id = None

    if args.mode == "api":
        creds = parse_tfvars(args.tfvars)
        access_key = os.getenv("CLOUD_RU_ACCESS_KEY", creds.get("cloud_ru_access_key", ""))
        secret_key = os.getenv("CLOUD_RU_SECRET_KEY", creds.get("cloud_ru_secret_key", ""))
        project_id = os.getenv("CLOUD_RU_PROJECT_ID", "edc0ccd2-6353-4f28-aba9-04921f3c63e3")
        auth_url = "https://iam.ru-moscow-1.hc.sbercloud.ru/v3"

        if not access_key or not secret_key:
            print("ERROR: Не найдены ключи доступа cloud_ru_access_key / cloud_ru_secret_key!")
            sys.exit(1)

        token, compute_url = openstack_auth(auth_url, access_key, secret_key, project_id)
        server_id = find_server_id(compute_url, token, args.target_node)
        print(f"Подключение к Cloud.ru API успешно. ID ноды {args.target_node}: {server_id}\n")

    scaled_out = False
    low_cpu_streak = 0
    prev_idle = 0.0
    prev_total = 0.0

    while True:
        ts = time.strftime("%H:%M:%S")
        try:
            cpu_pct, prev_idle, prev_total = get_cpu_usage(args.metrics_url, prev_idle, prev_total)
            if cpu_pct is None:
                print(f"[{ts}] Сбор базовой точки метрик CPU...")
                time.sleep(args.interval)
                continue

            active_nodes = 2 if scaled_out else 1
            print(f"[{ts}] CPU load: {cpu_pct:5.2f}% | Active nodes: {active_nodes}")

            if not scaled_out and cpu_pct > args.scale_out_threshold:
                print(f"[{ts}] ALERT: CPU ({cpu_pct}%) превысил порог {args.scale_out_threshold}%! Запуск Scale-Out...")
                if args.mode == "api":
                    status = server_power_action(compute_url, token, server_id, "start")
                    print(f"[{ts}] SCALE-OUT OK: Отправлена команда старта {args.target_node} (HTTP {status}).")
                elif args.mode == "ssh":
                    subprocess.run(["ssh", "-o", "StrictHostKeyChecking=no", f"ubuntu@{args.target_ip}", "sudo /usr/local/bin/app_init.sh"], check=True)
                    print(f"[{ts}] SCALE-OUT OK: Нода {args.target_node} ({args.target_ip}) инициализирована из Consul KV.")
                else:
                    subprocess.run(["terraform", "apply", "-auto-approve", "-var=app_server_count=2"], check=True)
                    print(f"[{ts}] SCALE-OUT OK: Terraform применил app_server_count=2.")
                scaled_out = True
                low_cpu_streak = 0

            elif scaled_out and cpu_pct < args.scale_in_threshold:
                low_cpu_streak += 1
                if low_cpu_streak >= 6:  # 30 секунд стабильно низкой нагрузки
                    print(f"[{ts}] INFO: Нагрузка CPU стабильно низкая (< {args.scale_in_threshold}%). Запуск Scale-In...")
                    if args.mode == "api":
                        status = server_power_action(compute_url, token, server_id, "stop")
                        print(f"[{ts}] SCALE-IN OK: Отправлена команда остановки {args.target_node} (HTTP {status}).")
                    elif args.mode == "ssh":
                        subprocess.run(["ssh", "-o", "StrictHostKeyChecking=no", f"ubuntu@{args.target_ip}", "sudo docker rm -f tornado-app consul-agent node-exporter"], check=True)
                        print(f"[{ts}] SCALE-IN OK: Нода {args.target_node} ({args.target_ip}) выведена из пула.")
                    else:
                        subprocess.run(["terraform", "apply", "-auto-approve", "-var=app_server_count=1"], check=True)
                        print(f"[{ts}] SCALE-IN OK: Terraform вернул app_server_count=1.")
                    scaled_out = False
                    low_cpu_streak = 0
            else:
                low_cpu_streak = 0

        except Exception as exc:
            print(f"[{ts}] WARN: Ошибка опроса/оркестрации: {exc}")

        time.sleep(args.interval)


if __name__ == "__main__":
    main()
