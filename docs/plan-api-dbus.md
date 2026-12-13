# API de D-Bus

Estado: propuesta del 2026-12-13, pendiente de revisión. Nada de esto está
implementado salvo lo que «Lo que hay hoy» describe.

Objetivo: un solo proceso es dueño de la bóveda y todo lo demás le pide las
cosas. Hoy ese dueño es la app de escritorio; después será `kryptopassd`
(servicio de usuario de systemd) y la app pasará a ser un cliente más. Los
clientes no notan el cambio porque hablan con un nombre de bus, no con un
proceso.

## Lo que hay hoy

| Vía | Quién la usa | Qué ofrece | Control del llamante |
|---|---|---|---|
| `org.kryptopass.desktop` (KDBusService) | otra instancia de la app | activación: pasa argumentos y trae la ventana | ninguno |
| `/Vault` · `org.kryptopass.desktop.Vault` | widget de Plasma | `Lock`, `ShowWindow`, `NewEntry`, `Search`, `IsLocked`, `Configure`, `ShowDevices` | ninguno (solo acciones de interfaz) |
| `/Runner` · `org.kryptopass.desktop.Runner` | KRunner | `Candidates` (JSON sin secretos), `Copy(id, campo)` | el ejecutable debe ser `kryptopass-krunner` junto al binario; PID comprobado dos veces |
| `$XDG_RUNTIME_DIR/<app-id>/approval.sock` | `kp-pinentry` (gpg-agent) | peticiones de aprobación | mismo usuario (`SO_PEERCRED`) |
| socket de `kp-browser` | `kryptopass-browser-proxy` | protocolo del navegador | emparejamiento propio del navegador |

Los dos sockets se quedan como están: tienen protocolo y seguridad propios.
Esta API sustituye a `/Vault` y `/Runner`.

## Principios

1. **Un dueño.** Ningún cliente abre la base de datos ni los archivos de la
   bóveda. Así no hay escrituras de dos procesos que reconciliar.
2. **Nombre estable:** `org.kryptopass.Vault`. Hoy lo registra la app junto
   a `org.kryptopass.desktop`; mañana lo registra `kryptopassd`. Un archivo
   de activación D-Bus arranca al dueño con `--background` si nadie lo tiene.
3. **Interfaces versionadas** (`…Vault1.*`). Un cambio incompatible es una
   interfaz nueva, nunca un cambio de firma.
4. **El llamante se identifica por lo que es, no por lo que dice:** PID del
   bus, después `/proc/<pid>/exe`, y de nuevo el PID para descartar un PID
   reciclado, como ya hace `/Runner`. El nombre o el motivo que envía un
   cliente se muestran como texto no verificado.
5. **Los secretos no viajan en mensajes D-Bus.** `dbus-monitor` puede leer
   el bus de sesión. Un secreto se entrega por un descriptor de archivo
   (`h`, una tubería que el dueño escribe y cierra) o lo copia el propio
   dueño al portapapeles, con su borrado automático.
6. **Nada se desbloquea por D-Bus.** `RequestUnlock` solo muestra la
   pantalla de desbloqueo del dueño; la frase de paso no pasa por el bus.
7. **Aprobar solo desde la interfaz del dueño.** Un cliente, el widget
   incluido, puede ver que hay una petición pendiente y abrirla, pero no
   puede responderla: cualquier proceso del usuario podría llamar a
   `Approve`.

## Niveles de acceso

| Nivel | Ejemplos | Requisito |
|---|---|---|
| Interfaz | mostrar ventana, configurar, bloquear | ninguno |
| Estado | bloqueada o no, dispositivos, sincronización | ninguno; no incluye nada de la bóveda |
| Metadatos | buscar: id, título, carpeta, dominio | bóveda abierta y programa autorizado (KRunner, widget y CLI propios por ruta; cualquier otro, aprobación la primera vez) |
| Secreto | contraseña, TOTP, nota | bóveda abierta y aprobación por elemento; se puede conceder «para este programa hasta que se bloquee la bóveda» |
| Escritura | crear o editar elementos | v2; aprobación por operación |

Cada entrega de un secreto queda en un registro local: programa, elemento,
campo y hora, nunca el valor.

## Interfaces (v1)

Objeto `/org/kryptopass/Vault`.

`org.kryptopass.Vault1.Session`
- propiedad `Locked` (b), con `PropertiesChanged`;
- `Lock()`;
- `RequestUnlock()`: muestra el desbloqueo; la respuesta llega por `Locked`.

`org.kryptopass.Vault1.Items` (bóveda abierta)
- `Search(query s, limit u) → a(ssss)`: id, título, carpeta, dominio. El
  usuario se añadirá cuando la lista lo tenga (ver «Subtítulo» en la hoja de
  ruta);
- `CopySecret(id s, field s, reason s)`: tras la aprobación, el dueño lo copia
  con borrado automático;
- `ReadSecret(id s, field s, reason s) → h`: tras la aprobación, una tubería
  con el valor. Para la CLI y los agentes.

`org.kryptopass.Vault1.Devices`
- `List() → a(ssssb)`: id, nombre, tipo, vía (LAN, Internet o ninguna) y
  conectado;
- señal `Changed(id s)`;
- `SyncNow(id s)`.

`org.kryptopass.Vault1.Approvals`
- `Pending() → a(sss)`: id, tipo (gpg, secreto, metadatos) y quién pide;
- señal `Changed()`;
- `Show(id s)`: abre la petición en la interfaz del dueño. No existe
  `Approve`.

`org.kryptopass.Vault1.Window`: `Show()`, `NewItem()`, `Search(query s)`,
`Configure()`, `ShowDevices()`. Sustituye a `/Vault`.

Errores: `org.kryptopass.Error.Locked`, `.Denied`, `.NotFound`, `.Busy` y
`.InvalidArgument`. Nunca llevan datos de la bóveda.

## Clientes previstos

- **Widget de Plasma:** buscar y copiar sin abrir la ventana, dispositivos
  conectados, estado de la sincronización y peticiones pendientes.
- **KRunner:** `Search` y `CopySecret`; deja `/Runner`.
- **CLI `kp`:** cliente fino (`kp search`, `kp copy`, `kp get`, `kp lock`,
  `kp devices`). `kp get` usa `ReadSecret`; un agente que lo use dispara
  una aprobación por elemento.
- **App de escritorio**, cuando exista `kryptopassd`.

## Implementación

Una crate nueva, `kp-bus`, con zbus: interfaces, tipos, identificación del
llamante y política de acceso, sin Qt, para que `kryptopassd` la use tal
cual. La app la sirve desde su runtime de Tokio; la lógica que hoy vive en
los controladores Qt baja a crates a medida que la API la necesita, tal
como pide la P3.

Fases:
1. `kp-bus` con `Session`, `Window` y `Devices`; migrar el widget y quitar
   `/Vault`.
2. `Items` y `Approvals`, el registro de entregas, y KRunner pasa a `Items`
   (se quita `/Runner`).
3. La CLI `kp`.
4. `kryptopassd` toma `org.kryptopass.Vault` y la app pasa a ser cliente.

## Preguntas abiertas

1. Metadatos para programas que no son nuestros: ¿aprobación la primera vez,
   o nunca salvo la CLI propia?
2. `ReadSecret` para la CLI y los agentes: ¿se permite, o solo
   `CopySecret`?
3. Duración de una concesión: ¿solo ese elemento, o «este programa hasta que
   se bloquee la bóveda»?
4. zbus en una crate (propuesto) frente a seguir con Qt D-Bus en C++.
