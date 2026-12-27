# API de D-Bus (v1)

Aprobada el 2026-12-13.

- Nombre en el bus: `org.kryptopass.Vault`
- Objeto: `/org/kryptopass/Vault`
- Interfaces: `org.kryptopass.Vault.Session`, `.Window`, `.Items`, `.Fill`,
  `.Save`, `.NewPassword`, `.Devices`, `.Approvals` y `.Generator`
- Quien tenga ese nombre es el único dueño de la bóveda: hoy la app de
  escritorio, mañana `kryptopassd`. Si nadie lo tiene, D-Bus arranca la app
  oculta y bloqueada.

## Qué se va y qué se queda

| Hoy | Destino |
|---|---|
| `/Vault` (widget de Plasma) | se va; lo sustituyen `Window` y `Session` |
| `/Runner` (KRunner) | se va; lo sustituye `Items` |
| activación de `org.kryptopass.desktop` (abrir otra instancia) | se queda |
| socket de aprobación de gpg-agent (`approval.sock`) | se queda, no es D-Bus |

## Niveles de acceso

| Nivel | Quién puede | Qué hace falta |
|---|---|---|
| **0 · Libre** | cualquier programa del usuario | nada |
| **1 · Estado** | cualquier programa del usuario | nada; nunca incluye datos de la bóveda |
| **2 · Lectura** | KRunner, widget y CLI propios; otro programa tras aprobarlo una vez | bóveda abierta |
| **3 · Secreto** | igual que el nivel 2 | bóveda abierta y aprobación por elemento |
| **4 · Escritura** | igual que el nivel 2 | bóveda abierta y aprobación por operación |

El programa que llama se reconoce por su ejecutable real, no por el nombre
que diga. Si la bóveda está bloqueada, todo lo de nivel 2 o superior falla
con `Locked` y no pide nada.

## Datos

```text
Item            // resumen; nunca lleva secretos
  id        texto   UUID
  kind      texto   login | card | note | identity | key
  title     texto
  user      texto   usuario o correo; vacío si no hay
  domain    texto   vacío si no hay
  folder    texto   ruta de la carpeta, "Trabajo/Bancos"
  fields    lista   campos que se pueden pedir: password, totp, note, number…
  icon_key  texto   clave opaca del icono: "theme:…" o "raster:…"; vacío si no hay

Icon            // icono normalizado de una entrada; nunca lleva secretos
  key       texto   misma clave que Item.icon_key
  kind      texto   theme | raster
  name      texto   nombre de icono del tema cuando kind = theme; vacío si no
  width     entero  ancho en píxeles (1..64) cuando kind = raster
  height    entero  alto en píxeles (1..64) cuando kind = raster
  row_stride entero ancho * 4
  rgba      bytes   RGBA8888, width * height * 4 bytes, máximo 16 KiB

Device
  id        texto   64 hex
  name      texto
  kind      texto   phone | desktop
  platform  texto   android | linux | windows | macos
  route     texto   lan | internet | none
  connected bool
  last_seen entero  segundos Unix; 0 si nunca
  sync      texto   idle | syncing | error

Approval        // petición esperando respuesta en la ventana del dueño
  id        texto
  kind      texto   gpg | secret | read | write
  program   texto   ejecutable real que pide
  item      texto   título del elemento; vacío si no aplica
  since     entero  segundos Unix
```

## Métodos

### `Session`: bloqueo

| Método o propiedad | Parámetros | Devuelve | Nivel |
|---|---|---|---|
| `Locked` (propiedad, avisa al cambiar) | — | bool | 0 |
| `Lock()` | — | — | 0 · bloquea al instante; se pierde lo que se esté editando |
| `RequestLock()` | — | — | 0 · como `Lock`, pero antes pregunta si hay cambios sin guardar; la usa el widget |
| `RequestUnlock()` | — | — | 0 · solo muestra la pantalla de desbloqueo; la frase de paso no pasa por el bus |

### `Window`: interfaz del dueño

| Método | Parámetros | Nivel |
|---|---|---|
| `Show()` | — | 0 |
| `NewItem()` | — | 0 |
| `Search(query)` | texto | 0 · abre la ventana con la búsqueda escrita |
| `SetActivationToken(token)` | texto | 0 · token XDG para que la ventana que provoque la siguiente llamada reciba el foco en Wayland |
| `Configure()` | — | 0 |
| `ShowDevices()` | — | 0 |

### `Items`: la bóveda

| Método | Parámetros | Devuelve | Nivel |
|---|---|---|---|
| `Search(query, options)` | texto, diccionario | lista de `Item`, mejores primero | 2 · opciones en [Búsqueda](#búsqueda) |
| `Get(id)` | texto | `Item` | 2 |
| `Icon(id)` | texto | `Icon` normalizado | 2 · icono de tema o RGBA acotado; nunca sale del bus como archivo |
| `Copy(id, field)` | texto, texto | — | 3 · lo copia el dueño al portapapeles y lo borra a los N segundos |
| `ClipboardSeconds()` | — | entero | 1 · segundos hasta limpiar lo copiado; 0 si no se limpia |
| `Read(id, field)` | texto, texto | descriptor de archivo | 3 · el valor llega por una tubería, nunca dentro del mensaje |
| `Create(kind, values)` | texto, diccionario | id | 4 · después de la v1 |
| `Update(id, values)` | texto, diccionario | — | 4 · después de la v1 |

### `Fill`: inicios de sesión del navegador

Solo la usa el host de la extensión (`kryptopass-extension-host`, instalado junto
a la app) y solo si lo arrancó un navegador admitido; ambos se comprueban en
`/proc`. Con la bóveda bloqueada, `Start` pide la frase sin abrir la ventana y espera.

| Método | Parámetros | Devuelve | Nivel |
|---|---|---|---|
| `Start(origin, fields, gesture, hints)` | texto, lista, texto, diccionario | vale y descriptor de archivo | 3 |
| `Continue(ticket, origin, fields, shown)` | texto, texto, lista, texto | descriptor de archivo | 3 · nunca pregunta |
| `Cancel()` | — | — | 3 · retira la pregunta de ese navegador |
| `Notice(reason)` | texto | — | 3 · `noFields`, `filledFields` o `blockedPage` |

- `fields`: `username`, `password`, `oneTimeCode`. Los valores llegan como JSON por
  una tubería; falta lo que la cuenta no tenga.
- `gesture`: `login` rellena sin preguntar la última cuenta usada en ese sitio;
  `change` ofrece las cuentas; `guess` pregunta siempre y solo admite `username`.
- `hints` es lo que dice la página, y nunca da permiso. `x`, `y`, `width`, `height`,
  `viewWidth` y `viewHeight`: dónde están los campos dentro de la vista del navegador,
  en píxeles de pantalla; solo sirven para colocar el panel. La posición de la ventana la da
  KWin (`kp-kwin`); sin ella, el panel sale centrado como KRunner.
- `user` (en `hints`) y `shown`: el usuario que la página ya muestra o que la persona
  escribió. Un campo con texto solo se reemplaza por una cuenta elegida, salvo que ese
  texto ya sea su usuario. Si su cuenta tiene
  permiso, entra esa y no la última usada; si no, sale seleccionada en el panel. Si
  ninguna coincide, no se selecciona ni se rellena nada. `Continue` termina el login
  cuando la página muestra a otro usuario.
- Desde el panel, `Alt+F` busca en toda la bóveda. Una cuenta de otro sitio se lee de su
  contenido firmado, se confirma con las dos direcciones a la vista y vale solo para ese
  login: no da permiso ni cuenta como última usada.
- El vale vale dos minutos, para el mismo navegador, sitio y cuenta, y entrega
  cada campo una vez. El permiso sin preguntar es por navegador abierto, sitio y
  cuenta. Bloquear termina ambos.
- Qué cuenta va con qué sitio lo decide `kp-sites`. Otro subdominio se ofrece con
  su dirección y pregunta siempre.

### `Save`: guardar lo escrito en el navegador

| Método | Parámetros | Devuelve | Nivel |
|---|---|---|---|
| `Offer(origin, user, password)` | texto, texto, descriptor | — | 4 · pregunta siempre |
| `Withdraw()` | — | — | 0 · retira la pregunta: no se pudo entrar |

- Solo para el host del navegador, como `Fill`.
- `Offer` vuelve al leer la contraseña. Quien llama no sabe si la cuenta ya estaba
  ni qué contestó la persona.
- La contraseña queda en memoria mientras la notificación está en pantalla, como
  mucho 65 segundos; bloquear la retira.
- Si ya está guardada igual, no pregunta. Si cambió, actualiza solo la contraseña y
  la versión anterior queda en el historial. Antes de escribir compara otra vez.
- Con la bóveda bloqueada pregunta sin saber si ya está, y pide la frase al guardar.
- «Nunca» guarda el origen en `bus-grants-v1.json`, sin cifrar: hay que poder leerlo
  con la bóveda bloqueada. Se quita en Seguridad.

### `NewPassword`: contraseñas nuevas en el navegador

| Método | Nivel | Qué hace |
|---|---|---|
| `Propose(s origin, s operation, a{sv} page, a{sv} hints) → (s, h)` | 3 | Enseña el panel y, al aceptar, da un vale y los valores por una tubería |
| `Adjust(s ticket, s origin, s reason, a{sv} page, a{sv} hints) → h` | 3 | Otra para lo que la página pide ahora; `{}` si la que hay ya cumple |

- Solo para el host del navegador, como `Fill`. `Fill.Cancel` retira la pregunta.
- `operation`: `create`, `change` (da también la actual) o `reset`.
- `page`: `rules`, en el formato `passwordrules`, y `excluded`, los caracteres que no quiere.
- `hints`: los de `Fill.Start`, más `wanted` (`email` o `name`) si el usuario está
  vacío. Entonces vuelve también `username`.
- `reason`: `rules`, `refused`, `emptied` o `gesture`. Solo la primera corrección va sin
  preguntar, y si el resultado es fuerte.
- El vale dura 10 minutos y va ligado al navegador y la página. Bloquear lo termina.
- `Save.Offer` con la contraseña de un vale vivo la guarda sin preguntar.
- El diseño está en `plan-contrasenas-nuevas.md`.

### `Generator`: contraseñas, frases y PIN

| Método | Parámetros | Devuelve | Nivel |
|---|---|---|---|
| `Profiles()` | — | lista de perfiles: `id`, `name`, `language`, `kind` | 0 |
| `Analyze(profile, options)` | texto, diccionario | `profile`, `outcome`, `size`, `entropy`, `strength`, `site`, `reasons` | 0 |
| `Generate(profile, options)` | texto, diccionario | descriptor de archivo | 0 · el valor llega por una tubería, nunca dentro del mensaje |

- No usa la bóveda: funciona también bloqueada y no pregunta nada.
- `kind` es `password`, `passphrase` o `pin`. `language` va vacío si el perfil
  sirve para cualquier idioma.
- Con `profile` vacío se usa el perfil de contraseña que la persona usó por
  última vez en la app, nunca una frase ni un PIN. Si aún no hay ninguno,
  `password`, cuyas letras acepta cualquier sitio. `Analyze` devuelve el id
  usado, para pasárselo a `Generate`.
- `outcome`:
  - `ready`: cumple lo que pide el perfil.
  - `reduced`: el sitio no admite lo que pide el perfil, pero sí algo parecido,
    casi siempre más débil. `Generate` lo rechaza salvo con `accept_reduced`,
    que es la aceptación de la persona.
  - `impossible`: nada cumple todas las reglas.
  - `too-complex`: no se llegó a calcular.
- `reasons` son los códigos de `ConflictKind::code` (`kp-generator`), como
  `length-range`; el texto lo pone cada cliente.
- `strength` es la misma escala que enseña la app: `weak`, `fair`, `strong` o
  `very-strong`. Va vacía en un PIN, que se usa donde se cuentan los intentos, y
  cuando no hay nada que generar. Una longitud corta elegida por la persona da
  `ready` y `weak`; si la impone la página, da `reduced`.
- Errores: `NotFound` si no existe el perfil; `InvalidArgument` con el nombre de la
  opción mala, o con el `outcome` cuando no hay nada que generar.

Opciones (`a{sv}`). Una clave que falta no cambia nada y una desconocida se
ignora:

| Clave | Tipo | Efecto |
|---|---|---|
| `size` | `u` | caracteres, o palabras en una frase; 0, lo que diga el perfil |
| `without` | `as` | clases que se quitan: `lowercase`, `uppercase`, `digits`, `symbols` |
| `excluded` | `s` | otros caracteres que se quitan, hasta 256 |
| `address` | `s` | dirección o host del sitio, para cumplir sus reglas si se conocen |
| `rules` | `s` | lo que declara la página, con el formato de `passwordrules`, hasta 1024 bytes |
| `accept_reduced` | `b` | solo `Generate`: acepta un resultado `reduced` |

Las `rules` vienen de la página y no son de fiar: si no se entienden,
`InvalidArgument` con `rules`, y se repite la llamada sin ellas. Si el catálogo
conoce `address`, manda el catálogo, que existe para corregir a los sitios que
las declaran mal; `site` dice cuál se siguió, y va vacío si fueron las de la
página. Cuando solo se sabe la longitud (`minlength` y `maxlength` del campo) se
añade `allowed: unicode`; sin ello, el formato limita los caracteres a ASCII y
la ñ se pierde: `minlength: 8; maxlength: 16; allowed: unicode;`.

### `Devices`: dispositivos y sincronización

| Método o señal | Parámetros | Devuelve | Nivel |
|---|---|---|---|
| `List()` | — | lista de `Device` | 1 |
| `Changed` (señal) | id | — | 1 |
| `SyncNow(id)` | texto | — | 1 |

### `Approvals`: peticiones pendientes

| Método o señal | Parámetros | Devuelve | Nivel |
|---|---|---|---|
| `Pending()` | — | lista de `Approval` | 1 |
| `Changed` (señal) | — | — | 1 |
| `Show(id)` | texto | — | 0 · abre la petición en la ventana del dueño |

No hay `Approve`: si existiera, cualquier programa podría aprobarse a sí
mismo. Se aprueba solo en la ventana del dueño.

## Errores

`Locked`, `Denied`, `NotFound`, `Busy`, `InvalidArgument`
(`org.kryptopass.Error.*`). Ninguno lleva datos de la bóveda.

## Búsqueda

`Items.Search` y la ventana consultan el mismo índice, `VaultSearch`
(`kp-backend/src/search`), que lee él mismo la lista de la bóveda: al
desbloquear, cuando la ventana publica cambios y antes de cada consulta del
bus. El orden es: título, campos que la plantilla marca con `search="index"`
(usuario, web…; el cuerpo de las notas no está marcado), carpeta y tipo.
Carpeta y tipo solo cuentan por el inicio de una palabra. Cada palabra de la
consulta puede estar en un sitio distinto. Al bloquear se borra entero,
títulos incluidos.

El orden es siempre el mismo para la misma consulta: los empates se resuelven
por título, usuario, web e identificador, sin contar mayúsculas ni acentos.
Editar una entrada no la mueve, salvo que cambie uno de esos datos, y usarla
tampoco.

Opciones de `Items.Search` (`a{sv}`). Una clave que falta toma su valor por
defecto y una desconocida se ignora:

| Clave | Tipo | Por defecto | Efecto |
|---|---|---|---|
| `limit` | `u` | 50 | máximo de resultados, de 1 a 50 |
| `copyable` | `b` | no | descarta, antes del límite, lo que no tiene campos que copiar |
| `folders` | `b` | no | busca también por carpeta |
| `kinds` | `b` | no | busca también por tipo de elemento |

La ventana y KRunner buscan siempre por carpeta y tipo.

## Quién usa qué

| Cliente | Usa |
|---|---|
| Widget de Plasma | `Session`, `Window`, `Items.Search` y `Copy`, `Devices`, `Approvals` |
| KRunner | `Items.Search`, `Items.Icon`, `Copy`, `ClipboardSeconds`, `Session.RequestUnlock` y `Window.SetActivationToken` |
| Extensión del navegador | `Fill`, `Save` y `NewPassword`, a través de su host |
| CLI `kp` | `kp search`, `kp copy`, `kp get` (`Read`), `kp lock`, `kp devices` |
| App de escritorio | todo, cuando exista `kryptopassd` |

Cada `Copy` y `Read` quedará en el registro de accesos, cifrado en la
bóveda: programa, elemento, campo y hora; nunca el valor.

## Decisiones (2026-12-13)

1. Un programa que no es nuestro puede tener nivel 2 tras aprobarlo una vez.
2. `Read` existe, para la CLI y los agentes.
3. La ventana de aprobación de nivel 3 pregunta cada vez el alcance: «solo
   este elemento» o «este programa hasta que se bloquee la bóveda». Desde el
   2026-12-22, para KRunner lo decide «Preguntar antes de copiar»: una vez por
   sesión, por cada elemento o nunca. «Nunca» vale solo para `Copy`, no para
   `Read`.
4. zbus, en una crate nueva `kp-bus` de `kryptopass-core`, sin Qt.

## Fases

1. `kp-bus` con `Session`, `Window` y `Devices`; el widget pasa a usarla y se
   quita `/Vault`. Hecha; `kind`, `platform` y `last_seen` van vacíos hasta
   que exista la ficha del dispositivo.
2. `Items` y `Approvals`, el registro de entregas; KRunner pasa a `Items` y se
   quita `/Runner`. Hecha. Solo los inicios de sesión exponen campos
   (`password`, `username`, `totp`). Los permisos de nivel 2 se guardan en
   `bus-grants-v1.json`, en el perfil. Una aprobación espera 2 minutos; al
   bloquear se rechazan las pendientes. El registro de entregas queda
   pendiente: va cifrado en la bóveda («Registro de accesos», P5); hasta
   entonces el log solo dice programa y campo, sin elemento. KRunner recibe
   además el icono de cada entrada con `Items.Icon` o con un nombre de tema en
   `Item.icon_key`; los raster se normalizan a 64×64 RGBA8888 (máximo 16 KiB)
   y se envían a KRunner como `icon-data`.
3. La CLI `kp`.
4. `kryptopassd` toma `org.kryptopass.Vault` y la app pasa a ser cliente.
