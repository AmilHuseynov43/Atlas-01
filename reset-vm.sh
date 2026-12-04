#!/usr/bin/env bash
# ============================================================
#  LAB VM TƏMİZLƏMƏSİ — köhnə Server #1 / #2 və ATLAS-01 izlərini silir
#
#  İSTİFADƏ:  sudo bash reset-vm.sh          (təsdiq istəyir)
#             sudo bash reset-vm.sh --yes    (təsdiqsiz)
#
#  YALNIZ bu lab VM üçün. Real işlək maşında işlətmə.
#  Bu skript istifadəçiləri, /opt qovluqlarını və əlaqəli paketləri silir.
# ============================================================
set -uo pipefail

if [ "$(id -u)" -ne 0 ]; then
  echo "root kimi işlət: sudo bash reset-vm.sh" >&2
  exit 1
fi

if [ "${1:-}" != "--yes" ]; then
  echo "Diqqət: bu VM-dəki bütün lab quraşdırmaları (köhnə Server #1, #2 və ATLAS-01)"
  echo "silinəcək: istifadəçilər, /opt qovluqları, sistemdən servislər, flag-lar."
  echo "Davam etmək üçün SIL yaz:"
  answer=""
  read -r answer || true
  if [ "$answer" != "SIL" ]; then
    echo "Ləğv edildi."
    exit 1
  fi
fi

step() { printf '[*] %s\n' "$*"; }

# ---------- 1. ATLAS-01 ----------
step "ATLAS-01 servisləri dayandırılır..."
systemctl stop atlas-portal atlas-api 2>/dev/null || true
systemctl disable atlas-portal atlas-api 2>/dev/null || true

rm -f /etc/systemd/system/atlas-portal.service
rm -f /etc/systemd/system/atlas-api.service
systemctl daemon-reload 2>/dev/null || true

step "ATLAS-01 faylları silinir..."
rm -rf /opt/atlas
rm -f /etc/sudoers.d/atlas-ops
rm -f /usr/local/sbin/atlas-health

if grep -qE '^[[:space:]]*127\.0\.0\.1[[:space:]]+atlas-int([[:space:]]|$)' /etc/hosts; then
  sed -i -E '/^[[:space:]]*127\.0\.0\.1[[:space:]]+atlas-int([[:space:]]|$)/d' /etc/hosts
fi

if id -u ops >/dev/null 2>&1; then
  userdel -r ops 2>/dev/null || userdel ops 2>/dev/null || true
fi
for u in svcweb svcapi; do
  if id -u "$u" >/dev/null 2>&1; then
    userdel "$u" 2>/dev/null || true
  fi
done
groupdel atlas 2>/dev/null || true

# ---------- 2. Köhnə Server #1 ----------
step "Köhnə Server #1 izləri silinir..."
rm -f /etc/cron.d/acme-backup
rm -rf /opt/scripts /srv/ftp /var/backups/acme
rm -f /var/www/html/index.html

if id -u mark >/dev/null 2>&1; then
  userdel -r mark 2>/dev/null || userdel mark 2>/dev/null || true
fi

# ---------- 3. Köhnə Server #2 ----------
step "Köhnə Server #2 izləri silinir..."
if command -v mysql >/dev/null 2>&1; then
  mysql -e "DROP DATABASE IF EXISTS acme; DROP USER IF EXISTS 'acme_app'@'localhost';" 2>/dev/null || true
fi

rm -rf /var/www/html
mkdir -p /var/www/html
chown root:root /var/www/html
chmod 0755 /var/www/html

rm -f /usr/local/bin/pydebug

if id -u dev >/dev/null 2>&1; then
  userdel -r dev 2>/dev/null || userdel dev 2>/dev/null || true
fi

# ---------- 4. SSH drop-in-lər ----------
step "SSH lab konfiqurasiyası silinir..."
rm -f /etc/ssh/sshd_config.d/00-atlas.conf
rm -f /etc/ssh/sshd_config.d/99-atlas.conf
rm -f /etc/ssh/sshd_config.d/99-lab.conf
systemctl restart ssh 2>/dev/null || systemctl restart sshd 2>/dev/null || true

# ---------- 5. Paketlər ----------
step "Lab paketləri silinir (bu bir neçə saniyə çəkə bilər)..."
pkgs=""
for p in vsftpd apache2 apache2-bin apache2-data apache2-utils \
         libapache2-mod-php php php-cli php-common php-mysql \
         php8.1 php8.2 php8.3 php8.4 \
         mariadb-server mariadb-client mariadb-common; do
  if dpkg -s "$p" >/dev/null 2>&1; then
    pkgs="$pkgs $p"
  fi
done
if [ -n "$pkgs" ]; then
  # Qəsdən quotes-suz: hər paket adı ayrı arqument olsun.
  # shellcheck disable=SC2086
  apt-get purge -y -qq $pkgs >/dev/null 2>&1 || true
fi

# ---------- 6. Flag-lar və qalıqlar ----------
step "Flag-lar silinir..."
rm -f /root/root.txt

step "Yoxlama..."
echo "    id ops          -> olmamalıdır"
echo "    id mark         -> olmamalıdır"
echo "    id dev          -> olmamalıdır"
echo "    ls /opt/atlas   -> boş / yoxdur"
echo "    systemctl status atlas-portal -> inactive"

echo ""
echo "============================================================"
echo "  Təmizləmə bitdi."
echo "  Tövsiyə: VM-i yenidən başlat və 'temiz-ubuntu' snapshot-u al."
echo "  Yeni otaq üçün: sudo bash atlas-01/setup.sh"
echo "============================================================"
