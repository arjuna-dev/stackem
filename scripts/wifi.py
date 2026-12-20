"""Share the game port on a Mac's private WiFi network."""
import argparse
import ipaddress
import os
from pathlib import Path
import secrets
import subprocess
import time
import urllib.request

ROOT = Path(__file__).resolve().parents[1]


def private_address(value):
    address = ipaddress.ip_address(value)
    if not any(address in ipaddress.ip_network(net) for net in
               ("10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16")):
        raise ValueError("Use a private IPv4 address on your home WiFi.")
    return str(address)


def wifi_address():
    ports = subprocess.check_output(["networksetup", "-listallhardwareports"], text=True)
    for block in ports.split("\n\n"):
        if "Hardware Port: Wi-Fi" in block:
            device = block.split("Device: ")[1].splitlines()[0]
            result = subprocess.run(["ipconfig", "getifaddr", device], capture_output=True, text=True)
            if result.returncode == 0:
                return private_address(result.stdout.strip())
    raise ValueError("Connect to WiFi or supply the host address with --ip.")


def setup_env():
    path = ROOT / ".env"
    if path.exists():
        return
    with path.open("x", opener=lambda name, flags: os.open(name, flags, 0o600)) as output:
        for line in (ROOT / ".env.example").read_text().splitlines():
            key, _, value = line.partition("=")
            if value.startswith("replace-"):
                line = key + "=" + secrets.token_hex(32)
            print(line, file=output)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--local", action="store_true", help="Stop sharing and keep playing locally")
    mode.add_argument("--ip", type=private_address)
    args = parser.parse_args()
    command = ["docker", "compose", "-f", "docker-compose.yml"]
    ip = "127.0.0.1"
    if not args.local:
        try:
            ip = args.ip or wifi_address()
        except ValueError as error:
            parser.error(str(error))
        command.extend(["-f", "compose.wifi.yml"])
    setup_env()
    subprocess.run(command + ["up", "-d", "--wait"], cwd=ROOT, check=True,
                   env=dict(os.environ, STACKEM_WIFI_IP=ip))
    url = f"http://{ip}:7350"
    client = urllib.request.build_opener(urllib.request.ProxyHandler({}))
    for _ in range(15):
        try:
            with client.open(url + "/healthcheck", timeout=2) as response:
                if response.status == 200:
                    print("Local play only" if args.local else "Enter this in Settings on both Macs")
                    print(url)
                    return
        except OSError:
            pass
        time.sleep(1)
    raise SystemExit(f"Cannot reach {url}. Check Docker Desktop and run docker compose logs nakama.")


if __name__ == "__main__":
    main()
