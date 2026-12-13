# Pendientes

Estado al 2026-12-12, común a Desktop y Android. Se actualiza al cerrar o abrir
trabajo; las reglas de trabajo están en `AGENTS.md` de cada repo.

## A. Arquitectura: funciones en crates especializadas (2026-12-12)

Decisión: toda funcionalidad compleja que se pueda abstraer vive en una crate
(o librería C++) con una sola responsabilidad, y esa crate usa otras
especializadas para lo transversal (textos, sistema de archivos, formatos) en
vez de resolverlo en línea. No una crate por función: se extrae cuando hay
reglas o casos borde propios, se usa (o se usará) en más de un sitio y se
puede probar sin Qt, GnuPG ni red. Nada de textos en español ni en inglés
sueltos para mostrar: los mensajes pasan por la crate de i18n.

Primero, auditar el estado (qué hay, qué se repite, qué se resuelve en línea)
y escribir el mapa de crates objetivo antes de mover código. Candidatos vistos:
- i18n: tres implementaciones (`kryptopass-desktop/src/i18n.rs` con KI18n,
  `kp-backend/src/i18n.rs` con un traductor instalado y
  `kp-pinentry/src/i18n.rs` con gettext) y `%1` sustituido a mano en varios
  sitios (`kp-approval` `fill()`, `trf`). Una `kp-i18n` con `tr`, `trf`,
  `tr_noop`, plurales y el enganche al catálogo; idealmente el núcleo
  devuelve códigos tipados y el texto se elige en el borde.
- `kp-backend` (~6300 líneas) mezcla almacenamiento, OpenPGP, aprobaciones,
  catálogo de identidades e iconos de entradas: partir por dominio.
- Controladores Qt con reglas dentro (`secrets_controller.rs` 959 líneas,
  `peers_controller.rs` 796): la lógica baja a crates, el controlador solo
  adapta.
- Iconos y miniaturas de entradas (`kp-backend/src/infrastructure/entry_icons.rs`,
  `kp-core/src/domain/entry_icon.rs`): carga, normalización y caché como
  crate propia; si hay que leer HTML, un parser dedicado, nunca a mano.
- Sistema de archivos: rutas, recorrido de carpetas, escritura atómica y
  permisos en una crate común (hoy `kp-backend/src/storage/paths.rs` y
  usos sueltos de `read_dir`).
- Duplicados pequeños que ya dieron bugs: nombre por defecto del dispositivo
  (dos sitios en Desktop, dos en Android), hex de `DeviceId` repetido en
  Android. En Android, el mismo criterio con módulos Gradle.

## 0. Vista OpenPGP de Desktop (revisiones externas del 2026-12-12)

Comprobado contra el código el mismo día. Lo que ya existe no se repite.

Interfaz:
- Cambiar la caducidad de la primaria no toca las subclaves y el diálogo solo
  lo dice (`KeyOperationDialog.qml`). Ofrecer en el mismo diálogo aplicarla
  también a las subclaves activas.
- Indicador de dónde está la clave privada en cada clave y subclave: en este
  equipo, solo stub (offline) o tarjeta. `KEYINFO` ya da tarjeta presente o
  ausente (`kp-keyring/src/agent.rs`); falta el stub y la UI.
- Decidir: texto junto a la nube de Sync en la barra de estado («Sincronizado ·
  1 dispositivo», «Solo local»). Hoy solo hay palabras cuando algo requiere
  atención, a propósito; choca con la regla de no poner texto de relleno.

Criterio OpenPGP:
- Tarjeta de higiene en «Seguridad y recuperación», sin alertas permanentes:
  clave de la bóveda sin caducidad, RSA de menos de 3072 bits o el mismo
  material para firmar y cifrar.

Personas:
- Buscar una clave por correo (WKD y servidores). Hoy solo se traen claves por
  huella completa o del servidor configurado (`KeyAddressBook.qml`).

Personas, lo que queda de la segunda revisión:
- El estado vacío solo ofrece «Add Person…» o «Import Public Key…»; añadir
  «Buscar por correo» cuando exista (punto anterior).
- La cabecera conserva «All People» para volver a la lista desde una
  persona; se puede quitar si la lista de la izquierda basta.
- El nombre del dispositivo vive solo en memoria: tras reiniciar se ve el id
  corto hasta la siguiente conexión. Guardarlo si molesta.

Servidores y firmas (`IdentityServers.qml`):
- Comprobar que en la clave de otra persona aparece certificar y ajustar la
  confianza. «Certify…» ya existe en el menú de cada UID (`canCertify`); falta
  verlo funcionando en Personas.

Contactos KDE: falta «New Contact» (solo estaba en la pestaña quitada) y usar
la foto del contacto vinculado en la cabecera.

Hecho el 2026-12-12: claves nuevas Ed25519 (primaria solo certifica) con
subclaves Cv25519 de cifrado y Ed25519 de firma, también al añadir subclaves;
aviso de publicación propio de keys.openpgp.org y de los servidores que
sincronizan; zona de peligro con botones destructivos, «Apply Certificate…»
fuera de la fila de «Create…» y borrado bloqueado para la clave de la bóveda
sin copia; «Add UID…» en vez del segundo «Add Identity…».

También el 2026-12-12: Personas sin título repetido, filas compactas con
menú, un solo estado vacío y «Add Person…» que exige elegir al menos una
clave sin persona (se asignan en la misma edición, todo o nada, nunca una
propia); los dispositivos anuncian su nombre en `SessionHello.device_name`
(campo 10, 0..64 bytes, saneado) y se muestra si no hay alias, en Desktop y
Android; «Contactos KDE» pasa de pestaña a fila en «General and Access».

Ya existía: copiar la clave pública SSH (menú de cada subclave), caducidad
propuesta de 1 año, fecha de la copia y del certificado en verde, y «View on
the Web» abre un menú con cada servicio por nombre.

## 0a. Vista de elementos de Desktop (revisión externa del 2026-12-12)

Lista (`EntryListPane.qml`):
- Cuentas repetidas indistinguibles: el subtítulo es siempre «carpeta · tipo»
  (`subtitleText`, línea ~277), así que cuatro `google.com` se ven iguales.
  Subtítulo = usuario o correo en inicios de sesión, primera línea en notas.
  A planear: la lista solo tiene metadatos (`ItemState`: título, carpeta,
  plantilla, icono); el usuario está en el contenido cifrado. Hace falta un
  campo de subtítulo en el sobre de estado (sync, merge de conflictos,
  columna local en claro como el título, Android) o descifrar para la lista.
  La carpeta como punto de color o chip solo en «All Items»; icono pequeño si
  tiene TOTP.

Detalle (`SecretDetail.qml`, `DetailActionBar.qml`, `Main.qml`):
- Notas importadas con «Tags: Auto-saved» / «Tags: TOTP,Auto-saved» en texto:
  el importador debería convertirlas en etiquetas reales (chips) y limpiar la
  nota.

Hecho el 2026-12-12: sin «Results: %1» en la cabecera; «Search "x" in All
Items (n)» cuando la sección no tiene coincidencias; estado vacío en el
detalle sin selección; TOTP con texto y barra en ámbar (<5 s) y rojo (<3 s),
con barra propia porque Breeze ignora el color de `ProgressBar`.

También: halo uniforme y tenue en todos los favicons e imágenes (claro en tema
oscuro, oscuro en claro, `EntryIcon.qml`); estrella de favorito con contorno o
rellena en ámbar, sin el estado pulsado; «Move…» y «Create Linked Item» en un
menú ⋯; la tarjeta de versiones solo con versiones; editar y eliminar carpeta
en su menú contextual (también con la tecla Menú o Mayús+F10). Falta verlo en
la app y ajustar la intensidad del halo.

Visto en las capturas del perfil de demostración (2026-12-12):
- «Contacto KDE» se queda en «Reading…» con «Link…» desactivado: el
  controlador de contactos no sale de `busy` (¿sin Akonadi en ese perfil?).
- La identidad creada en la primera ejecución se llama «KryptoPass» y muestra
  «Sin correo electrónico»: pedir un nombre o tomarlo de la cuenta.
- `AGENTS.md` dice que la transferencia de claves privadas es una función de
  la app, pero `kp-devices` (`start.rs`), `kp-peers` y
  `synthetic_key_transfer.rs` la apagan en release (`cfg!(debug_assertions)`).
- `packaging/screenshots/vault.png` (AppStream) sigue siendo la captura vieja.

Siguientes revisiones propuestas: diálogo de edición y estado de Android.

## 0b. KRunner

Hecho el 2026-12-12: los dos saltos comprueban quién llama con la crate nueva
`kp-process` (extraída de `kp-approval`): el runner solo acepta a `krunner` y
`plasmashell`, y `/Runner` solo al `kryptopass-krunner` instalado junto a la
app; un campo o acción desconocidos ya no copian la contraseña; los candidatos
se piden una vez por sesión (máx. 30 s), no en cada tecla. Ver
`docs/escritorio-kde/instancia-unica-e-interfaz-dbus-v1.md`.

Falta:
- Textos del runner (acciones y `.desktop`) en español fijo, fuera de KI18n.
  Encaja con la crate de i18n compartida de la sección A.
- `Candidates` y `Copy` siguen abriendo la bóveda en el hilo de Qt (ahora una
  vez por sesión, no por tecla).
- Probarlo instalado (`just install`): KRunner, Kickoff y un `busctl` ajeno,
  que debe quedar rechazado en el log.

## 1. Pruebas profundas de Sync Desktop ↔ Android

Sync funciona entre Desktop y un teléfono real en el uso básico (confirmado por el
usuario el 2026-11-09). Faltan pruebas más profundas: conflicto editado en los dos
lados, borrado definitivo con un lado apagado, versiones opacas, carpetas y Sync
con la bóveda bloqueada. Se esperan bugs; no bloquean el trabajo en features.

## 2. Cabos sueltos

- `just test-items` falla al importar `metadata` (`ui/tests/run_item_types.py`).
- `just test-sync-session` (Android) apunta a `SyncSessionTest`, que ya no existe.
- Docs en `docs/sin-revisar/` citan `just pairing-lab` y `--pairing-lab`.

## 3. Transferencia de la identidad OpenPGP teléfono → Desktop

Implementada en ambos lados (`../kryptopass-android/docs/key-transfer-v3.md`,
`kp-devices/src/synthetic_receive.rs`). Falta validarla en el teléfono real:
importación create-only en GnuPG, aceptación local en Desktop y recibo con
desafío.

## 4. Bloqueo de claves y Sync

`docs/plan-bloqueo-claves-sync-2026-10-25.md` es una propuesta sin implementar:
clave principal cambiable y acceso por clave. La pausa de Sync al bloquear se
descartó el 2026-11-07: Sync sigue bloqueado y solo espera el listado de lo
recibido, con aviso de la clave pendiente.

## 5. Tests y revisión de seguridad

- Las suites del modelo anterior se borraron; faltan pruebas de los adaptadores
  UI de Desktop y de la recuperación LAN real.
- Dispositivos y transferencia de claves ya existen fuera de debug: falta la
  revisión de seguridad independiente.
- Android: validar Keystore y biometría de producción en un teléfono real.

## Administración de identidades (2026-11-10)

Desktop ya ofrece identidades propias, personas con varias identidades, usos por
componente, protección y publicación por servidor. Ver
[identidades-desktop.md](identidades-desktop.md). La validación funcional queda a
cargo del usuario, incluyendo tarjeta, copia SSH, publicación real y bloqueo del
agente. Los nombres, agrupaciones y usos son metadatos locales: sincronizarlos con
Android requiere primero diseñar su formato compartido. Las etiquetas no conceden
permisos de automatización ni prueban accesos a servicios externos.

## Red entre iguales (2026-11-11)

Pedido por el usuario: todos los dispositivos propios se sincronizan entre sí
directamente, sin intermediario obligatorio y vinculando cada dispositivo una
sola vez. Orden acordado:

1. **Teléfono como anfitrión.** «Mostrar mi código» funciona por relay y LAN
   (corregidos el 2026-11-11: socket del relay cerrado al llegar el invitado y
   validación de `WebRtcTransport` que rechazaba el rol de anfitrión). Falta
   validar de punta a punta y avisar en la hoja cuando el relay cae.
2. **Desktop se une a un código.** «Introducir código» en Desktop, para vincular
   desde el teléfono sin cámara. Android ya permite copiar el código.
3. **Varias sesiones a la vez.** Hoy cada lado tiene una (`activeSession` en
   Android, `session_active`/`active_device_id` en Desktop). Mapa de sesiones por
   dispositivo; aprobaciones, Sync y transferencias por sesión; papeles
   simétricos por pareja (si ambos llaman, gana la del `device_id` menor).
4. **Presentaciones.** Un dispositivo de confianza envía por la sesión
   autenticada una presentación firmada de los que conoce (id, nombre, rutas).
   El presentado se conecta cuando puede; Noise comprueba la identidad y la
   confianza se concede con una aprobación local de un toque en cada lado, sin
   QR ni emojis. Las rutas nunca conceden acceso. Sin reenvío de versiones de
   terceros: la confianza de autores sigue siendo explícita y no transitiva.
5. **Regla de VPN.** Rediseñar como modo explícito: con VPN activa, WebRTC, ICE
   y TURN salen por la VPN; se bloquea solo si no se puede garantizar, y la UI
   dice por qué. Hoy `VPN_COVERAGE_UNVERIFIABLE` lo bloquea todo en silencio.

Todo queda sujeto a la revisión de seguridad independiente (§5).
