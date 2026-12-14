#!/bin/sh
set -eu

if [ "$(id -u)" -ne 0 ]; then
    echo "Ejecute como root: ./install.sh" >&2
    exit 1
fi

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
NFT_SRC="$SCRIPT_DIR/nftables.conf"
NGINX_SRC="$SCRIPT_DIR/nginx-inspeccion.conf"

# Evita arrancar accidentalmente con la IP TEST-NET o el dominio de ejemplo.
if grep -Eq '^[[:space:]]*define TARGET_IP = 203\.0\.113\.10' "$NFT_SRC" \
    || grep -Eq 'proxy_pass https://203\.0\.113\.10:443|proxy_set_header Host target\.example\.org|proxy_ssl_name target\.example\.org' "$NGINX_SRC"; then
    echo "ERROR: edite nftables.conf y nginx-inspeccion.conf; sustituya la IP/dominio de ejemplo." >&2
    exit 1
fi

# Leer los nombres de interfaz realmente definidos en nftables.conf.
LAN_IF=$(sed -n 's/^[[:space:]]*define LAN_IF = "\([^"]*\)".*/\1/p' "$NFT_SRC")
WAN_IF=$(sed -n 's/^[[:space:]]*define WAN_IF = "\([^"]*\)".*/\1/p' "$NFT_SRC")
[ -n "$LAN_IF" ] && [ -n "$WAN_IF" ] || {
    echo "No se pudieron leer LAN_IF/WAN_IF de nftables.conf." >&2
    exit 1
}
for iface in "$LAN_IF" "$WAN_IF"; do
    if ! ip link show "$iface" >/dev/null 2>&1; then
        echo "ERROR: no existe $iface. Corrija las interfaces en nftables.conf." >&2
        exit 1
    fi
done

apk add --no-cache nftables nginx openssl ca-certificates
update-ca-certificates

# Crear CA y certificado local antes de validar la configuracion Nginx.
"$SCRIPT_DIR/generate-ca.sh"

# Respaldar configuracion previa antes de sustituirla.
STAMP=$(date +%Y%m%d-%H%M%S)
[ ! -f /etc/nftables.conf ] || cp -p /etc/nftables.conf "/etc/nftables.conf.backup-$STAMP"
[ ! -f /etc/sysctl.d/99-router.conf ] || cp -p /etc/sysctl.d/99-router.conf "/etc/sysctl.d/99-router.conf.backup-$STAMP"
[ ! -f /etc/nginx/http.d/10-inspeccion.conf ] || cp -p /etc/nginx/http.d/10-inspeccion.conf "/etc/nginx/http.d/10-inspeccion.conf.backup-$STAMP"

install -m 0644 "$NFT_SRC" /etc/nftables.conf
install -m 0644 "$SCRIPT_DIR/99-router.conf" /etc/sysctl.d/99-router.conf
mkdir -p /etc/nginx/http.d
install -m 0644 "$NGINX_SRC" /etc/nginx/http.d/10-inspeccion.conf

sysctl -p /etc/sysctl.d/99-router.conf

# Validar ambos ficheros antes de activar las reglas/servicios.
nft -c -f /etc/nftables.conf
nginx -t

rc-update add nftables default
rc-update add nginx default
rc-service nftables restart
rc-service nginx restart

echo "Instalacion completada. Compruebe nft list ruleset y ss -lntp | grep 8443."
echo "Copie SOLO /root/lab-ca/ca.crt a Kali e instale la CA en el almacen de confianza."
