#!/usr/bin/env bash
# ============================================================
#  CTF OTAĞI #1 — ATLAS-01 (8/10)
#  Ubuntu Server 22.04 / 24.04 / 26.04 üçün quraşdırma skripti.
#
#  İSTİFADƏ:   sudo bash setup.sh
#
#  DİQQƏT: Bu fayl serverin quruluşunu və həll yolunu özündə saxlayır.
#  Oxumaq = özünü aldatmaq. Tapmaq sənin işindir.
# ============================================================
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
  echo "root kimi işlət: sudo bash setup.sh" >&2
  exit 1
fi

export DEBIAN_FRONTEND=noninteractive
log() { printf '[*] %s\n' "$*"; }

OPS_PASS='Atlas!Deploy#2026'

# ------------------------------------------------------------
# 1. Paketlər
# ------------------------------------------------------------
log "Paketlər quraşdırılır..."
apt-get update -qq
apt-get install -y -qq openssh-server cron sudo python3 >/dev/null
log "Paketlər hazırdır."

# ------------------------------------------------------------
# 1b. Köhnə lab / port yoxlaması (təmiz VM tövsiyə olunur)
# ------------------------------------------------------------
systemctl stop atlas-portal atlas-api 2>/dev/null || true

if [ -f /etc/cron.d/acme-backup ] || [ -f /var/www/html/config.php ] || id -u dev >/dev/null 2>&1; then
  echo "[!] Bu VM-də köhnə lab qalıqları var." >&2
  echo "    Əvvəlcə təmizlə: sudo bash reset-vm.sh" >&2
  exit 1
fi

for port in 80 8081; do
  if ss -ltnH "sport = :$port" 2>/dev/null | grep -q .; then
    echo "[!] Port $port artıq məşğuldur (köhnə servis?)." >&2
    echo "    Əvvəlcə təmizlə: sudo bash reset-vm.sh" >&2
    exit 1
  fi
done

# ------------------------------------------------------------
# 2. İstifadəçilər
# ------------------------------------------------------------
log "İstifadəçilər hazırlanır..."
getent group atlas >/dev/null || groupadd atlas
getent group ops >/dev/null || groupadd ops

if ! id -u ops >/dev/null 2>&1; then
  useradd -m -g ops -s /bin/bash ops
fi
usermod -aG atlas ops
echo "ops:${OPS_PASS}" | chpasswd

for u in svcweb svcapi; do
  getent group "$u" >/dev/null || groupadd --system "$u"
  if ! id -u "$u" >/dev/null 2>&1; then
    useradd --system --no-create-home --shell /usr/sbin/nologin -g "$u" "$u"
  fi
done

# ------------------------------------------------------------
# 3. Qovluqlar
# ------------------------------------------------------------
install -d -m 0755 /opt/atlas
install -d -m 0755 /opt/atlas/portal /opt/atlas/api
install -d -m 0775 -o root -g atlas /opt/atlas/lib

# ------------------------------------------------------------
# 4. Portal (public, port 80)
# ------------------------------------------------------------
cat > /opt/atlas/portal/app.py <<'PORTAL_PY'
#!/usr/bin/env python3
"""Atlas Logistics — public portal (v2.3)."""
import html
import os
import sys
import urllib.error
import urllib.parse
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

VERSION = "2.3"
BIND = os.environ.get("ATLAS_PORTAL_BIND", "0.0.0.0")
PORT = int(os.environ.get("ATLAS_PORTAL_PORT", "80"))

SHIPMENTS = {
    "AT-1001": {"customer": "N. Məmmədova", "origin": "Bakı", "destination": "Gəncə",
                "status": "Yoldadır", "eta": "2026-12-06"},
    "AT-1002": {"customer": "R. Əliyev", "origin": "Sumqayıt", "destination": "Bakı",
                "status": "Təhvil verildi", "eta": "2026-12-03"},
    "AT-1003": {"customer": "L. Həsənli", "origin": "Bakı", "destination": "Şəki",
                "status": "Gömrükdə", "eta": "2026-12-08"},
    "AT-1004": {"customer": "E. Quliyeva", "origin": "Mingəçevir", "destination": "Bakı",
                "status": "Yoldadır", "eta": "2026-12-05"},
}

BLOCKED_HOSTS = {"localhost", "atlas-int", "127.0.0.1", "0.0.0.0", "::1"}
BLOCKED_NETS = (
    "10.", "192.168.", "172.16.", "172.17.", "172.18.", "172.19.",
    "172.20.", "172.21.", "172.22.", "172.23.", "172.24.", "172.25.",
    "172.26.", "172.27.", "172.28.", "172.29.", "172.30.", "172.31.",
    "169.254.",
)

BASE_CSS = """
*{box-sizing:border-box}
body{margin:0;font-family:system-ui,-apple-system,'Segoe UI',sans-serif;background:#f4f6f8;color:#16232e}
header{background:#0a3d5c;color:#fff;padding:16px 32px;display:flex;gap:28px;align-items:center;flex-wrap:wrap}
header h1{font-size:17px;margin:0;letter-spacing:.6px}
header nav a{color:#cfe7f5;text-decoration:none;margin-right:18px;font-size:14px}
main{max-width:780px;margin:40px auto;padding:0 20px}
.card{background:#fff;border:1px solid #dde5ec;border-radius:10px;padding:26px;margin-bottom:22px;box-shadow:0 1px 2px rgba(16,42,67,.05)}
h2{margin-top:0;font-size:21px}
input[type=text],input[type=url]{width:100%;padding:10px;border:1px solid #c8d4de;border-radius:6px;font-size:14px;margin:6px 0}
button{background:#0a3d5c;color:#fff;border:0;padding:10px 18px;border-radius:6px;font-size:14px;cursor:pointer}
table{border-collapse:collapse;width:100%;font-size:14px}
td,th{text-align:left;padding:8px;border-bottom:1px solid #e6edf3;vertical-align:top}
pre{background:#f0f4f8;padding:14px;overflow:auto;font-size:12px;border:1px solid #dde5ec;border-radius:6px;max-height:480px}
footer{color:#6c7d8c;font-size:12px;text-align:center;padding:24px}
.small{font-size:13px;color:#5c6f7f}
.tag{display:inline-block;background:#e7f1f8;color:#0a3d5c;border-radius:20px;padding:2px 10px;font-size:12px}
"""

PORTAL_JS = """// Atlas Portal 2.3 — client helpers
// Partner sync runs against the integration service from inside the private
// network so partners never see our egress address.

// Integration service (loopback only): http://atlas-int:8081
// TODO(infra): replace direct calls with the public gateway once ready.

function trackShipment(ref) {
  window.location.href = '/track?ref=' + encodeURIComponent(ref);
}

function previewCarrier(endpoint) {
  window.location.href = '/partner/preview?endpoint=' + encodeURIComponent(endpoint);
}
"""


def esc(value):
    return html.escape(str(value), quote=True)


def outbound_blocked(url):
    if not isinstance(url, str) or not url.lower().startswith(("http://", "https://")):
        return True
    try:
        host = urllib.parse.urlsplit(url).hostname or ""
    except ValueError:
        return True
    host = host.lower().strip("[]")
    if host in BLOCKED_HOSTS:
        return True
    return host.startswith(BLOCKED_NETS)


def fetch_remote(url):
    req = urllib.request.Request(url, headers={"User-Agent": "AtlasPortal/" + VERSION})
    opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
    with opener.open(req, timeout=5) as resp:
        body = resp.read(65536).decode("utf-8", "replace")
        return resp.status, body


def layout(title, body):
    return (
        "<!doctype html><html lang='az'><head><meta charset='utf-8'>"
        "<meta name='viewport' content='width=device-width,initial-scale=1'>"
        "<title>" + esc(title) + " · Atlas Logistics</title>"
        "<style>" + BASE_CSS + "</style></head><body>"
        "<header><h1>ATLAS LOGISTICS</h1><nav>"
        "<a href='/'>Ana səhifə</a><a href='/track'>İzləmə</a>"
        "<a href='/partner'>Tərəfdaş API</a></nav></header>"
        "<main>" + body + "</main>"
        "<footer>Atlas Logistics · portal v" + VERSION + " · Bakı</footer>"
        "<script src='/static/portal.js'></script>"
        "</body></html>"
    )


class PortalHandler(BaseHTTPRequestHandler):
    server_version = "AtlasPortal/" + VERSION
    sys_version = ""

    def version_string(self):
        return "AtlasPortal/" + VERSION

    def log_message(self, fmt, *args):
        sys.stderr.write("%s - [%s] %s\n" % (self.address_string(), self.log_date_time_string(), fmt % args))

    def _send(self, code, body, ctype="text/html; charset=utf-8"):
        data = body.encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(data)

    def do_HEAD(self):
        self.do_GET()

    def do_GET(self):
        parsed = urllib.parse.urlsplit(self.path)
        path = parsed.path
        q = urllib.parse.parse_qs(parsed.query)

        if path == "/":
            body = (
                "<div class='card'><h2>Sifarişinizi izləyin</h2>"
                "<p>Yük qaiməsi nömrəsini daxil edin.</p>"
                "<form method='get' action='/track'>"
                "<input type='text' name='ref' placeholder='AT-1001' required>"
                "<button>İzlə</button></form></div>"
                "<div class='card'><h2>Tərəfdaş inteqrasiyası</h2>"
                "<p class='small'>Kuryer tərəfdaşları üçün API önizləmə aləti.</p>"
                "<p><a href='/partner'>Tərəfdaş API sandbox</a></p></div>"
            )
            self._send(200, layout("Ana səhifə", body))
            return

        if path == "/track":
            ref = (q.get("ref") or [""])[0].strip().upper()
            if not ref:
                body = (
                    "<div class='card'><h2>İzləmə</h2>"
                    "<form method='get' action='/track'>"
                    "<input type='text' name='ref' placeholder='AT-1001' required>"
                    "<button>İzlə</button></form></div>"
                )
                self._send(200, layout("İzləmə", body))
                return
            item = SHIPMENTS.get(ref)
            if not item:
                body = (
                    "<div class='card'><h2>Tapılmadı</h2>"
                    "<p><b>" + esc(ref) + "</b> üzrə qeyd yoxdur.</p>"
                    "<p class='small'>Nömrəni yoxlayın və ya dəstək ilə əlaqə saxlayın.</p></div>"
                )
                self._send(404, layout("Tapılmadı", body))
                return
            rows = "".join(
                "<tr><th>" + esc(k) + "</th><td>" + esc(v) + "</td></tr>"
                for k, v in (("Müştəri", item["customer"]), ("Göndərən", item["origin"]),
                             ("Təyinat", item["destination"]), ("Status", item["status"]),
                             ("Çatdırılma", item["eta"]))
            )
            body = (
                "<div class='card'><h2>Yük qaiməsi " + esc(ref) + "</h2>"
                "<table>" + rows + "</table>"
                "<p class='small'>Məlumat yenilənir: 2026-12-04 09:00</p></div>"
            )
            self._send(200, layout("İzləmə", body))
            return

        if path == "/partner":
            body = (
                "<div class='card'><h2>Tərəfdaş API — önizləmə</h2>"
                "<p class='small'>Kuryer tərəfdaşının endpoint-ini daxil edin. Portal cavabı "
                "sizin üçün gətirir və xam şəkildə göstərir.</p>"
                "<form method='get' action='/partner/preview'>"
                "<input type='url' name='endpoint' placeholder='https://partner.example.com/api/status' required>"
                "<button>Önizlə</button></form>"
                "<p class='small'>Yalnız http/https. Daxili ünvanlar outbound siyasəti ilə bloklanır.</p></div>"
            )
            self._send(200, layout("Tərəfdaş API", body))
            return

        if path == "/partner/preview":
            endpoint = (q.get("endpoint") or [""])[0].strip()
            if not endpoint:
                body = "<div class='card'><h2>Endpoint tələb olunur</h2><p><a href='/partner'>Geri</a></p></div>"
                self._send(400, layout("Xəta", body))
                return
            if outbound_blocked(endpoint):
                body = (
                    "<div class='card'><h2>Bloklandı</h2>"
                    "<p>Hədəf ünvan daxili şəbəkəyə aiddir — outbound siyasəti ilə bloklanıb.</p>"
                    "<p class='small'>Endpoint: " + esc(endpoint) + "</p></div>"
                )
                self._send(403, layout("Bloklandı", body))
                return
            try:
                status, remote = fetch_remote(endpoint)
                body = (
                    "<div class='card'><h2>Partner cavabı</h2>"
                    "<p>Endpoint: " + esc(endpoint) + " · HTTP " + esc(status) + "</p>"
                    "<pre>" + esc(remote) + "</pre>"
                    "<p><a href='/partner'>Yeni önizləmə</a></p></div>"
                )
                self._send(200, layout("Önizləmə", body))
            except Exception as exc:
                body = (
                    "<div class='card'><h2>Uğursuz önizləmə</h2>"
                    "<p>Endpoint: " + esc(endpoint) + "</p>"
                    "<pre>" + esc(type(exc).__name__ + ": " + str(exc)) + "</pre>"
                    "<p><a href='/partner'>Geri</a></p></div>"
                )
                self._send(502, layout("Xəta", body))
            return

        if path == "/static/portal.js":
            self._send(200, PORTAL_JS, "application/javascript; charset=utf-8")
            return

        if path == "/robots.txt":
            self._send(200, "User-agent: *\nDisallow: /admin\n", "text/plain; charset=utf-8")
            return

        if path == "/admin":
            self._send(403, layout("İcazə yoxdur", "<div class='card'><h2>403</h2><p>Bu səhifə yalnız daxili istifadə üçündür.</p></div>"))
            return

        if path == "/favicon.ico":
            self._send(204, "")
            return

        self._send(404, layout("Tapılmadı", "<div class='card'><h2>404</h2><p>Səhifə tapılmadı.</p></div>"))


def main():
    httpd = ThreadingHTTPServer((BIND, PORT), PortalHandler)
    httpd.daemon_threads = True
    print("atlas-portal listening on %s:%d" % (BIND, PORT), flush=True)
    httpd.serve_forever()


if __name__ == "__main__":
    main()
PORTAL_PY

chown -R svcweb:svcweb /opt/atlas/portal
find /opt/atlas/portal -type d -exec chmod 0755 {} +
find /opt/atlas/portal -type f -exec chmod 0644 {} +

# ------------------------------------------------------------
# 5. Daxili inteqrasiya servisi (yalnız loopback, port 8081)
# ------------------------------------------------------------
cat > /opt/atlas/api/app.py <<'API_PY'
#!/usr/bin/env python3
"""Atlas internal integration service (v2.3) — loopback only."""
import json
import os
import sys
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

VERSION = "2.3"
BIND = os.environ.get("ATLAS_API_BIND", "127.0.0.1")
PORT = int(os.environ.get("ATLAS_API_PORT", "8081"))
STARTED = time.time()

STAFF = [
    {
        "login": "ops",
        "name": "Operations deploy",
        "role": "deploy",
        "shell": "/bin/bash",
        "provisioned": "2026-11-18",
        "status": "active",
        "temp_password": "Atlas!Deploy#2026",
    }
]

ENDPOINTS = [
    {"path": "/health", "method": "GET", "desc": "liveness probe"},
    {"path": "/staff", "method": "GET", "desc": "staff provisioning records"},
    {"path": "/docs", "method": "GET", "desc": "this document"},
]


class ApiHandler(BaseHTTPRequestHandler):
    server_version = "AtlasInternalAPI/" + VERSION
    sys_version = ""

    def version_string(self):
        return "AtlasInternalAPI/" + VERSION

    def log_message(self, fmt, *args):
        sys.stderr.write("%s - [%s] %s\n" % (self.address_string(), self.log_date_time_string(), fmt % args))

    def _json(self, code, payload):
        data = json.dumps(payload, ensure_ascii=False, indent=2).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(data)

    def do_HEAD(self):
        self.do_GET()

    def do_GET(self):
        path = self.path.split("?", 1)[0]

        if path == "/":
            self._json(200, {
                "service": "atlas-int",
                "version": VERSION,
                "scope": "internal",
                "docs": "/docs",
            })
            return
        if path == "/docs":
            self._json(200, {"service": "atlas-int", "version": VERSION, "endpoints": ENDPOINTS})
            return
        if path == "/health":
            self._json(200, {"status": "ok", "uptime_seconds": int(time.time() - STARTED)})
            return
        if path == "/staff":
            self._json(200, {
                "count": len(STAFF),
                "staff": STAFF,
                "note": "provisioning records — internal use only",
            })
            return

        self._json(404, {"error": "not_found", "path": path})


def main():
    httpd = ThreadingHTTPServer((BIND, PORT), ApiHandler)
    httpd.daemon_threads = True
    print("atlas-api listening on %s:%d" % (BIND, PORT), flush=True)
    httpd.serve_forever()


if __name__ == "__main__":
    main()
API_PY

chown -R svcapi:svcapi /opt/atlas/api
find /opt/atlas/api -type d -exec chmod 0755 {} +
find /opt/atlas/api -type f -exec chmod 0644 {} +

# ------------------------------------------------------------
# 6. Root health probe + paylaşılan kitabxana
# ------------------------------------------------------------
cat > /opt/atlas/lib/atlas_checks.py <<'CHECKS_PY'
"""Atlas platform checks used by the root health probe."""
import os
import shutil


def _load():
    load = os.getloadavg()
    return {"load1": round(load[0], 2), "load5": round(load[1], 2), "load15": round(load[2], 2)}


def _disk(path="/"):
    usage = shutil.disk_usage(path)
    return {
        "total_gb": round(usage.total / 1024 ** 3, 1),
        "free_gb": round(usage.free / 1024 ** 3, 1),
        "used_percent": round(usage.used * 100 / usage.total, 1),
    }


def collect():
    return {
        "host": os.uname().nodename,
        "load": _load(),
        "disk": _disk("/"),
        "services": ["atlas-portal", "atlas-api"],
    }
CHECKS_PY

chown root:root /opt/atlas/lib/atlas_checks.py
chmod 0644 /opt/atlas/lib/atlas_checks.py
chown root:atlas /opt/atlas/lib
chmod 0775 /opt/atlas/lib

cat > /usr/local/sbin/atlas-health <<'HEALTH_PY'
#!/usr/bin/python3
"""Atlas platform health probe (root)."""
import json
import sys

sys.path.insert(0, "/opt/atlas/lib")
from atlas_checks import collect


def main():
    try:
        print(json.dumps(collect(), indent=2, default=str))
        return 0
    except Exception as exc:
        print(json.dumps({"ok": False, "error": str(exc)}))
        return 1


if __name__ == "__main__":
    sys.exit(main())
HEALTH_PY

chown root:root /usr/local/sbin/atlas-health
chmod 0755 /usr/local/sbin/atlas-health

# ------------------------------------------------------------
# 7. Sudo qaydası
# ------------------------------------------------------------
cat > /etc/sudoers.d/atlas-ops <<'SUDOERS'
ops ALL=(root) NOPASSWD: /usr/local/sbin/atlas-health
SUDOERS
chmod 0440 /etc/sudoers.d/atlas-ops
visudo -cf /etc/sudoers.d/atlas-ops >/dev/null

# ------------------------------------------------------------
# 8. Servislər
# ------------------------------------------------------------
cat > /etc/systemd/system/atlas-portal.service <<'UNIT_PORTAL'
[Unit]
Description=Atlas Logistics public portal
After=network.target

[Service]
User=svcweb
Group=svcweb
WorkingDirectory=/opt/atlas/portal
ExecStart=/usr/bin/python3 /opt/atlas/portal/app.py
Restart=on-failure
RestartSec=2
AmbientCapabilities=CAP_NET_BIND_SERVICE
CapabilityBoundingSet=CAP_NET_BIND_SERVICE

[Install]
WantedBy=multi-user.target
UNIT_PORTAL

cat > /etc/systemd/system/atlas-api.service <<'UNIT_API'
[Unit]
Description=Atlas internal integration service
After=network.target

[Service]
User=svcapi
Group=svcapi
WorkingDirectory=/opt/atlas/api
ExecStart=/usr/bin/python3 /opt/atlas/api/app.py
Restart=on-failure
RestartSec=2

[Install]
WantedBy=multi-user.target
UNIT_API

# ------------------------------------------------------------
# 9. Host adı, SSH, firewall
# ------------------------------------------------------------
if ! grep -qE '^[[:space:]]*127\.0\.0\.1[[:space:]]+atlas-int([[:space:]]|$)' /etc/hosts; then
  echo '127.0.0.1 atlas-int' >> /etc/hosts
fi

install -d -m 0755 /etc/ssh/sshd_config.d
cat > /etc/ssh/sshd_config.d/00-atlas.conf <<'SSHD'
PasswordAuthentication yes
KbdInteractiveAuthentication no
SSHD
chmod 0644 /etc/ssh/sshd_config.d/00-atlas.conf
systemctl enable ssh >/dev/null 2>&1 || true
systemctl restart ssh 2>/dev/null || systemctl restart sshd 2>/dev/null || true

if ! systemctl is-active --quiet ssh && ! systemctl is-active --quiet sshd && ! systemctl is-active --quiet ssh.socket; then
  echo "[!] SSH servisi işləmir — konfiqurasiyanı yoxla." >&2
  exit 1
fi

SSHD_EFFECTIVE="$(sshd -T 2>/dev/null)" || true
if [ -n "$SSHD_EFFECTIVE" ] && ! printf '%s\n' "$SSHD_EFFECTIVE" | grep -qi '^passwordauthentication yes'; then
  echo "[!] SSH parol autentifikasiyası aktiv deyil — konfiqurasiyanı yoxla." >&2
  exit 1
fi

systemctl daemon-reload
systemctl enable atlas-portal atlas-api >/dev/null 2>&1 || true
systemctl restart atlas-portal atlas-api

log "Servislər yoxlanılır..."
for _ in 1 2 3 4 5 6 7 8 9 10; do
  if systemctl is-active --quiet atlas-portal && systemctl is-active --quiet atlas-api; then
    break
  fi
  sleep 1
done

if ! systemctl is-active --quiet atlas-portal || ! systemctl is-active --quiet atlas-api; then
  journalctl -u atlas-portal -u atlas-api --no-pager -n 40 || true
  echo "[!] Servislər qalxmadı." >&2
  exit 1
fi

python3 - <<'SMOKE'
import sys
import urllib.request

checks = ("http://127.0.0.1/", "http://127.0.0.1:8081/health")
for url in checks:
    try:
        with urllib.request.urlopen(url, timeout=5) as resp:
            print("  %s -> %s" % (url, resp.status))
    except Exception as exc:
        print("  %s -> XƏTA: %s" % (url, exc))
        sys.exit(1)
SMOKE

if command -v ufw >/dev/null 2>&1; then
  ufw disable >/dev/null 2>&1 || true
fi

# ------------------------------------------------------------
# 10. Flag-lar (hər quraşdırmada yeni)
# ------------------------------------------------------------
rand_hex() {
  if command -v openssl >/dev/null 2>&1; then
    openssl rand -hex 6
  else
    od -An -N6 -tx1 /dev/urandom | tr -d ' \n'
  fi
}

umask 077
install -d -m 0755 -o ops -g ops /home/ops
printf 'user{%s}\n' "$(rand_hex)" > /home/ops/user.txt
chown ops:ops /home/ops/user.txt
chmod 0640 /home/ops/user.txt

printf 'root{%s}\n' "$(rand_hex)" > /root/root.txt
chown root:root /root/root.txt
chmod 0600 /root/root.txt

# ------------------------------------------------------------
# 11. Xülasə
# ------------------------------------------------------------
clear 2>/dev/null || true
echo "============================================================"
echo "  CTF OTAĞI #1 — ATLAS-01 hazırdır (8/10)"
echo ""
echo "  Şəbəkə ünvanları:"
ip -4 -o addr show scope global 2>/dev/null | awk '{print "    " $2 "  " $4}'
echo ""
echo "  Flag-lar: /home/ops/user.txt  və  /root/root.txt"
echo ""
echo "  Qaydalar:"
echo "   - Yalnız host-only şəbəkə; hədəfi internetə çıxarma."
echo "   - Həll bu skriptdədir — oxuma, tap."
echo "============================================================"
