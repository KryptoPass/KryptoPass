# Extensión de navegador: diseño

Propuesta del 2026-12-23, sin aprobar ni implementar. Sustituye al prototipo
archivado en `kryptopass-browser` y no reutiliza su protocolo.

## Qué se quiere

Pulsar en el campo, elegir la cuenta y entrar. Sin ventanas en medio después de
la primera vez y sin que la página o la extensión decidan qué se entrega.

| Momento | Qué ve la persona |
|---|---|
| Carga la página | Nada. No se consulta la bóveda |
| Pulsa en el usuario o la contraseña | Menú bajo el campo con las cuentas de ese sitio |
| Elige una, primera vez en la sesión | Ventana de KryptoPass: navegador, sitio y cuenta. Intro permite |
| Elige una ya permitida | Se rellena al momento |
| Llega al paso del código | El menú ofrece el código de la cuenta recién usada |
| Bóveda bloqueada | El menú ofrece «Desbloquear KryptoPass» y vuelve solo al abrirla |
| Sin cuentas para el sitio | No sale menú |

```text
 Correo o usuario
┌──────────────────────────────┐
│ |                            │
├──────────────────────────────┤
│ ● alex@example.org           │   ↑↓ mueve · Intro rellena · Esc cierra
│   example.org                │
│ ● trabajo@example.org        │
│   example.org                │
├──────────────────────────────┤
│   De otra dirección          │   mismo dominio, otro host; siempre pregunta
│ ● alex · admin.example.org   │
└──────────────────────────────┘
```

Nunca se envía el formulario ni se rellena al cargar.

## Piezas

```text
página ── content script ── service worker ══ host nativo ══ KryptoPass
          describe campos   añade el origen   traduce        decide, pregunta
          y rellena         real              stdio ↔ D-Bus  y descifra
```

| Pieza | Hace | No hace |
|---|---|---|
| Content script | Detecta campos, abre el menú y escribe los valores | Decir en qué sitio está; hablar con el host |
| Service worker | Pone los orígenes que da el navegador; mantiene el puerto | Guardar secretos |
| Menú | Página de la extensión en un `iframe`; muestra título y usuario | Recibir contraseñas |
| Host nativo (Rust) | Traduce mensajes a D-Bus | Guardar estado, decidir ni abrir la bóveda |
| Dueño de la bóveda | Casa el sitio, aprueba y entrega | Fiarse de lo que diga la extensión sobre una cuenta |

Extensión: Manifest V3, TypeScript y WXT, a partir de lo aprendido en
`experimentos/autofill-framework` (nombres de Android, clasificador
reemplazable). La extensión y el host van en un repo nuevo,
`kryptopass-extension`. Como KRunner, el host se instala junto a la app.

## Interfaz nueva del bus: `org.kryptopass.Vault.Fill`

| Método | Devuelve | Nivel |
|---|---|---|
| `Suggest(origen, tipo)` | cuentas: id, título, usuario, coincidencia | 2 |
| `Release(id, origen, campos)` | descriptor de archivo con los valores | 3 |

- `Suggest` sale del índice en memoria, sin descifrar elementos.
- `Release` abre el elemento y comprueba **otra vez** el sitio con sus URL
  completas. El índice guarda solo hosts, así que no basta.
- Los valores viajan por una tubería, como `Items.Read`, nunca en el mensaje.
- Se reutilizan las aprobaciones, el bloqueo y la identificación de `kp-bus`.

## Qué sitio casa con qué cuenta

| Coincidencia | Ejemplo | Qué pasa |
|---|---|---|
| Exacta: esquema, host y puerto | `https://example.org` en los dos | Se ofrece; permiso recordable |
| Mismo dominio registrable | `admin.example.org` con `example.org` | Va aparte; pregunta siempre, con las dos direcciones |
| Otra | `example.org.evil.com` | No se ofrece |

- El dominio registrable sale de la Public Suffix List, con sus sufijos
  privados: dos usuarios de `github.io` son sitios distintos.
- `http` solo se admite en `localhost`. Una cuenta guardada con `https` no se
  entrega a `http`.
- Un `iframe` de otro origen que la página principal no recibe nada en la v1.
- La regla vive en una crate de Core. Android compara hoy por final de texto,
  sin esa lista; pasará a usar la misma por `kp-ffi`.

## Permisos

- La clave del permiso es **navegador + sitio + cuenta** y se borra al bloquear.
- La ventana ofrece también «Todas las cuentas en este navegador», hasta
  bloquear, igual que KRunner.
- El navegador se identifica por el ejecutable del proceso padre del host, leído
  por el dueño en `/proc`. No cuenta lo que digan el host o la extensión.
- Los permisos se ven y se quitan en Seguridad, con los demás.

## Amenazas

| Ataque | Defensa |
|---|---|
| La página finge ser otro sitio | El origen lo pone el navegador; el dueño lo compara |
| Clic engañado: menú invisible o tapado por la página | Ver abajo |
| XSS o subdominio tomado | Host exacto; otro subdominio pregunta siempre |
| La página pide sin que nadie toque nada | Solo eventos `isTrusted`, uno a la vez |
| Extensión comprometida | Solo recibe cuentas ya permitidas o las que la persona apruebe |
| Otro programa arranca el host | Se rechaza si su padre no es un navegador admitido |

**Clic engañado.** En 2025 se mostró que varios gestores entregaban datos porque
la página podía volver invisible su menú y poner algo encima. Aquí:
1. Las contraseñas nunca están en el menú.
2. Antes de aceptar el clic se comprueba que el menú sea opaco, esté entero en
   pantalla, sin nada encima, y lleve visible un tiempo mínimo.
3. La primera entrega se aprueba en la ventana de KryptoPass, que la página no
   puede tocar.
4. Si la comprobación no es fiable en un navegador, allí el menú se abre desde
   el botón de la barra.

**Lo que no cubre.** Un programa malicioso con tu mismo usuario puede manipular
el navegador o su perfil. Una página comprometida puede leer lo que se rellena
en ella.

## Rapidez

- Un puerto abierto con `connectNative`, no un proceso por petición. Mantiene
  vivo el service worker; si el host muere, se reconecta.
- Objetivo, por medir: menú en menos de 100 ms y relleno en menos de 300 ms con
  la clave ya desbloqueada en GnuPG.
- Sin sondeos: el bloqueo se sigue con la propiedad `Locked`.

## Portapapeles

Si un campo no se deja rellenar, el menú ofrece «Copiar», que usa `Items.Copy`:
lo copia la app, marcado como sensible y con borrado automático.

## Fases

| Fase | Entrega | Se da por hecha cuando |
|---|---|---|
| 1 | Crate de sitios, `Fill`, host y extensión: usuario y contraseña en Chromium | Un login real funciona en Brave con una y con varias cuentas, y bloqueado |
| 2 | Código de verificación, logins en dos pasos y botón de la barra | Un login con 2FA entra sin abrir KryptoPass |
| 3 | Firefox | Igual que 1 y 2 en Firefox |
| 4 | Guardar y actualizar cuentas; generar contraseña | Necesita `Items.Create` y `Update` (nivel 4) |

Antes de publicar la extensión: revisión de seguridad de `Fill`, el host y el
menú.

**Fuera de la v1:** passkeys, tarjetas e identidades, detección de campos con
modelo, iframes de otro origen y sincronizar la extensión con el teléfono.

**Límite conocido:** los navegadores en Flatpak no pueden arrancar hosts nativos
de forma normal; quedan sin soporte por ahora.

## Decisiones abiertas

1. Dónde sale el menú: bajo el campo, con las defensas de arriba (propuesto), o
   solo en el botón de la barra, más seguro y más lento.
2. Alcance por defecto del permiso: por cuenta (propuesto) o por navegador.
3. Nombre del repo: `kryptopass-extension`.

## Por comprobar al empezar

- `IntersectionObserver` con `trackVisibility` para saber si el menú está tapado:
  qué navegadores lo tienen y si sirve en un `iframe` de la extensión.
- El ejecutable real de cada navegador: `/usr/bin/…` suele ser un script.
- Que pasar el descriptor por el host no deje copias del valor en disco ni logs.

## Fuentes

- [Mensajería nativa en Chrome](https://developer.chrome.com/docs/extensions/develop/concepts/native-messaging)
  y en [Firefox](https://developer.mozilla.org/en-US/docs/Mozilla/Add-ons/WebExtensions/Native_messaging)
- [Vida del service worker](https://developer.chrome.com/docs/extensions/develop/concepts/service-workers/lifecycle)
- [Clickjacking de extensiones por el DOM](https://thehackernews.com/2025/08/dom-based-extension-clickjacking.html)
- [Gestores de contraseñas y navegadores en KDE Linux](https://linux.kde.org/docs/password-managers)
