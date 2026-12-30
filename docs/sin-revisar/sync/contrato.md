# Sync: contrato

Estado: diseño acordado el 2026-10-29. Implementado en Desktop (pasos 1 a 5 de
§9) y en Android (paso 6). El 2026-11-09 el usuario confirmó que Sync funciona
entre Desktop y un teléfono real en el uso básico; faltan pruebas más profundas
(conflictos, borrado definitivo con un lado apagado, versiones opacas).

**Pendiente de implementar, acordado el 2026-12-24:** dispositivos certificados,
permiso por versión, objetos apartados y recuperación de borrados (§4, §5 y
§6), y padres por hash (§2). Reemplaza lo anterior en el mismo formato: no sube
ninguna versión, no se lee lo viejo y las bases de datos se reinician. El código
actual todavía acepta autores desconocidos sin comprobar su firma.

Sustituye al ledger, al
espejo de Desktop y a `kp-vault`, ya eliminados. No hay datos en producción: el
formato anterior se reemplaza sin migración ni código para leerlo, y los dos
lados empiezan de nuevo. La bóveda vieja de Desktop (`kryptopass.sqlite3`) no se
abre ni se modifica; la nueva es `vault.sqlite`.

Contrato común de Desktop (Rust) y Android (Kotlin). Cualquier cambio de formato
se registra aquí antes de implementarlo en un lado.

## 1. Modelo

- **No hay bóveda.** Hay claves OpenPGP, todas iguales, y secretos cifrados para
  una o varias. Un dispositivo puede tener varias claves privadas, o ninguna de
  las de un ítem.
- **Un ítem es un grafo de versiones inmutables.** Cada versión nombra a sus
  padres: ninguno la primera, uno una edición, dos o más un merge. Las versiones
  sin hijos son las cabezas; más de una es un conflicto que decide la persona.
- **El grafo local es la historia que se sincroniza.** Una versión creada en un
  dispositivo y la misma recibida en otro son el mismo objeto, byte a byte. No
  hay un ledger aparte ni un estado que adivine qué lado cambió.
- **Sincronizar es intercambiar las versiones que faltan.** Nada se sobrescribe y
  nada gana por llegar después.
- **Quien trae un cambio no responde por él.** La vinculación autentica el
  transporte. Cada objeto lleva la prueba de quién lo hizo y de que podía
  hacerlo (§4), llegue por donde llegue.
- **Borrar definitivamente borra todo.** Desaparecen todas las versiones del
  registro, con su historia; solo queda una marca de borrado sin contenido
  (§5).

## 2. La versión

Un objeto firmado por el dispositivo que la escribió:

| Campo | Tipo | Notas |
|---|---|---|
| `record_kind` | u8 | 1 ítem, 2 carpeta |
| `record_id` | 16 B | UUID v4 aleatorio del ítem o carpeta |
| `version_id` | 16 B | UUID v4 aleatorio |
| `parents` | 0..16 × (16 B + 32 B) | `version_id` y hash de cada padre; únicos, en orden de `version_id` ascendente |
| `author` | 32 B | `DeviceId` del dispositivo que firma |
| `clock_millis` | u64 | reloj híbrido (§2.3) |
| `clock_counter` | u32 | |
| `recipients` | 1..32 × (20 o 32 B) | huellas primarias OpenPGP, únicas y ordenadas |
| `state` | bytes | estado cifrado (§2.1) |
| `content_hash` | 32 B o vacío | SHA-256 del contenido cifrado (§2.2); solo en ítems |
| `attachments` | 0..16 × 32 B | SHA-256 de otros blobs que usa el estado; únicos y ordenados. Hoy ninguno: los iconos van aparte (§6.1) |
| `signature` | 64 B | Ed25519 estricta sobre los bytes canónicos |

Ningún id es todo ceros y `state` nunca está vacío.

**Bytes canónicos**, que son lo que se firma (los bytes protobuf no se firman):
`"org.kryptopass.sync.version\0"`, formato `u16 = 1` y los campos de la tabla en
ese orden: enteros big-endian, listas precedidas de su longitud `u16`, cada huella
y `content_hash` precedidos de su longitud `u8` (0 si no hay), y `state`
precedido de su longitud `u32`.

**Hash de la versión:** `SHA-256("org.kryptopass.sync.object\0" ‖ canónicos ‖ firma)`.
Es lo que anuncia el manifiesto. Dos objetos con el mismo `version_id` y distinto
hash son un error de colisión y nunca se aceptan.

Como cada versión firma el hash de sus padres, firmar una versión avala toda su
historia: no se puede cambiar un antepasado sin cambiar sus descendientes.

### 2.1 Estado cifrado

Un mensaje OpenPGP cifrado exactamente para `recipients`, sin `encrypt-to`
implícitos. Su texto es JSON, como máximo 64 KiB:

- **Ítem:** `{"schemaVersion":1, "title", "folder": uuid|null, "favorite",
  "trashed", "template", "icon": null | {"site": host} | {"custom": sha256}}`.
  Es solo una referencia: la imagen viaja aparte (§6.1). `site` es un host público
  en minúsculas; `custom`, el SHA-256 de una imagen en 64 dígitos hexadecimales en
  minúsculas. Con `null`, la interfaz pone el del tipo de ítem.
  La plantilla va aquí para listar el ítem sin descifrar su contenido.
- **Carpeta:** `{"schemaVersion":1, "name", "parent": uuid|null, "icon",
  "color", "defaultRecipients": [huellas]}`.

El título y la carpeta van cifrados: un dispositivo vinculado sin la clave del
ítem no ve ni su nombre. Cifrar solo usa claves públicas, así que renombrar,
mover o marcar favorito no pide contraseña.

### 2.2 Contenido cifrado (blob)

El contenido del ítem (sobre del códec de plantillas, `schemaVersion` 1) se cifra
para los mismos `recipients` y se guarda **por su SHA-256**. Una versión que solo
cambia el estado reutiliza el `content_hash` de su padre: el contenido no se
vuelve a cifrar ni a enviar.

Límite: contenido ≤ `MAX_CIPHERTEXT_BYTES` (2 MiB + 256 KiB).

### 2.3 Reloj

`(clock_millis, clock_counter)` es un reloj lógico híbrido: siempre posterior al
de todos los padres, aunque el reloj del equipo vaya atrasado. Solo sirve para
preseleccionar el lado más reciente en un conflicto. **Nunca decide un merge.**
Una versión recibida conserva el reloj de su autor.

## 3. A quién se envía cada versión

Cada vinculación tiene un conjunto de claves K, el que muestra la interfaz de
«qué claves sincroniza este dispositivo». Se decide por registro: un registro se
ofrece a ese dispositivo, con todas sus versiones, si se cumple una de estas dos
condiciones:

1. alguna de sus cabezas tiene uno de sus `recipients` en K, y el dispositivo
   está certificado por esa clave (§4.1), o
2. alguna versión del registro ya se envió a ese dispositivo o se recibió de él.
   Cada almacén recuerda qué registros intercambió con cada dispositivo.

La condición 2 hace visible una pérdida de acceso. Si un ítem deja de estar
cifrado para la clave del teléfono, el teléfono recibe la versión nueva, no la
puede abrir y muestra «ya no tienes acceso» en vez de conservar para siempre la
versión anterior. Lo que ya descifró no se le puede quitar.

Una marca de borrado (§5) se envía a todo dispositivo al que se haya enviado o
del que se haya recibido alguna versión del registro, y a los que cumplirían la
condición 1 con los `recipients` que lleva. A un dispositivo revocado no se le
envía nada, tampoco por la condición 2.

## 4. Confianza y recepción

### 4.1 Certificado de dispositivo

Una clave OpenPGP declara que un dispositivo escribe en su nombre:

| Campo | Tipo |
|---|---|
| `signing_public_key` | 32 B, Ed25519; de ella sale el `DeviceId` |
| `static_public_key` | 32 B, X25519 |
| `key` | huella primaria de la clave que certifica, 20 o 32 B |
| `created_at_millis` | u64, solo para mostrarlo |
| `signature` | firma OpenPGP separada, 1..8 KiB |

Se firman `"org.kryptopass.sync.device\0"`, formato `u16 = 1` y los campos
anteriores, con las reglas de §2. La firma vale si la hizo la clave primaria
`key` o una subclave suya de firma, y la clave no está revocada. Que caduque
después no invalida lo que certificó mientras valía. Firman y verifican GnuPG o
Sequoia.

- Hay un certificado por dispositivo y clave, y **cada dispositivo firma el suyo**
  con la clave privada que tiene. Así el certificado también prueba que la
  posee. Nadie certifica a otro: un dispositivo sin la clave la recibe antes por
  la transferencia de claves.
- Sin un certificado válido del otro lado para una clave de K, no se le ofrece
  nada por ella, ni metadatos. Lo comprueba Core, no la interfaz.
- `VaultKeys` es solo una pista para la interfaz. No activa Sync ni da por
  entregada una clave.
- Certificar y revocar piden siempre la contraseña de la clave, aunque
  gpg-agent la tenga guardada.
- Vincular dos dispositivos no certifica a ninguno por sí solo.

### 4.2 Permiso

Un dispositivo **puede escribir para una clave** si esa clave lo certificó y no lo
revocó (§4.4). El permiso se decide con lo que ya tiene quien recibe:

- **Versión con padres:** por cada padre, el autor puede escribir para alguna de
  las claves de los `recipients` de ese padre.
- **Versión sin padres:** el registro no existe aquí, y el autor puede escribir
  para una de sus `recipients` que además es una clave **aceptada**: con privada
  en este dispositivo, o de una persona que el usuario aceptó. Una segunda
  versión sin padres de un registro existente nunca se acepta.
- **Marca de borrado:** por cada cabeza local del registro, el autor puede
  escribir para alguna de sus claves. Si el registro no existe aquí, la marca
  queda apartada y se decide cuando llegue.

El dispositivo que entrega el lote no aporta ningún permiso.

### 4.3 Recibir

En este orden, en una sola transacción por lote:

1. Bytes canónicos válidos, límites y hash anunciado.
2. Si se conoce la clave pública del autor, por su certificado o por ser el propio,
   su firma Ed25519. Una firma falsa rechaza el lote y cierra la sesión.
3. El registro no tiene marca de borrado. Si la tiene, la versión se descarta
   sin guardarla; el lote se acepta igual, para que el emisor no la reenvíe.
4. Padres presentes, con el hash que nombra la versión, del mismo `record_id` y
   sin ciclos. Los lotes llegan en orden topológico. Un padre apartado cuenta
   como presente, pero aparta también a la versión, salvo por §4.4.
5. Blobs referenciados presentes, ya guardados o en el mismo lote, con su hash
   correcto.
6. Permiso (§4.2). Sin él, el objeto se **aparta**.
7. Se guarda la versión intacta, junto con sus blobs.
8. Grafo: si desciende de la cabeza mostrada, la cabeza avanza; si no, el
   registro queda en conflicto.

El ACK se envía solo después del commit. Volver a recibir una versión que ya
está guardada o apartada no hace nada.

**Apartados.** Un objeto apartado se guarda fuera del grafo, con el dispositivo
que lo trajo y un motivo fijo: `author-uncertified`, `key-not-accepted`, `no-permission`, `author-revoked`, `record-unknown` o
`parent-set-aside`. No se muestra como contenido, no borra nada y no se
ofrece a nadie. Cuenta como recibido, así que no detiene la sesión ni se vuelve a
pedir. Se decide otra vez cuando llega un certificado, una clave pública o el
registro que faltaba. Como máximo 1.024 objetos y 64 MiB por dispositivo que los
trae; al pasarse se quita el más antiguo.

### 4.4 Revocar un dispositivo

La clave que certificó firma `"org.kryptopass.sync.device-revocation\0"`,
formato `u16 = 1`, el `DeviceId`, `key` y `created_at_millis`. Es definitiva para
ese par; un dispositivo recuperado se vincula con una identidad nueva. Que se
revoque la propia clave OpenPGP tiene el mismo efecto sobre todo lo que certificó.

- **Antes de revocar,** el dispositivo que revoca avala lo que ya tenía del otro:
  por cada cabeza suya firma una versión hija con el mismo `state`,
  `content_hash`, `attachments` y `recipients`, y firma de nuevo sus marcas. No
  descifra nada.
- **Después,** una versión del revocado solo vale si tenía permiso (§4.2) sin
  contar la revocación **y** es antepasada de una versión de un dispositivo no
  revocado con permiso, que la avala por su hash. Lo demás queda apartado,
  también sus marcas de borrado. El reloj no cuenta, porque lo escribe su autor.
- Lo que un dispositivo aceptó antes de conocer la revocación se queda ahí. No
  se ofrece a otros hasta que un dispositivo con permiso lo edite o lo avale.

### 4.5 Lo que esto no evita

- Un dispositivo certificado y robado puede escribir y borrar lo suyo hasta que la
  revocación llegue a cada equipo. Para eso está §5.1.
- Quien tenga la clave privada **y** su contraseña puede certificar dispositivos y
  revocar los demás. La respuesta es revocar la clave OpenPGP.
- Un dispositivo que aún no conoce la revocación puede aceptar y avalar algo del
  revocado.

**Versiones opacas.** Si ninguna clave privada local está entre los
`recipients`, la versión se guarda y se reenvía igual, pero no se indexa. El
registro aparece como «no legible en este dispositivo». Al importar una clave
después, se indexan las versiones que ahora se pueden abrir, sin pedir nada a
otro dispositivo.

**Índice local.** Título, carpeta y flags de las versiones legibles se guardan en
claro solo en el almacén local, para la lista. Nunca viajan en claro.

## 5. Borrar y conflictos

- **Papelera:** es el flag `trashed` del estado; una edición normal y
  reversible. Es el único paso desde el que la interfaz ofrece borrar
  definitivamente.
- **Borrar definitivamente:** borra todas las versiones del registro, sus blobs
  (estado y contenido) y su índice local. Su icono propio, si nadie más lo usa,
  se borra a los 30 días.
  Del registro solo queda una **marca de borrado**, que no es una versión y no
  tiene título, contenido ni historia:

  | Campo | Tipo |
  |---|---|
  | `record_kind` | u8 |
  | `record_id` | 16 B |
  | `author` | 32 B |
  | `clock_millis`, `clock_counter` | u64, u32 |
  | `recipients` | huellas de la última versión, solo para enrutarla |
  | `signature` | 64 B, Ed25519 sobre `"org.kryptopass.sync.deletion\0"`, formato `u16 = 1` y los campos anteriores |

  Al recibirla, un dispositivo comprueba la firma y el permiso (§4) y borra lo
  mismo en una transacción, pasando por §5.1. La marca se conserva siempre: es lo que
  impide que un dispositivo que estuvo apagado resucite el registro con
  versiones viejas.
- **Edición sin conexión de un registro borrado:** se pierde. La versión llega,
  encuentra la marca y se descarta (§4). La marca no se deshace.
- **Carpeta borrada:** sus ítems pasan antes a su carpeta padre con una edición
  normal; la carpeta se borra con su marca. Así ningún ítem queda apuntando a una
  carpeta que no existe.
- **Lo que no se puede borrar:** lo que otro dispositivo ya descifró o copió, y
  las copias de seguridad hechas antes del borrado. Un dispositivo apagado borra
  cuando vuelve a conectarse y recibe la marca.
- **Conflicto:** se abre con las dos cabezas, su ancestro común y las
  diferencias campo por campo. La persona elige por campo, y se preselecciona lo
  que cambió en un solo lado. Si cambiaron los dos lados, se preselecciona el
  reloj más reciente, salvo en campos ocultos, que nunca se preseleccionan. El
  resultado es una versión con las dos cabezas como padres.
  - **Un cambio de destinatarios en los dos lados** va siempre a revisión, sin
    preselección.
  - **Un lado que este dispositivo no puede abrir** se rechaza con
    `conflict-unreadable`, y queda para un dispositivo que tenga la clave.

### 5.1 Recuperar lo que borró otro dispositivo

- Cuando se aplica una marca firmada por **otro** dispositivo, las cabezas del
  registro y sus blobs pasan a un almacén local de recuperación, cifrados como
  estaban. La historia anterior sí se borra. La interfaz avisa.
- Se conservan 30 días desde que se aplicó la marca, según el reloj de este
  dispositivo. Se pueden borrar antes a mano.
- Restaurar crea un **registro nuevo** con ese contenido, escrito por este
  dispositivo. El anterior sigue borrado en todas partes.
- La recuperación no se sincroniza ni entra en las copias de seguridad.
- Lo que se borra definitivamente en este dispositivo no pasa por aquí.

## 6. Sesión

Va sobre la sesión Noise ya autenticada, con las mismas reglas de turnos,
fragmentos, tiempos y fallo cerrado que la sesión de rondas existente.

- **Hello:** `device_id`, K, las huellas que este lado sincroniza con el otro, y
  los certificados propios para ellas (32 como máximo). Un certificado de otro
  dispositivo aquí cierra la sesión. Si los K de los dos lados no coinciden, se avisa
  en la interfaz; cada lado enruta con el suyo. No hay `vault_id`.
- **Confianza:** después del Hello y antes del manifiesto, cada lado envía en
  `SyncTrust` (tipo 14, hasta 64 por página), los certificados y
  revocaciones que conoce de los autores de lo que ofrece, y todas las revocaciones hechas por claves de K. Como
  máximo 1.024 entre los dos. Cada uno se verifica antes de guardarlo; el que no
  se pueda verificar, por ejemplo porque falta la clave pública, se ignora: se
  vuelve a recibir en cada ronda. Las revocaciones van primero. A un dispositivo
  sin certificado para una clave común no se le envía ninguno.
- **Manifiesto:** las cabezas que el emisor enviaría a este dispositivo según §3,
  como `(record_kind, record_id, version_id, version_hash)`, y sus marcas de
  borrado, como `(record_kind, record_id, deletion_hash)`, paginadas.
- **Petición y lote:** el receptor pide cabezas que le faltan; no pide versiones
  de registros que tiene borrados. El emisor envía la clausura de ancestros en
  orden topológico, en lotes de 32 objetos como máximo y 8 MiB. Cada lote lleva
  marcas de borrado, versiones y blobs; las marcas van primero. Un blob se
  incluye salvo que algún padre de la versión ya lo nombre: ese padre está en el
  receptor o viajó antes en la misma ronda. Si al receptor le falta un blob,
  rechaza el lote.
- Los mensajes protobuf `SyncRevision` y `SyncRevisionBatch` se sustituyen por
  `SyncVersion`, `SyncDeletion` y `SyncBatch` (con `repeated bytes blobs`), y el `vault_id`
  desaparece de todos los mensajes, sin campos reservados para lo anterior.

### 6.1 Iconos

Solo si los dos lados anuncian `icons_version` 1 en `SessionHello`, y solo para
las claves que sincronizan entre sí. No cambian ninguna versión ni entran en el
manifiesto.

- **Mensaje:** `IconsPart` (tipo 37, canal de datos). Lleva a trozos un mensaje
  OpenPGP para la clave `key`; el contenido lo escribe y lo lee `kp-icons`, la
  misma en los dos lados. Los trozos de un mensaje van seguidos y en orden, de
  1 B a 48 KiB y hasta 2.048. Uno fuera de sitio cierra la sesión.
- **Pedido** (`kind` 1): los iconos que le faltan a quien lo envía, o que le
  caducaron. Sale al conectar y cada vez que cambian los iconos en uso.
- **Respuesta** (`kind` 2): los que tiene el otro lado, o más nuevos. Quien no
  tiene ninguno no responde.
- Pedir y responder necesitan la bóveda abierta. Una respuesta que llega con la
  bóveda bloqueada se guarda sin abrir y se junta al desbloquear.
- Lo de una clave que la sesión no sincroniza se lee hasta el final y se descarta.

## 7. Dónde vive cada cosa

Los crates de dominio definen puertos (traits) y no dependen de SQLite. Solo
`kp-store` usa `rusqlite`, con una base de datos por ciclo de vida.

| Pieza | Crate | Notas |
|---|---|---|
| Versión, firma, códec, sesión, reconciliación, trait `SyncStore` | `kp-sync` | Sin SQLite. La sesión trabaja sobre `&mut dyn SyncStore`. |
| Trait `TrustStore`, identidades | `kp-identity` | Sin SQLite. |
| Ítems, conflictos, cifrado de estado y contenido, firma (puerto `Signer`) | `kp-core` | |
| `SyncStore` y bóveda local | `kp-store::vault` | `vault.sqlite` |
| `TrustStore` | `kp-store::trust` | `trust.sqlite` |
| Servicio de Sync por dispositivo, enrutado por K, indexado | `kp-app` | |
| Android | `sync-core` (Kotlin) | Mismo formato y reglas; su almacén implementa lo mismo. |

Las bases van separadas porque cambian por razones distintas: olvidar una
vinculación no toca la bóveda; `dev-reset` aparta los datos y deja el marcador
de confianza; resetear la confianza no borra ítems.

Desaparecen: `vault_id`, la clave ancla, el `Ledger` como almacén de bóveda,
`mirror.rs` con su archivo de estado y el sufijo «(copia del teléfono)», y el
crate `kp-vault`.

## 8. Decisiones

- **Carpetas:** se sincronizan como registros propios (`record_kind = 2`),
  cifradas para los destinatarios por defecto de quien las escribe; si no tiene
  ninguno, para sus claves privadas. Un dispositivo sin esas claves ve sus ítems
  en la raíz. Las versiones de carpeta no van a revisión: se muestra la cabeza
  legible con el reloj más reciente, y la siguiente edición local las une a
  todas. El orden entre carpetas hermanas es de cada dispositivo y no viaja.
  Si la carpeta padre que nombra una versión no se conoce aquí, o cerraría un
  ciclo, la carpeta se muestra en la raíz. Un ítem cuya carpeta todavía no ha
  llegado se muestra en la raíz y pasa a ella cuando llega. Al borrar una
  carpeta, sus subcarpetas pasan a su padre y sus ítems a la raíz.
- **Iconos:** el estado solo los nombra. Las imágenes van juntas en un mensaje
  OpenPGP por clave, fuera del grafo de versiones, y se piden cuando faltan (§6.1).
  Diseño: `kryptopass-core/crates/kp-icons/README.md`.
- **Vínculos entre ítems:** de momento solo locales. Más adelante, en el estado.
- **Autoría:** cada versión la firma el dispositivo, y la clave OpenPGP certifica
  el dispositivo. Así se sabe qué persona escribió sin pedir su contraseña en
  cada edición.
- **Clave perdida:** otra clave certifica de nuevo todos los dispositivos. Un
  dispositivo certificado no puede avalar una clave.
- **Retirada y borrado a la vez:** si alguien pierde el acceso y borra antes de
  enterarse, los dispositivos que aún no recibieron la retirada borran el registro
  y los demás apartan la marca. Donde se borró, se restaura desde §5.1.
- **Eventos de uso y poda del historial:** no se sincronizan. Podar un grafo
  compartido necesita su propio diseño; no se poda nada que otro dispositivo
  pueda necesitar como padre.

## 9. Orden de implementación

Los pasos 1 a 7 están hechos, sin probar aún entre dos dispositivos reales.
`VaultKeys` queda como pista: la interfaz solo da por probada una clave con el
certificado del dispositivo verificado.

1. Vectores comunes: padres por hash, certificado y revocación.
2. Pruebas que reproducen los ataques: autor inventado, identificador no
   compartido, certificado de otra clave, dispositivo revocado con fecha antigua,
   segunda raíz de un registro, `VaultKeys` con una clave ajena y cambio legítimo
   que llega por un tercero.
3. `kp-openpgp`: firmar y verificar certificados.
4. `kp-sync`: formato, permiso, apartados y `SyncTrust`; sale `lookup_history`.
5. `kp-store`: certificados, revocaciones, apartados y recuperación.
6. `kp-app` y Desktop: certificar al activar Sync, revocar, apartados y restaurar.
7. Android (`sync-core`) con los mismos vectores.
8. Reiniciar las bases de los dos lados y repetir las pruebas entre dispositivos.
