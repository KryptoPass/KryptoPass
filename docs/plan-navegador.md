# Extensión de navegador: diseño

Propuesta del 2026-12-22. Lo implementado está en
[`plan-api-dbus.md`](plan-api-dbus.md) (`Fill`) y en `kryptopass-extension`; donde
difieran, manda eso: no hay icono en la página; las cuentas se eligen en un panel
propio sobre `layer-shell`, no en notificaciones, y con varias cuentas entra la
última usada y repetir el gesto ofrece las demás. Sustituye al prototipo
archivado en `kryptopass-browser` y no reutiliza su protocolo.
Ideas e investigación: [`ideas-navegador.md`](ideas-navegador.md). Prototipo con
cuentas inventadas y WXT: repo `kryptopass-extension`.

**Principio:** la extensión solo pone un icono en el campo, y solo cuando sirve.
Elegir, permitir, desbloquear y avisar es de KryptoPass, con notificaciones de
Plasma. La experiencia es la de un Mac (un gesto, una confirmación y listo); el
aspecto es el de KDE.

## Qué se quiere

El gesto es pulsar el icono, un atajo de teclado, el botón de la barra o
«Rellenar con KryptoPass» en el menú contextual.

| Situación | Qué pasa con el gesto |
|---|---|
| Una cuenta, ya usada en esta sesión | Se rellena al momento, sin aviso |
| Una cuenta, primera vez | Notificación con la cuenta como botón |
| Varias cuentas | Notificación con las dos últimas y «Más…» |
| Campo de código de verificación | Rellena el código de la cuenta recién usada |
| Bóveda bloqueada | Desbloqueo de KryptoPass; al abrirla, sigue donde estaba |
| Sin cuentas para el sitio (atajo o botón) | Notificación, con «Buscar en KryptoPass» |

```text
┌────────────────────────────────────┐
│ KryptoPass                       ✕ │
│ Rellenar en example.org            │
│ [alex@…]  [trabajo@…]  [Más…]      │
└────────────────────────────────────┘
```

Pulsar una cuenta **es** el permiso. «Más…» abre la ventana de KryptoPass
filtrada por el sitio. Nunca se rellena al cargar la página ni se envía el
formulario.

## Cuándo aparece el icono

Solo si se cumple todo:
1. El campo tiene el foco. Un icono como máximo en toda la página.
2. Es con seguridad un campo de acceso: usuario, contraseña actual o código. Ante
   la duda, no sale.
3. El campo está vacío.
4. Hay al menos una cuenta que casa con el sitio.

Se quita al escribir, al salir del campo y al rellenar. No sale en registros,
cambios de contraseña, búsquedas ni boletines. Si el sitio ya tiene algo al final
del campo, como el ojo de la contraseña, se coloca antes; si no cabe, no sale.

Es monocromo y discreto, del color del texto del campo. Con clic derecho: «No
mostrar en este sitio». También se puede apagar del todo; el atajo, el botón y el
menú contextual siguen funcionando.

Con la bóveda bloqueada no se sabe si hay cuentas, porque el índice está cerrado.
Sale con un candado solo en el campo de contraseña.

## Piezas

```text
extensión ══ host nativo ══ KryptoPass
gesto,        traduce        permiso, entrega,
rellenar      stdio ↔ D-Bus  bloqueo y avisos
```

| Pieza | Hace | No hace |
|---|---|---|
| Extensión | Detecta el campo, muestra el icono, pone el origen que da el navegador y rellena | Mostrar cuentas; guardar secretos |
| Host nativo (Rust) | Traduce mensajes a D-Bus | Guardar estado, decidir ni abrir la bóveda |
| KryptoPass | Casa el sitio, pregunta, recuerda y entrega | Fiarse de lo que diga la extensión sobre una cuenta |

Rellenar solo toca la pestaña del gesto: `activeTab`, `scripting`,
`nativeMessaging` y `contextMenus`. Ofrecer guardar necesita leer todas las webs,
porque hay que estar antes de que se envíe el formulario; va activado de fábrica y
el navegador permite limitarlo por sitio. Manifest V3 y TypeScript. Extensión y host van en
un repo nuevo, `kryptopass-extension`; como KRunner, el host se instala junto a la
app.

## Interfaz nueva del bus: `org.kryptopass.Vault.Fill`

| Método | Devuelve | Nivel |
|---|---|---|
| `Has(origen)` | si hay cuentas; ni cuántas ni cuáles | 2 |
| `Fill(origen, campos)` | descriptor de archivo con los valores | 3 |

- `Has` se pregunta al entrar en un campo de acceso, nunca al cargar la página.
- El dueño busca, pregunta si hace falta y responde. La extensión nunca recibe la
  lista de cuentas, solo los valores de la elegida.
- El índice en memoria guarda solo hosts. Antes de entregar se abre el elemento y
  se comprueban sus URL completas.
- Los valores viajan por una tubería, como `Items.Read`, nunca en el mensaje.
- Se reutilizan el bloqueo y la identificación de programas de `kp-bus`.

## Qué sitio casa con qué cuenta

| Coincidencia | Ejemplo | Qué pasa |
|---|---|---|
| Exacta: esquema, host y puerto | `https://example.org` en los dos | Se ofrece y se recuerda |
| Mismo dominio registrable | `admin.example.org` con `example.org` | Se ofrece con su dirección y nunca se recuerda |
| Otro dominio del mismo dueño | `microsoft.com` con `microsoftonline.com` | Igual que la anterior; solo Microsoft |
| Otra | `example.org.evil.com` | No se ofrece |

- El dominio registrable sale de la Public Suffix List, con sus sufijos
  privados: dos usuarios de `github.io` son sitios distintos.
- `http` solo se admite en `localhost`. Una cuenta guardada con `https` no se
  entrega a `http`.
- Un `iframe` de otro origen que la página principal no recibe nada en la v1.
- La regla vive en una crate de Core. Android compara hoy por final de texto,
  sin esa lista; pasará a usar la misma por `kp-ffi`.

## Qué se recuerda

- **Navegador + sitio + cuenta**, hasta bloquear. Rellenar sin aviso exige además
  que sea la única cuenta de ese sitio.
- El navegador se identifica por el ejecutable del proceso padre del host, leído
  por el dueño en `/proc`. No cuenta lo que digan el host o la extensión.
- Se ve y se quita en Seguridad, con los demás permisos.

## Amenazas

| Ataque | Defensa |
|---|---|
| La página finge ser otro sitio | El origen lo pone el navegador; el dueño lo compara |
| Clic engañado sobre el icono | Solo cuentan clics reales, con el icono visible y sin nada encima. Si no se puede comprobar, sale la notificación, que la página no toca |
| La página pide sin que nadie toque nada | Solo eventos `isTrusted`, una petición a la vez |
| XSS o subdominio tomado | Host exacto; otro subdominio pregunta siempre |
| Extensión comprometida | No puede listar cuentas; sabe si un sitio tiene alguna y solo recibe la elegida o las recordadas |
| Otro programa arranca el host | Se rechaza si su padre no es un navegador admitido |

**Lo que no cubre.** Un programa malicioso con tu mismo usuario puede manipular
el navegador o su perfil. Una página comprometida puede leer lo que se rellena
en ella.

La página puede ver que el icono aparece, y con ello que usas KryptoPass y tienes
una cuenta en ese mismo sitio.

## Avisos

- Al rellenar no se notifica: se ve en la página.
- Se notifica lo que no se ve: sin cuentas, campo no encontrado o conexión caída.
- Si un campo no se deja rellenar, la notificación ofrece «Copiar», que usa el
  portapapeles de la app con su borrado automático.

## Rapidez

- Un puerto abierto con `connectNative`, no un proceso por petición. Mantiene
  vivo el service worker; si el host muere, se reconecta.
- Objetivo, por medir: icono en menos de 100 ms y relleno en menos de 300 ms con
  la clave ya desbloqueada en GnuPG.

## Fases

| Fase | Entrega | Se da por hecha cuando |
|---|---|---|
| 1 | Crate de sitios, `Fill`, notificación, host y extensión con icono: usuario y contraseña | Un login real funciona en Brave con una y con varias cuentas, y bloqueado |
| 2 | Código de verificación, logins en dos pasos y avisos | Un login con 2FA entra solo con el atajo |
| 3 | Firefox | Igual que 1 y 2 en Firefox |
| 4 | Guardar y actualizar cuentas; generar contraseña | Tras un registro o un acceso escrito a mano, una notificación ofrece guardarlo (`Save`) |

Antes de publicar la extensión: revisión de seguridad de `Fill` y del host.

**Fuera de la v1:** passkeys, tarjetas e identidades, detección de campos con
modelo, iframes de otro origen y sincronizar la extensión con el teléfono.

**Límite conocido:** los navegadores en Flatpak no pueden arrancar hosts nativos
de forma normal; quedan sin soporte por ahora.

## Por comprobar al empezar

- Notificaciones: que no dejen el sitio ni la cuenta en el historial de Plasma, y
  qué hacer con «No molestar».
- Que al pulsar en la notificación el foco vuelva al campo.
- Detectar en cada navegador si el icono está tapado.
- El ejecutable real de cada navegador; el de Brave Origin es
  `/opt/brave-origin-bin/brave`.
- Que pasar los valores por el host no deje copias en disco ni en logs.

## Fuentes

- [Mensajería nativa en Chrome](https://developer.chrome.com/docs/extensions/develop/concepts/native-messaging)
  y en [Firefox](https://developer.mozilla.org/en-US/docs/Mozilla/Add-ons/WebExtensions/Native_messaging)
- [Vida del service worker](https://developer.chrome.com/docs/extensions/develop/concepts/service-workers/lifecycle)
- [Clickjacking de extensiones por el DOM](https://thehackernews.com/2025/08/dom-based-extension-clickjacking.html)
- [Gestores de contraseñas y navegadores en KDE Linux](https://linux.kde.org/docs/password-managers)
