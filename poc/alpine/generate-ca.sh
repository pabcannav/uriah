#!/bin/sh
set -eu

if [ "$(id -u)" -ne 0 ]; then
    echo "Ejecute como root." >&2
    exit 1
fi

command -v openssl >/dev/null 2>&1 || {
    echo "openssl no esta instalado. Ejecute install.sh primero o instale openssl." >&2
    exit 1
}

umask 077
CA_DIR=/root/lab-ca
TLS_DIR=/etc/nginx/tls
mkdir -p "$CA_DIR" "$TLS_DIR"
chmod 700 "$CA_DIR"

if [ ! -s "$CA_DIR/ca.key" ] || [ ! -s "$CA_DIR/ca.crt" ]; then
    echo "Generando CA raiz del laboratorio..."
    openssl req -x509 -newkey rsa:4096 -sha256 -days 3650 -nodes \
        -keyout "$CA_DIR/ca.key" \
        -out "$CA_DIR/ca.crt" \
        -subj "/CN=CA de inspeccion TLS del laboratorio" \
        -addext "basicConstraints=critical,CA:TRUE" \
        -addext "keyUsage=critical,keyCertSign,cRLSign"
else
    echo "Se reutiliza la CA existente en $CA_DIR."
fi

cat > "$CA_DIR/server-ext.cnf" <<'EXT'
[server_ext]
basicConstraints = critical,CA:FALSE
keyUsage = critical,digitalSignature,keyEncipherment
extendedKeyUsage = serverAuth
subjectAltName = IP:10.0.0.100
EXT

openssl req -new -newkey rsa:2048 -nodes -sha256 \
    -keyout "$CA_DIR/10.0.0.100.key" \
    -out "$CA_DIR/10.0.0.100.csr" \
    -subj "/CN=10.0.0.100"

openssl x509 -req -in "$CA_DIR/10.0.0.100.csr" \
    -CA "$CA_DIR/ca.crt" -CAkey "$CA_DIR/ca.key" -CAcreateserial \
    -out "$CA_DIR/10.0.0.100.crt" -days 825 -sha256 \
    -extfile "$CA_DIR/server-ext.cnf" -extensions server_ext

install -m 0644 "$CA_DIR/10.0.0.100.crt" "$TLS_DIR/10.0.0.100.crt"
install -m 0600 "$CA_DIR/10.0.0.100.key" "$TLS_DIR/10.0.0.100.key"
chmod 600 "$CA_DIR/ca.key" "$CA_DIR/10.0.0.100.key"
chmod 644 "$CA_DIR/ca.crt" "$CA_DIR/10.0.0.100.crt"

printf '\nCA publica para copiar a Kali: %s/ca.crt\n' "$CA_DIR"
printf 'La clave privada de la CA NO debe salir de Alpine: %s/ca.key\n' "$CA_DIR"
openssl x509 -in "$CA_DIR/10.0.0.100.crt" -noout -subject -ext subjectAltName
