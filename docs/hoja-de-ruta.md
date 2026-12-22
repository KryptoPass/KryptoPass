# Hoja de ruta hacia la v1.0

Estado al 2026-12-21, común a Core, Desktop y Android. Ordenada por prioridad,
de arriba abajo dentro de cada nivel. Lo anterior sin revisar sigue en
[`sin-revisar/pendientes.md`](sin-revisar/pendientes.md).

Al cerrar un punto se quita de aquí y se resume en «Hecho»; al abrir uno, se
comprueba en el código antes de anotarlo.

## P0. Lo que bloquea la v1.0

1. **Verificación en verde**: dos pruebas aún esperan que Sync rechace a un
   autor desconocido. Deben comprobar que se acepta (Core y Android).
2. **Revisión de seguridad dirigida**, un área cada vez, empezando por la
   transferencia de claves privadas (ya activa en las versiones instaladas).
   Después: emparejamiento, confianza entre dispositivos, bus de D-Bus y
   KRunner, navegador y aprobador de gpg-agent.
3. **Pruebas profundas de Sync con el teléfono**: conflicto editado en los dos
   lados, borrado definitivo con un lado apagado, elementos no legibles,
   carpetas y Sync con la bóveda bloqueada.
4. **Probar instalado**: desbloqueo, búsqueda y bloqueo con el índice cifrado;
   reconexión al conectar y desconectar la VPN; KRunner y las aprobaciones del
   bus.
5. **Caché de favicons**: guarda en disco la imagen de cada sitio con un nombre
   derivado del dominio sin sal, así que revela en qué sitios hay cuenta.
6. **`unsafe` en Desktop con el mismo estándar que Core.**

## P1. Uso diario

Conexión:
1. **Conexión por TURN inestable**: el servidor rechaza permisos y la sesión se
   cae al minuto. Revisar la lista de acceso del servidor.
2. **Internet en ambos sentidos en el teléfono**: que también pueda unirse a la
   sala de Desktop (expuesto vía `kp-ffi`) y que mantenga una sesión por
   dispositivo.
3. **VPN en malla desde el teléfono**: hoy descarta las direcciones de
   Tailscale; enrutarlas por la red VPN del sistema.
4. **El listener LAN del teléfono** se reinicia en bucle con Proton.

Dispositivos:
1. **Quitar dispositivo** (un solo botón, sustituye a «Olvidar»): lo bloquea
   aquí y le pide que borre lo de conexión de quien lo quitó; nunca contraseñas
   ni claves, y no se propaga.
2. **Ficha del dispositivo** en el saludo de sesión, solo para mostrar: tipo,
   sistema, versión, huella corta, último contacto y última vía.

Lista de elementos:
1. **Subtítulo con usuario o correo**, para distinguir elementos del mismo
   sitio. Cambio de formato: primero el contrato de Sync, luego Android.
2. Revisar en la app el halo de favicons, la estrella y el menú ⋯.

Bus de D-Bus: siguen la CLI `kp` y el servicio `kryptopassd` como dueño de la
bóveda.

OpenPGP:
1. Al cambiar la caducidad de la clave principal, ofrecer aplicarla a las
   subclaves.
2. Mostrar dónde está cada clave privada: en este equipo, solo referencia o en
   tarjeta.
3. Tarjeta de higiene en «Seguridad y recuperación», sin alertas permanentes.

Personas y contactos:
1. Buscar una clave por correo (WKD y servidores).
2. Ver «Certificar» funcionando con la clave de otra persona.
3. Contactos KDE: «Nuevo contacto» y foto en la cabecera.
4. Guardar el nombre anunciado del dispositivo si hace falta.
5. Quitar «Todas las personas» de la cabecera si la lista basta.

Identidad personal (plan acordado el 2026-12-13):
1. Relación «pertenece a»: una identidad con sus documentos. Cambio de formato:
   primero el contrato de Sync, luego Android.
2. Plantilla «Documento de identidad» y más campos de persona.
3. Fotos y PDF del documento con los adjuntos cifrados (P5).
4. OCR local para precargar campos.
5. El bus entrega campos de la identidad con aprobación por campo.

Errores vistos:
1. «Contacto KDE» se queda cargando sin Akonadi.
2. La identidad de la primera ejecución se llama «KryptoPass» y no tiene correo.
3. La captura de AppStream es la vieja.

Por decidir: texto junto a la nube de Sync («Sincronizado · 1 dispositivo»).

## P2. Salud de la bóveda y migración

1. **Importadores**: Bitwarden, KeePass y el CSV de Chrome y Firefox (hoy solo
   Proton). En Proton, convertir las notas «Auto-saved» en etiquetas.
2. **Panel de salud local**: contraseñas débiles, repetidas y caducadas, sin
   red; consulta de filtraciones solo como opción. Lo útil de los experimentos
   pasa a Core con un plan aprobado.
3. **Búsqueda difusa** en la crate de búsqueda.
4. Generador: comprobar si ya cubre frases Diceware y entropía.

## P3. Deuda y arquitectura

Regla: la lógica compleja vive en una crate con una sola responsabilidad, que
usa crates comunes para textos, sistema de archivos y formatos. Se extrae
cuando tiene reglas propias, se usa en más de un sitio y se puede probar sin
Qt, GnuPG ni red. Antes de mover código, escribir el mapa de crates objetivo.
Plan de OpenPGP y núcleo compartido con Android en
[`plan-openpgp-y-nucleo-compartido.md`](plan-openpgp-y-nucleo-compartido.md).

1. **Crate de i18n** única (hoy hay tres); el runner de KRunner espera a ella.
2. **Partir `kp-backend` por dominio.**
3. **Sacar las reglas de los controladores Qt** a crates.
4. **Plantillas compartidas con Android** sin control de divergencia: como
   mínimo, la misma comprobación que el protocolo; ideal, una sola fuente.
5. **Crate de sistema de archivos** común.
6. **Crate de iconos de entradas.**
7. Duplicados pequeños entre Desktop y Android.
8. Código muerto en Android y la referencia Qt vieja.
9. Separar en la documentación lo vigente de lo archivado.

## P4. Lanzamiento

1. **Empaquetado**: AUR, Flatpak y F-Droid.
2. **Extensión de navegador**: repo propio, probada con el proxy y publicada.
3. **kryptopass.org**: instalación, arquitectura y modelo de amenazas.
4. **Más idiomas** en Desktop.

## P5. Después de la v1.0

1. **Registro de accesos**, cifrado en la bóveda, nunca en logs.
2. **Adjuntos cifrados**: cambio de formato, primero el contrato de Sync.
3. **Agente SSH** con las claves ya guardadas.
4. **Passkeys.**
5. **El teléfono como control remoto** (idea): una sola cola de aprobaciones
   (gpg-agent y bus) en la ventana local y en el teléfono.

Descartado por ahora: Secret Service, porque KWallet ya cumple ese papel en
Plasma; Auto-Type en Wayland, porque el portal pide permiso en cada sesión.

## Hecho el 2026-12-21

- Índice de la bóveda cifrado con OpenPGP, un mensaje por clave propia
  (`kp-index`): títulos, plantillas, iconos, carpetas y valores buscables ya no
  están en claro, y desbloquear cuesta un descifrado por clave. Esquema 3 del
  almacén; el 2 se actualiza al abrir. Bloqueada, la bóveda no lista nada.
- Android restaura copias de Desktop con el esquema 3.

## Hecho el 2026-12-19

- Transferencia de claves en las versiones instaladas, probada con el S23.
- Sync con el teléfono en los dos sentidos: el autor de una versión ya no
  decide si se acepta.
- El historial dice en qué dispositivo se editó cada versión.
- La reconexión LAN ya no se congela al cambiar la VPN.
- D-Bus fase 2: búsqueda y copia con aprobaciones; KRunner pasa por ahí.

## Hecho el 2026-12-13

- QR único para invitar o reconectar, con todas las direcciones LAN y el
  servidor.
- Ajustes de red de Desktop con los dos interruptores de VPN.
- Formatos viejos de emparejamiento borrados.
- Anuncio de la sala de Internet tras el saludo de sesión.
- Servidor de señalización configurable en Desktop.
- Crate de red común, usada también por Android.
- Android: emparejamiento y sesión en Rust; VPN usable con Proton.

## Hecho el 2026-12-12

- Checkmarx One configurado; todos los hallazgos revisados, ninguno real.
- Core: estándar de `unsafe` y crate de procesos.
- KRunner integrado sin que ningún secreto cruce el bus.
- OpenPGP: claves nuevas modernas, zona de peligro y añadir UID.
- Personas: lista compacta y asignar claves sin persona.
- Los dispositivos anuncian su nombre.
- Lista y detalle pulidos; README con capturas nuevas.
