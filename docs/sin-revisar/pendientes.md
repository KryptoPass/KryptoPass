# Pendientes

Estado al 2026-12-12, común a Desktop y Android. Se actualiza al cerrar o abrir
trabajo; las reglas de trabajo están en `AGENTS.md` de cada repo.

## 0. Vista OpenPGP de Desktop (revisiones externas del 2026-12-12)

Comprobado contra el código el mismo día. Lo que ya existe no se repite.

Interfaz:
- «Add Identity…» significa dos cosas: en la cabecera (`EntryDetailPane.qml`)
  crea o importa una clave; en `IdentityKeys.qml` añade un UID. Renombrar la
  primera a «New Key…» (pareja de «Import OpenPGP Key…») y la segunda a
  «Add UID…».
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
- `create_key` pide el algoritmo «default» de GnuPG: con el mínimo aceptado
  (2.2.45) es RSA 3072, no Ed25519. Pedir `ed25519`/`cv25519` explícitos,
  primaria solo para certificar y subclaves separadas para firmar, cifrar y,
  opcional, autenticar. Hoy la primaria firma y certifica. La caducidad
  propuesta ya es 1 año.
- Tarjeta de higiene en «Seguridad y recuperación», sin alertas permanentes:
  clave de la bóveda sin caducidad, RSA de menos de 3072 bits o el mismo
  material para firmar y cifrar.

Personas:
- Buscar una clave por correo (WKD y servidores). Hoy solo se traen claves por
  huella completa o del servidor configurado (`KeyAddressBook.qml`).

Personas (`KeyContactsOverview.qml`, segunda revisión del mismo día):
- «People» sale cuatro veces (barra lateral, lista, cabecera del detalle,
  título interno) y la cabecera muestra «Manage People» estando ya dentro.
  Quitar el título interno y ese botón.
- Doble estado vacío: «No keys in this view» en la lista y «No people.» con
  tres botones arriba en el detalle. Un solo `Kirigami.PlaceholderMessage` que
  diga para qué sirve y ofrezca buscar por correo e importar clave pública.
- Decidir el modelo: una persona es un contenedor de varias claves (así lo
  usa `identidades-desktop.md`). Entonces «Add Person…» debe permitir pegar o
  buscar la clave en el mismo diálogo, para no crear personas vacías. Hoy hay
  «Add Person…», «Import Public Key…» y, en la barra global, «Import OpenPGP
  Key…».
- La tarjeta de Sync muestra «Device 5c6173e06104» cuando no hay nombre local
  (`trf("Device %1")`). Mostrar el nombre que anuncia el dispositivo y dejar
  el id corto en texto secundario o tooltip.

Seguridad y recuperación (`IdentitySecurity.qml`):
- «Apply Existing…» (revoca con un certificado guardado) está al lado de
  «Create…». Moverlo a la zona de peligro, dentro del flujo de «Revoke Key…»
  («Revocar ahora» / «Aplicar certificado guardado»).
- «Revoke Key…» y «Delete from Keyring…» tienen el estilo de los botones
  seguros. Estilo destructivo y una línea con la diferencia (revocar invalida
  para siempre; eliminar solo borra de este equipo). Si es la clave activa de
  la bóveda, bloquear el borrado o pedir confirmación fuerte mientras la
  copia esté pendiente.
- Tras exportar la copia o generar el certificado, pasar de naranja a verde
  con la fecha. Comprobar si la fecha se guarda hoy; si no, guardarla.

Servidores y firmas (`IdentityServers.qml`):
- «View on the Web» está en la cabecera y hay dos servidores: un enlace
  externo por fila.
- La confirmación de «Publish…» es la misma para todos. Decir lo propio de
  cada uno: keys.openpgp.org pide confirmar el correo y permite retirarlo;
  keyserver.ubuntu.com publica nombre y correo para siempre.
- Comprobar que en la clave de otra persona aparece certificar y ajustar la
  confianza. «Certify…» ya existe en el menú de cada UID (`canCertify`); falta
  verlo funcionando en Personas.

Contactos KDE (`KeyContactPanel.qml`, pestaña propia en `KeyDetail.qml`):
- Pestaña casi vacía con acciones de la agenda que no son de una clave.
  Sustituirla por una fila en «General and Access» («Contacto KDE: sin
  vincular · Vincular…») y llevar «Refresh Address Book», «New Contact» y
  «Open KDE Contacts» a Personas. Con contacto vinculado, usar su foto en la
  cabecera. Quedan tres pestañas.

Ya hecho, no pendiente: copiar la clave pública SSH (menú de cada subclave) y
la caducidad sugerida de 1 año al crear una clave.

## 0b. KRunner (sin commit en el árbol de trabajo)

`krunner/`, `packaging/krunner/` y `src/runner_bridge.rs` aún no están
integrados. Antes de activarlo: `/Runner` del bus de sesión acepta a cualquier
proceso, que puede listar títulos y copiar contraseñas sin aviso; aceptar solo
al binario `kryptopass-krunner` instalado y rechazar campos desconocidos (hoy
copian la contraseña). Cada tecla abre la bóveda en el hilo de Qt. Textos en
español fijo, fuera de KI18n.

## 1. Pruebas profundas de Sync Desktop ↔ Android

Sync funciona entre Desktop y un teléfono real en el uso básico (confirmado por el
usuario el 2026-11-09). Faltan pruebas más profundas: conflicto editado en los dos
lados, borrado definitivo con un lado apagado, versiones opacas, carpetas y Sync
con la bóveda bloqueada. Se esperan bugs; no bloquean el trabajo en features.

## 2. Cabos sueltos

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
