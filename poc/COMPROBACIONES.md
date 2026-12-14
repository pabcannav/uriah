# Checklist de despliegue

- [ ] Alpine `eth0` = `172.20.90.1/24` (lado Kali).
- [ ] Alpine `eth1` = `192.168.1.47/24` (lado router).
- [ ] Ruta por defecto de Alpine = `192.168.1.1`.
- [ ] Kali = `172.20.90.2/24`, gateway `172.20.90.1`.
- [ ] `TARGET_IP` sustituida en los dos ficheros de configuracion.
- [ ] `target.example.org` sustituido por el nombre TLS/HTTP real.
- [ ] `nft -c -f /etc/nftables.conf` correcto.
- [ ] `nginx -t` correcto y Nginx escucha en `172.20.90.1:8443`.
- [ ] CA publica instalada en Kali; clave privada no copiada.
- [ ] Kali navega por Internet.
- [ ] Kali no llega a `192.168.1.0/24`.
- [ ] HTTPS a `https://10.0.0.100/` aparece en el log de Nginx.
- [ ] Un puerto no-443 de prueba llega al mismo puerto del destino publico.
