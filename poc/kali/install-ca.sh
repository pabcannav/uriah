#!/bin/sh
set -eu

if [ "$(id -u)" -ne 0 ]; then
    echo "Ejecute como root: install-ca.sh /ruta/lab-inspection-ca.crt" >&2
    exit 1
fi

if [ "$#" -ne 1 ] || [ ! -s "$1" ]; then
    echo "Uso: $0 /ruta/lab-inspection-ca.crt" >&2
    exit 1
fi

install -m 0644 "$1" /usr/local/share/ca-certificates/lab-inspection-ca.crt
update-ca-certificates
echo "CA instalada. Para Firefox puede ser necesario importarla en el almacen del navegador."
