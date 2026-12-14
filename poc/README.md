# Implementacion del laboratorio: Alpine + nftables + Nginx TLS inspection

## 1. Objetivo y alcance

Este paquete implementa el esquema recibido:

- Kali: `172.20.90.2/24`, puerta de enlace `172.20.90.1`.
- Alpine/firewall, interfaz hacia Kali: `172.20.90.1/24` (`eth0` en los ejemplos).
- Alpine/firewall, interfaz hacia el router: `192.168.1.47/24` (`eth1` en los ejemplos).
- Router: `192.168.1.1/24`.
- IP virtual utilizada por Kali: `10.0.0.100`.

El comportamiento resultante es:

1. Kali navega a Internet a traves de Alpine, con NAT de salida.
2. Kali no puede acceder a `192.168.1.0/24`, incluida la IP WAN local de Alpine (`192.168.1.47`).
3. El trafico destinado a `10.0.0.100:443/TCP` se redirige localmente a Nginx en Alpine (`172.20.90.1:8443`). Nginx presenta un certificado emitido por la CA del laboratorio, termina TLS, procesa la peticion HTTP y vuelve a cifrarla hacia la IP publica elegida.
4. El resto del trafico dirigido a `10.0.0.100` se hace DNAT a la IP publica elegida, conservando el puerto. Asi se pueden alcanzar otros servicios TCP/UDP publicados por el destino.
5. UDP/443 hacia el destino elegido se bloquea para evitar que HTTP/3/QUIC evite el proxy TCP de Nginx.

**Uso previsto:** laboratorio propio o sistemas para los que se tenga autorizacion expresa. Instalar la CA en Kali permite que este confie en los certificados que genera el proxy; no se debe distribuir la clave privada de la CA.

## 2. Limitaciones importantes

- El proxy Nginx incluido es un proxy inverso **HTTP sobre TLS**. Es adecuado para sitios y APIs HTTP/HTTPS, incluyendo WebSocket. No interpreta protocolos TLS arbitrarios que casualmente usen el puerto 443 (por ejemplo, un protocolo propietario). Esos servicios requieren un proxy de capa 4 y no pueden inspeccionarse como HTTP con esta configuracion.
- La configuracion asume un unico destino publico y un unico nombre DNS virtual para su servicio HTTPS. Si el servidor remoto utiliza virtual hosting, SNI, cookies o redirecciones basadas en dominio, configure el nombre real en `nginx-inspeccion.conf`. Acceder por una IP puede no reproducir todos los comportamientos de una web que espera un dominio.
- El upstream HTTPS valida el certificado remoto. `TARGET_HOST` debe ser el nombre DNS incluido en el certificado del servidor remoto. No desactive la validacion TLS como solucion por defecto.
- Aplicaciones con certificate pinning, mTLS o protecciones propias pueden rechazar la inspeccion.
- El trafico IPv6 no se enruta por esta politica IPv4. La cadena `forward` tiene politica `drop`, por lo que no se permite reenviar IPv6. Mantenga Kali en IPv4 para este laboratorio o cree una politica IPv6 equivalente antes de habilitar IPv6.

## 3. Valores que hay que adaptar

Antes de aplicar los ficheros, edite estas dos referencias:

### `alpine/nftables.conf`

Cambie:

```nft
 define TARGET_IP = 203.0.113.10
```

por la IP publica IPv4 real elegida. `203.0.113.10` es una IP reservada para documentacion y no funcionara como destino real.

Compruebe que:

- `eth0` es la interfaz que mira a Kali.
- `eth1` es la interfaz que mira a `192.168.1.1`.
- Las redes `172.20.90.0/24` y `192.168.1.0/24` coinciden con su laboratorio.

### `alpine/nginx-inspeccion.conf`

Cambie las dos apariciones de `203.0.113.10` por la misma IP publica. Cambie `target.example.org` por el nombre DNS real que el servicio remoto espera en el encabezado HTTP `Host` y en SNI/certificado upstream.

No hay que poner la CA del laboratorio como CA de confianza upstream. Nginx debe validar el certificado del servidor publico contra las CA normales del sistema.

## 4. Configuracion de red

Los ejemplos de interfaces estan en:

- `alpine/interfaces.example`
- `kali/interfaces.example`

En Alpine, la interfaz LAN debe ser `172.20.90.1/24` y la WAN `192.168.1.47/24`, con ruta por defecto via `192.168.1.1`. En Kali, configure `172.20.90.2/24`, gateway `172.20.90.1` y DNS accesible por Internet.

Adapte la configuracion a su gestor de red (ifupdown-ng, NetworkManager, etc.). No conecte una segunda interfaz de Kali directamente a `192.168.1.0/24`, porque eso evitaria el firewall.

Compruebe en Alpine:

```sh
ip -4 addr
ip route
ping -c 3 192.168.1.1
```

Desde Alpine debe existir una ruta por defecto via `192.168.1.1`.

## 5. Instalacion en Alpine

Copie/extraiga esta carpeta en Alpine, entre en `alpine/` y ejecute como `root`:

```sh
chmod +x generate-ca.sh install.sh
./install.sh
```

`install.sh` instala `nftables`, `nginx`, `openssl` y `ca-certificates`; genera la CA y el certificado para `10.0.0.100`; instala las reglas y habilita los servicios de OpenRC. Antes de aplicar nftables valida la sintaxis y guarda una copia de configuraciones existentes.

El instalador espera que haya editado los valores de destino y las interfaces. Si aborta indicando que queda un valor de ejemplo, vuelva a la seccion 3.

### Habilitar forwarding IPv4

El instalador aplica `alpine/99-router.conf`, que establece `net.ipv4.ip_forward=1`. Compruebe:

```sh
sysctl net.ipv4.ip_forward
```

La salida debe ser `net.ipv4.ip_forward = 1`.

### Verificar servicios y reglas

```sh
rc-service nftables status
rc-service nginx status
nft list ruleset
ss -lntp | grep 8443
```

Nginx debe escuchar en `172.20.90.1:8443`.

## 6. Instalar la CA en Kali

Copie **solo** el certificado publico `/root/lab-ca/ca.crt` desde Alpine a Kali. Por ejemplo, desde Kali:

```sh
scp root@172.20.90.1:/root/lab-ca/ca.crt ./lab-inspection-ca.crt
```

Si SSH no esta habilitado en Alpine, transfiera el fichero por un medio seguro alternativo. No copie `ca.key`.

En Kali, como root:

```sh
sudo install -m 0644 ./lab-inspection-ca.crt /usr/local/share/ca-certificates/lab-inspection-ca.crt
sudo update-ca-certificates
```

Para Firefox, puede ser necesario importar `lab-inspection-ca.crt` manualmente en el almacen de autoridades del navegador, dependiendo de como se haya instalado Firefox.

## 7. Pruebas desde Kali

### Internet y DNS

```sh
ip route
curl -I https://example.com
```

La ruta por defecto debe ser `via 172.20.90.1` y la peticion a Internet debe funcionar.

### Aislamiento de la red del router

```sh
ping -c 2 -W 2 192.168.1.1
curl --connect-timeout 3 http://192.168.1.1/
```

No debe haber conectividad desde Kali a esa red. El fallo es esperado. Pruebe tambien `192.168.1.47` (IP WAN de Alpine) y otra IP conocida de `192.168.1.0/24`.

### HTTPS a traves de Nginx

```sh
curl -Iv --connect-timeout 10 https://10.0.0.100/
```

Tras instalar la CA no debe aparecer un error de confianza del certificado local. La respuesta dependera del servicio publico elegido.

En Alpine, en otra terminal:

```sh
tail -f /var/log/nginx/inspeccion_tls.log
```

La peticion debe aparecer en el log. El log registra metodo, ruta sin query string, estado y metadatos; no almacena cuerpos ni valores de query string.

### Otros puertos/servicios

Pruebe un puerto realmente abierto en el destino publico:

```sh
nc -vz -w 3 10.0.0.100 22
nc -vz -w 3 10.0.0.100 80
```

Use solo los puertos que el destino publique. Esos puertos se DNATean directamente y no pasan por Nginx.

## 8. Diagnostico rapido

- **No hay Internet:** revise gateway de Kali, `ip_forward`, ruta por defecto de Alpine y NAT en `nft list ruleset`.
- **Kali alcanza `192.168.1.0/24`:** confirme que Kali no tiene otra interfaz/ruta y que la regla de descarte aparece antes de `ct state established,related accept` en `forward`.
- **Nginx devuelve 502:** compruebe IP publica, conectividad desde Alpine, `TARGET_HOST`, SNI y que el certificado remoto sea valido. Consulte `/var/log/nginx/inspeccion_tls_error.log`.
- **Error de certificado en Kali:** confirme que el certificado CA correcto esta instalado y que el certificado hoja contiene `IP Address:10.0.0.100` en Subject Alternative Name.
- **La web redirige al dominio publico:** la aplicacion remota esta generando URLs absolutas. Configure su dominio real o las redirecciones de la aplicacion; la sustitucion de dominios dentro del contenido HTML no se hace automaticamente.
- **HTTP/3 no conecta:** UDP/443 esta bloqueado intencionadamente para el destino elegido; el navegador debe utilizar HTTPS sobre TCP.

## 9. Revertir

En Alpine:

```sh
rc-service nginx stop
rc-service nftables stop
nft flush ruleset
```

Restaure las copias guardadas por `install.sh` si necesita recuperar una configuracion anterior. Retire tambien `/etc/nginx/http.d/10-inspeccion.conf`, `/etc/sysctl.d/99-router.conf` y el certificado CA de Kali si ya no se usa.

## 10. Flujo de red resumido

```text
Kali 172.20.90.2
   |
   |  gateway 172.20.90.1
   v
Alpine eth0 172.20.90.1 / eth1 192.168.1.47
   |-- destino 10.0.0.100:443/TCP --> REDIRECT :8443 --> Nginx
   |                                               | TLS nuevo hacia TARGET_IP:443
   |                                               v
   |                                         servidor publico
   |
   |-- resto de trafico a 10.0.0.100 --> DNAT TARGET_IP (mismo puerto)
   |
   |-- trafico a 192.168.1.0/24 --> DROP
   |
   `-- trafico a Internet --> MASQUERADE --> 192.168.1.1 --> Internet
```
