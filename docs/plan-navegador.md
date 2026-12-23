# Extensión de navegador: diseño

Propuesta del 2026-12-23, sin aprobar ni implementar. Sustituye al prototipo
archivado en `kryptopass-browser` y no reutiliza su protocolo.

**Principio:** la extensión no tiene interfaz. Avisa de que quieres rellenar y
escribe lo que recibe. Lo demás (elegir, permitir, desbloquear y avisar) es de
KryptoPass, con ventanas y notificaciones de Plasma. La experiencia es la de un
Mac (un gesto, una confirmación y listo); el aspecto es el de KDE.

## Qué se quiere

Un gesto en el navegador: **atajo de teclado**, botón de la barra o «Rellenar con
KryptoPass» en el menú contextual del campo.

| Situación | Qué pasa |
|---|---|
| Una cuenta, ya usada en esta sesión | Se rellena al momento, sin ventana |
| Una cuenta, primera vez | Panel de KryptoPass con ella seleccionada: Intro |
| Varias cuentas | Panel con la última usada primero: flechas e Intro |
| Campo de código de verificación | El mismo gesto rellena el código |
| Bóveda bloqueada | Desbloqueo de KryptoPass; al abrirla, sigue donde estaba |
| Sin cuentas para el sitio | Notificación, con «Buscar en KryptoPass» |

```text
┌──────────────────────────────────────┐
│  example.org                 Brave   │
├──────────────────────────────────────┤
│ ● alex@example.org                   │   ↑↓ mueve · Intro rellena
│ ● trabajo@example.org                │   Esc cancela
├──────────────────────────────────────┤
│   De otra dirección                  │
│ ● alex · admin.example.org           │
└──────────────────────────────────────┘
```

Elegir en el panel **es** el permiso: no hay una segunda ventana. Nunca se
rellena al cargar la página ni se envía el formulario.

## Piezas

```text
extensión ══ host nativo ══ KryptoPass
gesto,        traduce        panel, permiso,
rellenar      stdio ↔ D-Bus  bloqueo y avisos
```

| Pieza | Hace | No hace |
|---|---|---|
| Extensión | Recoge el gesto, pone el origen que da el navegador, describe los campos y los rellena | Dibujar en la página; ver la lista de cuentas; guardar secretos |
| Host nativo (Rust) | Traduce mensajes a D-Bus | Guardar estado, decidir ni abrir la bóveda |
| KryptoPass | Casa el sitio, muestra el panel, recuerda y entrega | Fiarse de lo que diga la extensión sobre una cuenta |

La extensión pide solo `activeTab`, `scripting`, `nativeMessaging` y
`contextMenus`: **no** pide leer todos los sitios, porque solo toca la pestaña
donde haces el gesto. Manifest V3 y TypeScript. Extensión y host van en un repo
nuevo, `kryptopass-extension`; como KRunner, el host se instala junto a la app.

## Interfaz nueva del bus: `org.kryptopass.Vault.Fill`

Un solo método, de nivel 3:

`Fill(origen, campos)` → descriptor de archivo con los valores

- El dueño busca, muestra el panel si hace falta y responde. La extensión nunca
  recibe qué cuentas hay, solo los valores de la elegida.
- El índice en memoria guarda solo hosts. Antes de entregar se abre el elemento y
  se comprueban sus URL completas.
- Los valores viajan por una tubería, como `Items.Read`, nunca en el mensaje.
- Se reutilizan el bloqueo y la identificación de programas de `kp-bus`.

## Qué sitio casa con qué cuenta

| Coincidencia | Ejemplo | Qué pasa |
|---|---|---|
| Exacta: esquema, host y puerto | `https://example.org` en los dos | Se ofrece y se recuerda |
| Mismo dominio registrable | `admin.example.org` con `example.org` | Va aparte en el panel y nunca se recuerda |
| Otra | `example.org.evil.com` | No se ofrece |

- El dominio registrable sale de la Public Suffix List, con sus sufijos
  privados: dos usuarios de `github.io` son sitios distintos.
- `http` solo se admite en `localhost`. Una cuenta guardada con `https` no se
  entrega a `http`.
- Un `iframe` de otro origen que la página principal no recibe nada en la v1.
- La regla vive en una crate de Core. Android compara hoy por final de texto,
  sin esa lista; pasará a usar la misma por `kp-ffi`.

## Qué se recuerda

- **Navegador + sitio + cuenta**, hasta bloquear. Rellenar sin panel exige además
  que sea la única cuenta de ese sitio.
- El navegador se identifica por el ejecutable del proceso padre del host, leído
  por el dueño en `/proc`. No cuenta lo que digan el host o la extensión.
- Se ve y se quita en Seguridad, con los demás permisos.

## Amenazas

| Ataque | Defensa |
|---|---|
| La página finge ser otro sitio | El origen lo pone el navegador; el dueño lo compara |
| Clic engañado sobre un menú invisible | No hay menú ni botón en la página; el gesto es del navegador y el panel, de Plasma |
| La página pide sin que nadie toque nada | No puede: no hay código de la extensión en ella hasta el gesto |
| XSS o subdominio tomado | Host exacto; otro subdominio pasa siempre por el panel |
| Extensión comprometida | No puede listar cuentas; solo recibe la elegida o las recordadas |
| Otro programa arranca el host | Se rechaza si su padre no es un navegador admitido |

**Lo que no cubre.** Un programa malicioso con tu mismo usuario puede manipular
el navegador o su perfil. Una página comprometida puede leer lo que se rellena
en ella.

## Lo que se pierde

El panel no sale pegado al campo. En Wayland una app no puede colocarse sobre un
punto de la ventana de otra, así que aparece arriba, como KRunner. Tampoco hay
menú solo con pulsar en el campo: hace falta el gesto.

Descartado el 2026-12-23: el icono dentro del campo. Molesta en cada formulario
y obligaría a pedir permiso para leer todos los sitios.

## Avisos

- Al rellenar no se notifica: se ve en la página.
- Se notifica lo que no se ve: sin cuentas, campo no encontrado o conexión caída.
- Si un campo no se deja rellenar, la notificación ofrece «Copiar», que usa el
  portapapeles de la app con su borrado automático.

## Rapidez

- Un puerto abierto con `connectNative`, no un proceso por petición. Mantiene
  vivo el service worker; si el host muere, se reconecta.
- Objetivo, por medir: panel en menos de 100 ms y relleno en menos de 300 ms con
  la clave ya desbloqueada en GnuPG.

## Fases

| Fase | Entrega | Se da por hecha cuando |
|---|---|---|
| 1 | Crate de sitios, `Fill`, panel, host y extensión: usuario y contraseña | Un login real funciona en Brave con una y con varias cuentas, y bloqueado |
| 2 | Código de verificación, logins en dos pasos y avisos | Un login con 2FA entra solo con el atajo |
| 3 | Firefox | Igual que 1 y 2 en Firefox |
| 4 | Guardar y actualizar cuentas; generar contraseña | Necesita `Items.Create` y `Update` (nivel 4) |

Antes de publicar la extensión: revisión de seguridad de `Fill` y del host.

**Fuera de la v1:** passkeys, tarjetas e identidades, detección de campos con
modelo, iframes de otro origen y sincronizar la extensión con el teléfono.

**Límite conocido:** los navegadores en Flatpak no pueden arrancar hosts nativos
de forma normal; quedan sin soporte por ahora.

## Por comprobar al empezar

- Panel con LayerShellQt: que reciba el teclado sin token de activación y que, al
  cerrarse, el foco vuelva al campo. Sin él, una ventana normal podría quedar
  detrás del navegador.
- Un atajo por defecto que no choque con los del navegador.
- El ejecutable real de cada navegador: `/usr/bin/brave-origin` es un script.
- Que pasar los valores por el host no deje copias en disco ni en logs.

## Fuentes

- [Mensajería nativa en Chrome](https://developer.chrome.com/docs/extensions/develop/concepts/native-messaging)
  y en [Firefox](https://developer.mozilla.org/en-US/docs/Mozilla/Add-ons/WebExtensions/Native_messaging)
- [Vida del service worker](https://developer.chrome.com/docs/extensions/develop/concepts/service-workers/lifecycle)
- [Clickjacking de extensiones por el DOM](https://thehackernews.com/2025/08/dom-based-extension-clickjacking.html)
- [Gestores de contraseñas y navegadores en KDE Linux](https://linux.kde.org/docs/password-managers)
