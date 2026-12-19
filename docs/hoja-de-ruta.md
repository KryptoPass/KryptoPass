# Hoja de ruta hacia la v1.0

Estado al 2026-12-13, común a Core, Desktop y Android. Cada punto se comprobó
contra el código ese día; lo que ya existe no se repite. Lo anterior y aún sin
revisar sigue en [`sin-revisar/pendientes.md`](sin-revisar/pendientes.md).

Al cerrar un punto se quita de aquí y se resume en «Hecho»; al abrir uno, se
comprueba en el código antes de anotarlo.

## P0. Seguridad: lo que bloquea la v1.0

1. **Revisión de seguridad dirigida.** Ningún escáner ve los fallos de lógica;
   Checkmarx no encontró nada real (126 avisos, todos falsos positivos).
   Repasar con intención, un área cada vez:
   - emparejamiento Noise XX + SAS (`kp-pairing`);
   - confianza entre dispositivos y presentaciones firmadas (`kp-identity`,
     `kp-devices`);
   - transferencia de claves privadas (`kp-devices`, `kp-peers`);
   - navegador (`kp-browser` y `kryptopass-browser-proxy`);
   - aprobador de gpg-agent (`kp-approval`, `kp-pinentry`);
   - KRunner (`krunner/`, `src/runner_bridge.rs`).
2. **Transferencia de claves: decidir.** `AGENTS.md` la declara función de la
   app, pero `kp-devices/src/start.rs`, `kp-peers` y
   `tests/synthetic_key_transfer.rs` la apagan en release con
   `cfg!(debug_assertions)`. O se activa tras la revisión (P0.1) o se corrige
   `AGENTS.md`.
3. **Pruebas profundas de Sync con el teléfono real**: conflicto editado en los
   dos lados, borrado definitivo con un lado apagado, versiones opacas, carpetas
   y Sync con la bóveda bloqueada.
4. **KRunner instalado** (`just install`): `kp <texto>` en KRunner y Kickoff, y
   `qdbus6 org.kryptopass.desktop /Runner org.kryptopass.desktop.Runner.Candidates`
   debe dar `[]` y dejar el rechazo en el log.
5. **`unsafe` en Desktop con el mismo estándar que Core**: lints
   `undocumented_unsafe_blocks`, `multiple_unsafe_ops_per_block`,
   `missing_safety_doc`, `unnecessary_safety_comment` y
   `unsafe_op_in_unsafe_fn` en `[workspace.lints]`, y `// SAFETY:` en los ~33
   bloques (`native_ffi.rs`, `contacts_controller.rs`, `sensitive_clipboard.rs`,
   `app_shell.rs`, `runner_bridge.rs`, `lifecycle.rs`, `build.rs`).

## P1. Desktop de uso diario

API de D-Bus ([`plan-api-dbus.md`](plan-api-dbus.md), aprobada; fase 1 pendiente): un solo
dueño de la bóveda con el nombre `org.kryptopass.Vault`; base para el widget
útil, KRunner, la CLI `kp` y, después, `kryptopassd`.

Red por defecto ([`plan-red-por-defecto.md`](plan-red-por-defecto.md)), lo
que queda:
0. **Importante: conexión por Internet en ambos sentidos.** Hoy solo el
   teléfono marca: Desktop no guarda la sala que anuncia el teléfono y Core no
   sabe unirse a la sala de otro (`RelayHost` solo acepta; Desktop siempre
   responde la oferta WebRTC). Entre dos Desktop no hay Internet. Plan
   simétrico, igual en Desktop y Android:
   1. ~~Anuncio en ambos sentidos~~ hecho: el teléfono crea y anuncia su sala;
      Desktop la guarda en `peer-routes-v1.json`. Falta probarlo.
   2. ~~Unirse a la sala del otro~~ hecho en Core: `RelayGuest` (`/join`,
      oferta WebRTC). Falta exponerlo a Android vía `kp-ffi`.
   3. ~~Reconexión~~ hecho y probado el 2026-12-13: con el teléfono solo
      esperando (interruptor de depuración), Desktop marcó su sala y conectó
      por TURN (Noise iniciador). Anuncio en ambos sentidos también probado.
   4. Después: el teléfono con una sesión por par (hoy `activeSession` es una).
1. **Probar en el teléfono** lo hecho el 2026-12-13: `RouteAnnouncement`,
   `kp2:` con varias direcciones, ajustes nuevos. Hay que volver a emparejar.
2. **Direcciones de VPN en malla desde el teléfono.** Desktop ya las pone en el
   QR (Tailscale `100.64/10`, ULA), pero la regla LAN del teléfono solo acepta
   destinos dentro de la red Wi‑Fi capturada (`captureLan`,
   `LanRouteReachability`), así que la carrera las descarta. Enrutarlas por la
   red VPN del sistema.
3. El listener LAN del teléfono se reinicia en bucle con `SocketException`
   (visto con Proton).

Dispositivos (identidad y revocación, a planear con el anuncio bidireccional):
- **Ficha del dispositivo** en el `SessionHello` autenticado, solo para
  mostrar: tipo (escritorio, portátil, teléfono, tableta), sistema y versión
  de la app, además del nombre que ya va. Lista y avisos con icono y texto.
  Huella corta de la identidad visible para comparar entre equipos. Último
  contacto y última vía (LAN o Internet).
- **Quitar dispositivo** (un solo botón; sustituye a «Olvidar»): lo bloquea
  aquí (`revoke_peer`, lápida) y, si hay sesión, le envía «bórrame» antes de
  cerrarla con `TrustRevoked`. El otro borra solo lo de conexión de quien lo
  quitó: confianza, rutas, sala, nombre y permiso de frase de paso; nunca
  contraseñas ni claves (sería un borrado remoto). Un equipo solo puede pedir
  que lo borren a él, nunca a un tercero, y no se propaga: un teléfono perdido
  se quita a mano en cada equipo. Para volver, se empareja de nuevo.

Lista de elementos (`EntryListPane.qml`):
- **Subtítulo con usuario o correo.** Hoy es siempre «carpeta · tipo»
  (`subtitleText`), así que cuatro `google.com` se ven iguales. A planear: la
  lista solo tiene metadatos (`ItemState`: título, carpeta, plantilla, icono) y
  el usuario está en el contenido cifrado. Opciones: un campo de subtítulo en el
  sobre de estado (contrato de Sync, merge de conflictos, columna local en claro
  como el título, Android) o descifrar para la lista. Con él: carpeta como punto
  o chip solo en «All Items» e icono pequeño si hay TOTP.
- Ver en la app el halo de favicons, la estrella y el menú ⋯, y ajustar la
  intensidad del halo (`EntryIcon.qml`).

Bugs vistos en el perfil de demostración:
- «Contacto KDE» se queda en «Reading…» con «Link…» desactivado: el
  controlador de contactos no sale de `busy` (¿sin Akonadi?).
- La identidad de la primera ejecución se llama «KryptoPass» y sale «Sin correo
  electrónico»: pedir un nombre o tomarlo de la cuenta.
- `packaging/screenshots/vault.png` (AppStream) es la captura vieja; las nuevas
  están en `docs/readme/`.

OpenPGP:
- Caducidad de la primaria: ofrecer en el mismo diálogo aplicarla a las
  subclaves activas (`KeyOperationDialog.qml`; hoy solo lo dice).
- Dónde está cada clave privada: en este equipo, solo stub o tarjeta. `KEYINFO`
  ya da tarjeta presente o ausente (`kp-openpgp/src/backends/gpgme/agent.rs`); falta el stub y
  la UI.
- Tarjeta de higiene en «Seguridad y recuperación», sin alertas permanentes:
  clave de la bóveda sin caducidad, RSA de menos de 3072 bits o el mismo
  material para firmar y cifrar.

Personas y contactos:
- Buscar una clave por correo (WKD y servidores); hoy solo por huella o del
  servidor configurado (`KeyAddressBook.qml`). Después, ofrecerlo en el estado
  vacío.
- Ver «Certify…» (`canCertify`) funcionando en la clave de otra persona.
- Contactos KDE: «New Contact» y la foto del contacto en la cabecera.
- El nombre anunciado del dispositivo vive solo en memoria; guardarlo si molesta.
- «All People» en la cabecera: quitarlo si la lista de la izquierda basta.

Decidir: texto junto a la nube de Sync («Sincronizado · 1 dispositivo»). Hoy
solo hay palabras cuando algo requiere atención, a propósito.

Identidad personal (plan acordado el 2026-12-13): ver tu identidad como un
conjunto, con los documentos que dependen de ella.

1. Relación «pertenece a»: un documento apunta a una identidad; una identidad
   tiene muchos. La vista de la identidad muestra sus datos y debajo las
   tarjetas de sus documentos (número, vencimiento); cada documento dice de
   quién es. Los enlaces de pareja actuales se quedan. Cambio de formato:
   primero `contrato.md`, luego Android.
2. Plantilla «Documento de identidad»: tipo (cédula, RIF, partida de
   nacimiento, pasaporte, licencia, residencia), país, número, emisor,
   fechas y MRZ. Identidad gana nacionalidad, lugar de nacimiento, sexo y
   biografía. Campos de persona según `autocomplete` HTML, schema.org
   `Person` y vCard; direcciones por país con los datos de libaddressinput.
3. Adjuntos cifrados (P5) para fotos y PDF del documento.
4. OCR local: primero la MRZ (ICAO 9303), después Tesseract para precargar
   campos que el usuario revisa.
5. El bus entrega campos de la identidad, no solo de inicios de sesión, con
   aprobación por campo.

## P2. Salud de la bóveda y migración

- **Panel de salud local**: contraseñas débiles, repetidas (ignorando los
  elementos vinculados entre sí) y caducadas, sin red. Llevar a Core lo bueno de
  `experiments/kp-login-analysis`, `experiments/kp-url-sanitizer` y
  `../kryptopass-login-engine` (TypeScript) con un plan aprobado, como pide
  `AGENTS.md`. Consultar HIBP (k-anonimidad) solo como opción y respetando la
  regla de VPN.
- **Búsqueda difusa** dentro de `kp-search` (p. ej. `nucleo`) sobre título,
  dominio, usuario y carpeta. Ctrl+F ya existe (acción `find`).
- **Importadores**: `kp-import/src/importers/` solo tiene `proton/`. Añadir
  Bitwarden (JSON/CSV), KeePass (`.kdbx`) y el CSV de Chrome/Firefox.
- Importación de Proton: convertir las notas «Tags: Auto-saved» en etiquetas
  reales y limpiar la nota.
- Generador: comprobar si `kp-generator` cubre frases Diceware y entropía antes
  de pedir nada nuevo.

## P3. Deuda y arquitectura

Decisión del 2026-12-12: toda funcionalidad compleja que se pueda abstraer vive
en una crate (o librería C++) con una sola responsabilidad, y esa crate usa
otras especializadas para lo transversal (textos, sistema de archivos,
formatos). No una crate por función: se extrae cuando hay reglas o casos borde
propios, se usa en más de un sitio y se puede probar sin Qt, GnuPG ni red.
OpenPGP (`kp-openpgp`) y núcleo compartido con Android (`kp-ffi`): plan en
revisión en [`plan-openpgp-y-nucleo-compartido.md`](plan-openpgp-y-nucleo-compartido.md). Nada
de textos para mostrar sueltos: pasan por la crate de i18n. Antes de mover
código, auditar y escribir el mapa de crates objetivo. Candidatos:

- **`kp-i18n`**: hoy hay tres implementaciones (`src/i18n.rs` con KI18n,
  `kp-backend/src/i18n.rs` con traductor instalado, `kp-pinentry/src/i18n.rs`
  con gettext) y `%1` sustituido a mano (`kp-approval` `fill()`, `trf`). El
  runner de KRunner (acciones y `.desktop`) tiene textos en español fijo y
  espera a esta crate.
- **`kp-backend`** (~6300 líneas) mezcla almacenamiento, OpenPGP,
  aprobaciones, catálogo de identidades e iconos: partir por dominio.
- **Controladores Qt con reglas dentro**: `secrets_controller.rs` (959 líneas),
  `peers_controller.rs` (796). La lógica baja a crates; el controlador adapta.
- **Iconos de entradas** (`kp-backend/.../entry_icons.rs`,
  `kp-core/src/domain/entry_icon.rs`): crate propia; HTML con un parser
  dedicado.
- **Sistema de archivos**: rutas, recorrido, escritura atómica y permisos en
  una crate común (`kp-backend/src/storage/paths.rs`, `read_dir` sueltos,
  `openat` de `kp-browser/src/persistence.rs`).
- **KRunner**: `Candidates` y `Copy` abren la bóveda en el hilo de Qt (ahora una
  vez por sesión).
- Duplicados pequeños: nombre por defecto del dispositivo (dos sitios en
  Desktop, dos en Android) y hex de `DeviceId` en Android.

Core y Android:
- **Plantillas sin control de divergencia.** `protocol.proto` está copiado en
  `kryptopass-android/core-protocol` con comprobación SHA-256
  (`protocol-schema.sha256`); las plantillas XML (`kp-template/templates/`
  frente a `template-core/src/main/resources/.../builtin/`) y sus traducciones
  no tienen ninguna. Mínimo, el mismo hash; ideal, una sola fuente.
- **Código muerto en Android**: `VaultScreen`, `TypePickerScreen`,
  `EntryDetailScreen` (`ui/VaultScreens.kt`) y `KeyListScreen`,
  `KeyDetailScreen` (`ui/KeyScreens.kt`) no se usan fuera de su archivo; las
  reales son las `Real*`. Revisar `LocalVaultScreens.kt` y `PreviewModels.kt`.
- **`reference-qt/`** en Android: el README lo marca histórico; archivarlo.

Documentación: `docs/sin-revisar/` de Desktop tiene 54 archivos. Separar lo
vigente (`specs/`) de lo archivado (`archive/`), para que ningún agente
implemente sobre un plan viejo.

## P4. Lanzamiento

- **Extensión de navegador**: existe como fork en
  `../experimentos/keepassxc-browser`, ya apuntando a `org.kryptopass.browser`
  (ID de Firefox `org.kryptopass.browser@kryptopass.org` en `Cargo.toml`).
  Pasarla a un repo propio con plan aprobado, probarla contra
  `kryptopass-browser-proxy` y publicarla en AMO y Chrome Web Store.
- **Empaquetado**: no hay PKGBUILD (AUR), Flatpak ni receta F-Droid. Flatpak
  necesita permisos para gpg-agent y Native Messaging.
- **kryptopass.org**: solo `index.astro` y `404.astro`. Faltan instalación,
  arquitectura y modelo de amenazas.
- **Idiomas de Desktop**: `po/` solo tiene `es` y el `.pot`.

## P5. Después de la v1.0

- **Registro de accesos** («qué proceso pidió qué clave y cuándo») con los datos
  que ya da `kp-approval`. Es un dato sensible: cifrado en la bóveda, nunca en
  logs.
- **Adjuntos cifrados**: cambio de formato; primero el contrato de Sync, luego
  Android (es un igual, no un cliente).
- **`kp-cli`** (`kp get`, `kp totp`, variables de entorno).
- **Agente SSH** que sirva las claves SSH ya guardadas (hoy no existe).
- **Passkeys (WebAuthn).**
- **El teléfono como control remoto (idea, por decidir)**: un solo centro de
  aprobaciones en el dueño de la bóveda. Las peticiones de gpg-agent y las del
  bus (`org.kryptopass.Vault`) van a la misma cola y se muestran a la vez en la
  ventana local y en el teléfono; vale la primera respuesta. Opcional: los
  secretos solo se aprueban en el teléfono. Cambio de formato: primero
  `contrato.md`.

Descartado por ahora: Secret Service (`org.freedesktop.secrets`), porque KWallet
ya cumple ese papel en Plasma y sería un proyecto entero; Auto-Type en Wayland,
porque el portal pide permiso en cada sesión.

## Hecho el 2026-12-13

- **QR único `kp2:`** (protobuf `PairingOffer`, códec en `kp-protocol`, Android
  vía `kp-ffi`): invitación o reconexión, hasta 16 direcciones LAN y el
  servidor con su sala. Desktop escucha en todas las interfaces activas (VPN
  incluidas; sin loopback, puentes ni `fe80::`) o en la elegida, tanto al
  emparejar como para reconectar, y vuelve a enlazar si cambian. El teléfono
  prueba las direcciones a la vez (RFC 8305, 250 ms) y, a los 3 s sin
  respuesta, usa el servidor. `100.64/10` cuenta como red local.
- **Ajustes de red de Desktop**: «Solo por VPN», «Red local con VPN» y una
  línea de estado; el servidor; en Avanzado la interfaz LAN y, solo en
  depuración, relay-only y el emulador. Fuera «Seguir sistema», «Ocultar mi
  IP» y la elección de vía. Guardado en `network-settings-v3.json`, con la
  misma regla que el teléfono.
- **Formatos viejos borrados**: `kpdev1`, `kpdevr1`, `kplan1`, `kpnet1` y
  `kpauto1`. El emulador usa `kp2:` con `127.0.0.1`.
- **`RouteAnnouncement`** (tipo 33): tras el saludo de sesión, también por
  LAN, Desktop envía su servidor y sala para ese teléfono (la guardada si es
  del servidor actual, si no una nueva); el teléfono la guarda como ruta de
  Internet sin tocar la de LAN. Desktop acepta el mensaje pero aún no guarda
  rutas ajenas. Falta probar en el teléfono.
- **Servidor de señalización** en Desktop: un solo host para relay y broker
  TURN, con «Comprobar» (relay, TURN disponible o equipo fuera de la lista de
  acceso). Ya no depende de `KP_TURN_BROKER_ORIGIN`.
- **Crate `kp-net`**: interfaces, guarda de rutas, regla de los dos
  interruptores y comprobación de candidatos VPN. Android la usa vía `kp-ffi`
  en lugar de su copia en Kotlin; probado en el teléfono con Proton (LAN con
  VPN, reconexión autenticada).
- **Android**: emparejamiento y sesión en Rust (`kp-ffi`, paso 1); VPN usable
  con Proton (no saltable) en LAN e Internet.

## Hecho el 2026-12-12

- **Checkmarx One** en tres proyectos dentro de la aplicación «KryptoPass»
  (criticidad 5, etiquetas, exclusiones, secretos con historial, Scorecard,
  comentario obligatorio). 126 hallazgos revisados contra el código, todos
  «No explotable» con su justificación; Dependabot 50 (`rsa`, Marvin) cerrada:
  solo se lee la parte pública de las claves SSH.
- **`conflicts.rs`**: el log de la vista de conflictos registra solo la etapa
  (`ProjectionStage`), nunca el error de origen.
- **Core**: lints que exigen `// SAFETY:` y una operación por bloque `unsafe`,
  con todos los bloques documentados; crate `kp-process` extraída de
  `kp-approval` (identidad de procesos, cadena de padres, PID fijado por hora de
  arranque); `effective_uid()` sustituye 19 `geteuid` y ya no usa `unsafe`.
- **KRunner** integrado: ningún secreto cruza el bus; el runner solo atiende a
  `krunner` y `plasmashell`, `/Runner` solo al `kryptopass-krunner` instalado
  junto a la app; campos y acciones desconocidos rechazados; candidatos una vez
  por sesión. Ver `escritorio-kde/instancia-unica-e-interfaz-dbus-v1.md`.
- **OpenPGP**: claves nuevas Ed25519 con subclaves Cv25519 y Ed25519; aviso de
  publicación por servidor; zona de peligro; borrado bloqueado para la clave de
  la bóveda sin copia; «Add UID…».
- **Personas**: filas compactas con menú, un solo estado vacío, «Add Person…»
  que asigna claves sin persona (todo o nada, nunca una propia); «Contactos
  KDE» como fila en «General and Access».
- **Dispositivos**: anuncian su nombre en `SessionHello.device_name` (campo 10,
  0..64 bytes, saneado), en Desktop y Android.
- **Lista y detalle**: sin «Results: %1»; «Search "x" in All Items (n)»;
  estado vacío en el detalle; TOTP en ámbar (<5 s) y rojo (<3 s); halo en
  favicons; estrella de favorito; menú ⋯; tarjetas vacías ocultas; editar y
  borrar carpeta en su menú contextual.
- **README** de producto con capturas nuevas de un perfil de demostración.
