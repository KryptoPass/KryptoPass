# Red: valores por defecto, QR y servidor

Estado: aprobado y hecho el 2026-12-13 (pasos 1 a 5 del «Orden»). Falta probarlo
en el teléfono; lo pendiente está en la hoja de ruta. «Cómo funcionaba antes»
describe lo que había antes.

Principio (KDE): simple por defecto, flexible cuando hace falta. Ninguna
combinación de ajustes deja a los equipos sin una ruta posible y sin decirlo.

## Cómo funcionaba antes

**QR.** Android acepta cinco formatos: `kpdev1`, `kpdevr1`, `kplan1`, `kpnet1` y
`kpauto1`. El más completo, `kpauto1`, lleva **una** IP LAN y su puerto, la URL
del relay y la sala. Ninguno lleva el servidor TURN.

**Servidor.** `signal.kryptopass.org` es un túnel de Cloudflare hacia este PC
(`kryptopass-signal-tunnel.service`). Detrás están el relay (`127.0.0.1:8787`)
y el broker de TURN (`127.0.0.1:8788`).
- Desktop usa ese relay por defecto. Solo se puede cambiar en un campo de texto
  de la ventana de emparejamiento, y solo cuando se elige «Internet».
- El broker TURN no se puede configurar desde ninguna interfaz:
  - Desktop solo lo lee de la variable de entorno `KP_TURN_BROKER_ORIGIN`. Al
    lanzarlo sin ella, el log dice «TURN broker unavailable».
  - Android solo lo lee de `turn-broker-v1.json`, copiado a mano en el
    directorio privado de la app.

**LAN.**
- Desktop elige **una** dirección (`networkIndex`) y escucha solo ahí
  (`192.168.1.234:41241`). Si cambia la interfaz, o el teléfono está en otra
  subred, no conecta.
- Android enlazaba sus sockets explícitamente a la Wi‑Fi, lo que con una VPN no
  saltable (Proton) da `EPERM`. Ya corregido en Android `ef58aa7`.

**Ruta por Internet.** El teléfono solo guarda la ruta de Internet (relay y
sala) de Desktop si emparejó o reconectó por Internet. Un teléfono emparejado
por LAN no la tiene nunca, y sin LAN no tiene a dónde conectar.

**Ajustes de Desktop.** La ventana de emparejamiento mezcla dos cosas:
- el portador: «Automático», «Solo Internet», «Solo LAN» y el modo emulador;
- la privacidad: «Seguir sistema» o «Solo a través de VPN», más «Permitir red
  local» y «Solo retransmisión».

Hay combinaciones sin ninguna ruta, y el ajuste del teléfono no tiene por qué
coincidir con el de Desktop.

## Propuesta

### Qué decide el usuario

Solo tres cosas; todo lo demás se resuelve solo y es seguro por defecto:

| Ajuste | Por defecto | Qué hace |
|---|---|---|
| Solo por VPN | Desactivado | Internet solo a través de una VPN; sin VPN no hay Internet |
| Red local con VPN | Activado | Con una VPN puesta, usar la LAN si la VPN lo permite |
| Servidor de señalización | El oficial | Solo en Desktop; incluye relay y TURN |

Comportamiento fijo:
- LAN siempre que esté disponible, porque es lo más rápido.
- Si no hay LAN, Internet: directo si se puede y, si no, TURN.
- Con una VPN puesta, Internet sale solo por ella, comprobando cada candidato
  contra la interfaz del túnel.

Se eliminan:
- la elección de portador en la ventana de emparejamiento;
- «Seguir sistema»;
- «Ocultar mi IP / solo retransmisión», que queda solo en las builds de
  depuración;
- el modo emulador fuera de depuración.

Debajo de los ajustes queda una sola línea de estado, por ejemplo «LAN ·
Internet por VPN · TURN disponible», o el motivo concreto del fallo.

### 1. El servidor, en un solo sitio

- Un campo en Ajustes de Desktop con el botón «Comprobar», que dice en una
  línea si el relay y TURN responden.
- En la misma dirección (origen) viven el relay y el broker de TURN.
- Desktop pasa el servidor al teléfono en el QR y en cada sesión.
- Las variables de entorno quedan solo para desarrollo.

Único ajuste avanzado, solo en Desktop: **Interfaz LAN**, «Todas» (por
defecto) o una interfaz elegida. Elegir varias, solo si cuesta poco. El QR, el
anuncio mDNS y la escucha usan exactamente esa elección.

### 1b. Una crate propia: `kp-net`

Toda la lógica de red vive en una crate del núcleo, no en Desktop ni en
Android:
- el inventario de interfaces;
- la detección de VPN (por el tipo de enlace del kernel, nunca por el nombre);
- la regla de los dos interruptores;
- la elección de direcciones para el QR y para la escucha;
- la comprobación de candidatos ICE contra la VPN.

La parte de decisión es pura: recibe un inventario y devuelve rutas, y se prueba
sin red. Linux aporta su inventario leyendo el kernel, y Android le pasa el
suyo desde `ConnectivityManager` a través de `kp-ffi`. La regla que hoy está
en Kotlin (`NetworkPrivacyPolicy.kt`, `VpnCandidateCheck.kt`) se mueve allí.

### 2. Un único formato de QR

`kp1:` + base64url de un mensaje protobuf `PairingOffer`, que sustituye a los
cinco formatos actuales. Se borran sin compatibilidad: se vuelve a emparejar.

Contenido del mensaje:
- invitación (id, token y caducidad) e id de sesión;
- las direcciones de Desktop con su puerto: las de todas las interfaces, o solo
  las de la interfaz elegida en Avanzado. Esto incluye las de una VPN, que sirven
  con VPN en malla (WireGuard o Tailscale hacia casa). Con una VPN comercial esa
  IP no lleva a Desktop: el intento falla sin coste, porque se prueban todas a
  la vez y Noise rechaza cualquier equipo que no sea el emparejado;
- servidor y sala.

El teléfono prueba todas las direcciones LAN a la vez (Happy Eyeballs,
RFC 8305) y, si ninguna responde, pasa por el servidor. El códec vive en
`kp-protocol` y Android lo usa a través de `kp-ffi`.

### 3. Escuchar en todas partes y no forzar interfaces

- **Desktop** escucha en las mismas direcciones que pone en el QR: todas, o la
  interfaz elegida. Solo acepta conexiones desde direcciones privadas, de VPN o
  de enlace local. Se anuncia por mDNS en esas interfaces.
- Nunca se usan:
  - loopback;
  - interfaces caídas o sin enlace;
  - puentes de contenedores y máquinas virtuales (`bridge`/`veth`, detectados
    por el kernel), salvo que el usuario elija uno en Avanzado;
  - IPv6 de enlace local (`fe80::`), porque necesitan un índice de zona que
    no se puede pasar en el QR.
- **Android** no enlaza sockets a una red concreta: el sistema enruta y se
  respetan las rutas de la VPN. El enlace explícito queda solo como respaldo
  cuando la VPN es saltable.

### 4. La ruta de Internet se aprende en cualquier sesión

Al abrir una sesión autenticada, también por LAN, cada lado envía su ruta de
Internet actual (servidor y sala) en un mensaje de sesión nuevo
(`RouteAnnouncement`), y el otro la guarda. Así un teléfono emparejado en casa
puede conectar después desde fuera, en los dos sentidos.

## Orden

1. Servidor en Ajustes de Desktop, con TURN y «Comprobar». Hoy Desktop solo
   tiene TURN si se lanza con `just run`, que exporta `KP_TURN_BROKER_ORIGIN`;
   lanzado a mano dice «TURN broker unavailable». Además, el broker solo da
   credenciales a los dispositivos de su lista (`turn-access.json`), que hoy se
   rellena a mano y debe resolverse solo.
1b. Crear `kp-net` y mover allí la regla de Android.
2. `RouteAnnouncement`, en el núcleo y en Android.
3. QR `kp2` con varias direcciones LAN; Desktop escucha en todas las
   interfaces.
4. Los tres ajustes en Desktop y Android, borrando todo lo demás.
5. Borrar los cinco formatos viejos.

## Por decidir

- ¿`signal.kryptopass.org` va a ser el servidor oficial siempre encendido? Hoy
  depende de que este PC esté prendido.
