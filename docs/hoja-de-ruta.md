# Hoja de ruta hacia la v1.0

Estado al 2026-12-24, común a Core, Desktop y Android. Ordenada por prioridad,
de arriba abajo dentro de cada nivel. Lo anterior sin revisar sigue en
[`sin-revisar/pendientes.md`](sin-revisar/pendientes.md).

Al cerrar un punto se quita de aquí y se resume en «Hecho»; al abrir uno, se
comprueba en el código antes de anotarlo.

## P0. Lo que bloquea la v1.0

1. **Dispositivos certificados en Sync**: hoy un dispositivo vinculado puede
   borrar o cambiar registros en nombre de un autor inventado. Diseño en
   `sin-revisar/sync/contrato.md` §4 y §5.1. Hecho en Core, Desktop y Android.
   Falta convertir la bóveda actual y probarlo entre dos dispositivos.
2. **Revisión de seguridad dirigida**, un área cada vez, empezando por la
   transferencia de claves privadas (ya activa en las versiones instaladas).
   Después: emparejamiento, confianza entre dispositivos, bus de D-Bus y
   KRunner y aprobador de gpg-agent.
3. **Pruebas profundas de Sync con el teléfono**: conflicto editado en los dos
   lados, borrado definitivo con un lado apagado, elementos no legibles,
   carpetas y Sync con la bóveda bloqueada.
4. **Probar instalado**: desbloqueo, búsqueda y bloqueo con el índice cifrado;
   reconexión al conectar y desconectar la VPN; KRunner y las aprobaciones del
   bus.
5. **`unsafe` en Desktop con el mismo estándar que Core.**
6. **Programas suplantados en D-Bus**: un programa podía mostrar la ruta de otro
   desde un espacio de montaje propio. Core y KRunner ya comparan el archivo;
   falta instalarlo y probarlo con la app en marcha. No frena `LD_PRELOAD`: falta
   confirmar el primer uso de cada programa tras desbloquear, también los
   propios, y separar copiar de leer.
7. **Activar desde Ajustes la aprobación con el teléfono**: hoy hay que escribir
   `pinentry-program` a mano en `gpg-agent.conf`. Al desactivar, o si se
   desinstala KryptoPass, GnuPG debe seguir pidiendo la contraseña.
8. **Saturación del relay y de TURN**: 256 conexiones o 128 salas sin autenticar
   dejan fuera a los demás, y 16 peticiones lentas bloquean las credenciales.
9. **Sync sin tope de historial**: `freeze_local_snapshot` (`kp-sync`) y su
    copia en Android cuentan todas las versiones guardadas y, al pasar de
    `SYNC_MAX_OBJECTS` (100.000), Sync falla siempre y sin explicarlo. No se
    pierde nada, pero deja de funcionar. El historial propio no debe tener tope;
    el freno va por ronda, que manda una parte y sigue en la siguiente. Para lo
    que anuncia el otro equipo queda un tope por elementos y carpetas, con aviso
    claro. Probar con un tope pequeño y con más de 100.000 versiones, midiendo
    memoria y tiempo. Nunca borrar historial sin que la persona lo pida.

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
1. **Quitar un dispositivo que no está conectado**: hoy solo se entera el que
   está conectado en ese momento; los demás conservan este equipo hasta que se
   olvide allí. Falta avisarle cuando vuelva a conectarse.
2. **Ficha del dispositivo** en el saludo de sesión, solo para mostrar: tipo,
   sistema, versión, huella corta, último contacto y última vía.
3. **Vincular dos PC**: hoy Desktop solo muestra el QR y quien lo escanea es el
   teléfono. Falta que un PC pueda unirse con el código de otro, enviarle la
   clave y activar Sync, también desde la bienvenida («En KryptoPass, en otro
   dispositivo»). Mientras tanto, allí se ofrece restaurar una copia.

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
   Proton). Cada uno según [`guia-importadores.md`](guia-importadores.md). En Proton, convertir las notas «Auto-saved» en etiquetas.
2. **Panel de salud local**: contraseñas débiles, repetidas y caducadas, sin
   red; consulta de filtraciones solo como opción. Lo útil de los experimentos
   pasa a Core con un plan aprobado.
3. **Búsqueda difusa** en la crate de búsqueda.
4. **Generador en Android**: sus pantallas siguen con dos generadores propios en
   Kotlin; cambiarlas a `analyze_generator` (`kp-ffi`) y borrar los dos.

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
6. **Crate de iconos de entradas** — hecha: `kp-icons`, la misma en Desktop y Android. Los iconos
   de carpeta siguen siendo nombres del tema.
7. Duplicados pequeños entre Desktop y Android.
8. Código muerto en Android y la referencia Qt vieja.
9. Separar en la documentación lo vigente de lo archivado.
10. **QML de `ui/qml` en subcarpetas por rol** — hecho: `primitives/`,
    `panes/`, `settings/`, `secrets/`, `keys/`, `dialogs/`, `identity/`,
    `editors/`, `style/`, `sync/` y `windows/` (con `windows/devices/`).
    `build.rs` recorre recursivo (el tipo es el `file_stem`, basenames únicos).
    `Main.qml` queda plano a propósito: es el orquestador (lo carga Rust por
    ruta en `src/main.rs`) y extraer sus ~45 `DesktopAction` inyectaría 18
    colaboradores sin reducir el acoplamiento. Pendiente menor: los diálogos
    inline solo se extrajeron en `windows/devices/` (DevicesWindow 1534→1157);
    el singleton `Style` de tokens ya existe (`style/Style.qml`) con un primer
    token (`monospaceFamily`), a crecer según repitan valores propios de la app.
11. **Revisión de la arquitectura de carpetas y del pipeline de Desktop**, la hace la persona.
    No mover nada antes. Anotado el 2026-12-30 al leer la raíz del repo:
    - `packaging/metadata.py` da la identidad y las rutas a `justfile`, `CMakeLists.txt`,
      `build.rs`, `Messages.sh` y a los scripts de `tools/`, `packaging/` y `ui/tests/`, pero
      está suelto junto a `capture_screenshot.py`. Además es circular: lee `Cargo.toml` y llama
      a `cargo metadata`, y `build.rs` depende de él. `justfile` lanza Python cinco veces al
      cargar.
    - `native-deps/` es un solo `CMakeLists.txt` que busca las bibliotecas de KDE.
    - Las pruebas están repartidas en `tests/`, `native-tests/` y `ui/tests/`.
      `native-tests/` prueba el bloqueo de sesión y ejecuta las de QML.
    - `plasmoids/` es interfaz y está fuera de `ui/`.
    - `doc/` (manual de KDE) y `docs/` conviven con nombres casi iguales.
    - `justfile` (361 líneas) y `bacon.toml` (139) crecieron sin orden.
    - Licencias: comprobar que `REUSE.toml` declara lo correcto para cada carpeta, sobre todo
      `third_party/`, `.agents/skills/` y los iconos.

## P4. Lanzamiento

1. **Empaquetado**: AUR, Flatpak y F-Droid. KRunner es un paquete aparte y debe
   quedar junto al binario de la app.
2. **`release.yml`** descarga solo Desktop y necesita `kryptopass-core` al lado:
   descargarlo fijado a un commit. Decidir si KRunner se publica en el mismo
   paquete o desde su repo.
3. **Navegador**: diseñar de cero la extensión y su integración. El prototipo
   salió de la app y queda como referencia en el repo `kryptopass-browser`.
   Diseño en [`plan-navegador.md`](plan-navegador.md). `Fill`, el panel
   de cuentas y la extensión funcionan con una bóveda real en Brave. Falta:
   revisión de seguridad antes de publicar, Firefox, empaquetar el host, ofrecer
   guardar al cambiar la contraseña, y generar la contraseña
   en los registros con `Generator` (ya está en D-Bus).
4. **kryptopass.org**: instalación, arquitectura y modelo de amenazas.
5. **Más idiomas** en Desktop.

## P5. Después de la v1.0

1. **Registro de accesos**, cifrado en la bóveda, nunca en logs.
2. **Adjuntos cifrados**: cambio de formato, primero el contrato de Sync.
3. **Agente SSH** con las claves ya guardadas.
4. **Passkeys.**
5. **El teléfono como control remoto** (idea): una sola cola de aprobaciones
   (gpg-agent y bus) en la ventana local y en el teléfono.
6. **Vincular tocando un equipo detectado**, sin QR: revisión del protocolo de
   emparejamiento, detallada abajo.
7. **Recordar los permisos de relleno** más allá del bloqueo. Hoy el permiso
   (navegador, sitio y cuenta) termina al bloquear la bóveda o cerrar el
   navegador, y la primera vez se vuelve a preguntar aunque sea la única cuenta
   del sitio. Por eso la extensión solo recuerda en memoria lo que el usuario
   respondió sobre un formulario dudoso. Si los permisos llegan a durar, esas
   respuestas deben guardarse con ellos, cifradas: en claro serían una lista de
   los sitios donde hay cuenta. «Nunca guardar» ya va en claro en
   `bus-grants-v1.json`. Es cambio de formato y necesita revisión de seguridad:
   cuánto dura, cómo se quita en Seguridad y si se sincroniza.

### Revisión del protocolo: vincular sin QR

Anotado el 2026-12-22. Propuesta sin implementar ni auditar.

**Qué se quiere.** Dispositivos muestra los vinculados y, debajo, los equipos
detectados en la red sin vincular. Tocar uno lleva directo a los siete emojis.
El QR y el código manual se mantienen: sirven por Internet y sin mDNS.

**Por qué hoy no se puede.** Los emojis son 42 bits derivados del hash final de
Noise XX y las claves (`derive_sas` en `kp-pairing`), sin compromiso previo. Lo
que lo hace seguro es el token de 32 bytes del QR, que entra en el prólogo de
Noise y un intermediario no conoce. Sin token, alguien en la LAN abre una sesión
con cada lado y, como elige sus claves viendo ya las del otro, prueba variantes
sin conexión hasta que los emojis coincidan. Son unas 2^42 pruebas, un coste que
no se puede dar por inalcanzable con GPU en los minutos que dura el intento.

**Cambio propuesto.** Un modo nuevo, además de `Pairing` y `Reconnect`, con un
compromiso tras el handshake y dentro del canal ya cifrado:

1. Noise XX y pruebas de identidad como ahora, sin token. El modo va en el
   prólogo y en el contexto firmado, para que no se confunda con el del QR.
2. El anfitrión genera 32 bytes aleatorios `nR` y envía
   `C = SHA-256(dominio || hash de Noise || nR)`.
3. El que tocó responde con sus 32 bytes aleatorios `nI`, solo tras recibir `C`.
4. El anfitrión revela `nR`; el otro comprueba `C` y aborta si no cuadra.
5. Los emojis salen de HKDF sobre el contexto, `nI` y `nR`. Nadie los muestra
   antes del paso 4.

Así un intermediario queda fijado antes de conocer los emojis: acierta con
probabilidad 2^-42 por intento y cada fallo lo ve la persona. Los dos lados
siguen teniendo que confirmar.

**Descubrimiento y señalización.**
- La ruta de señalización lleva hoy el `session_id` que viaja en el QR. El modo
  nuevo necesita una ruta propia que lo negocie al conectar.
- Anuncio mDNS propio, distinto del de reconexión, solo con Dispositivos abierto.
- El nombre anunciado no está autenticado: se limpia, se acorta y se muestra
  como «detectado», nunca como de confianza.
- Solo LAN; nunca por el relay. Respeta los interruptores de VPN y el permiso de
  red local de Android 17.

**Abusos que cubrir.**
- Avisos no pedidos: solo con la ventana abierta, un intento a la vez, espera
  creciente tras cada rechazo y tope de intentos por apertura.
- Un intento sin QR no consume ni cancela la invitación del QR visible.
- Sin degradación: un fallo del modo QR nunca pasa solo a este modo.
- Dos equipos que se tocan a la vez: regla fija para decidir quién inicia.

**Dónde toca.**
- Core: `kp-protocol` (mensajes y orden), `kp-pairing` (modo, compromiso y
  emojis), `kp-lan` (ruta y anuncio), `kp-peers` (escucha y límites), `kp-ffi`.
- Desktop y Android: lista de detectados y confirmación. El teléfono también
  anuncia y acepta, para vincular dos teléfonos.
- Android: `LanDiscovery` solo busca hoy equipos ya vinculados, y la búsqueda
  manual se quitó el 2026-12-22.

**Decisiones abiertas.**
- Subir `PAIRING_VERSION` o añadir solo el modo.
- Aplicar también el compromiso al modo QR, por si alguien fotografía el código.

**Para darlo por hecho.**
- Vectores de prueba compartidos y pruebas adversarias en `kp-pairing`:
  intermediario con dos sesiones, `C` que no cuadra, mensajes fuera de orden,
  repetidos o de otra sesión, y cambio de modo.
- Revisión de seguridad del emparejamiento (P0.2) antes de activarlo.
- Prueba real PC con teléfono y teléfono con teléfono, con y sin VPN.

Descartado por ahora: Secret Service, porque KWallet ya cumple ese papel en
Plasma; Auto-Type en Wayland, porque el portal pide permiso en cada sesión.

## Hecho el 2026-12-24

- Desbloquear siempre pide la contraseña, también al abrir la app y tras un
  bloqueo automático. Si gpg-agent abre con otra contraseña que recuerda, se
  olvidan todas las claves (también las de SSH) y se pide de nuevo. No cambia
  para las claves dejadas a GnuPG ni para las que no tienen contraseña.
- Quitar un dispositivo se aplica en los dos lados si está conectado: el otro
  borra lo de conexión y nada más (motivo de cierre 6). Desktop y Android.
- «Desvincular todos» funciona con un perfil en uso; antes fallaba siempre que
  existiera un archivo que no conocía. Conserva los ajustes de red y permisos.
- Los iconos de sitios se guardan cifrados (`kp-icon-cache`) con una clave que
  vive en el índice de la bóveda. Lo reemplazó `kp-icons` el 2026-12-30.
- Lista: Suprimir dos veces ya no manda otro elemento a la papelera; el título
  y el selector dicen dónde se busca; flechas y botones de búsqueda funcionan
  con teclado. Un conflicto que no se guarda conserva lo elegido.

## Hecho el 2026-12-22

- El prototipo de navegador salió de Core y Desktop a `kryptopass-browser`, un
  repo sin conexión con las apps.
- KRunner tiene repo propio, `kryptopass-krunner`; sus ajustes compartidos están
  en la crate `kp-krunner-settings` de Core.

## Hecho el 2026-12-21

- Índice de la bóveda cifrado con OpenPGP, un mensaje por clave propia
  (`kp-index`): títulos, plantillas, iconos, carpetas y valores buscables ya no
  están en claro, y desbloquear cuesta un descifrado por clave. Esquema 1 del
  almacén. Bloqueada, la bóveda no lista nada.
- Android restaura copias de Desktop.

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
