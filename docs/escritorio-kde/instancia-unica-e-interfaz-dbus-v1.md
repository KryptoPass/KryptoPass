# Instancia única e interfaz D-Bus

KryptoPass Desktop registra `org.kryptopass.desktop` en el bus de sesión con
`KDBusService` en modo único. El nombre del bus coincide con el ID del archivo
`.desktop`.

## Segunda ejecución

Si ya hay una instancia, la nueva le reenvía sus argumentos y sale con 0 antes
de abrir la bóveda o arrancar escuchas de dispositivos. La instancia existente
trae su ventana principal al frente (token de activación XDG en Wayland) y
aplica los mismos argumentos que en un arranque normal:

- `--new-entry` y `--search`: la acción del lanzador, en cuanto la bóveda esté
  abierta.
- Un archivo `.kpb`: se preselecciona para restaurar. Las rutas relativas se
  resuelven contra el directorio desde el que se lanzó la segunda ejecución.

No se registran como instancia única, y pueden convivir con la del usuario:

- `--browser-integration`: host de mensajería nativa del navegador.
- `--screenshot`: capturas de packaging.
- `--new-instance`: perfiles aislados, `just smoke` y las recetas de perfiles
  de dispositivos del `justfile`.

Si el registro falla (sin bus de sesión), la app arranca igual y lo anota en
el log.

## `org.kryptopass.desktop.Vault` en `/Vault`

La v1 solo exponía `Lock()`. La v2 añade el estado de bloqueo y las acciones
que usa el plasmoid de la bandeja; sigue sin devolver secretos, usuarios,
nombres de entradas ni metadatos de la bóveda.

| Método       | Efecto |
|--------------|--------|
| `Lock()`     | Bloquea la bóveda como un bloqueo de sesión: caduca acceso y proyecciones aunque haya una escritura en curso, olvida la frase en gpg-agent si está configurado y vacía el portapapeles propio. |
| `ShowWindow()` | Trae la ventana principal al frente. |
| `NewEntry()` | Abre el editor de un elemento nuevo. No hace nada si la bóveda está bloqueada. |
| `Search()`   | Abre la búsqueda de la bóveda. No hace nada si la bóveda está bloqueada. |
| `IsLocked()` | Devuelve `true` si la bóveda está bloqueada; es el único estado expuesto. |

Cualquier proceso de la sesión del usuario puede consultar si la bóveda está
bloqueada y pedir estas acciones; no puede desbloquearla, leerla ni obtener
entradas.

```bash
qdbus6 org.kryptopass.desktop /Vault org.kryptopass.desktop.Vault.IsLocked
qdbus6 org.kryptopass.desktop /Vault org.kryptopass.desktop.Vault.ShowWindow
```

## Plasmoid de la bandeja

El paquete `org.kryptopass.desktop.plasmoid` se instala en
`${KDE_INSTALL_DATADIR}/plasma/plasmoids` y declara
`X-Plasma-NotificationAreaCategory: "SystemServices"`. También declara
`X-Plasma-DBusActivationService: "org.kryptopass.desktop"`, así que el sistema
de bandeja lo carga solo mientras la aplicación mantiene ese nombre en el bus:
al salir KryptoPass, el plasmoid desaparece. No hay un archivo `.service` ni
un botón para arrancar la aplicación desde el plasmoid.

El plasmoid se dibuja dentro de `plasmashell`, por lo que nunca recibe secretos
ni entradas: solo muestra el estado bloqueada/desbloqueada y envía las acciones
de arriba por D-Bus. Para probarlo sin instalarlo:

```bash
plasmoidviewer -a plasmoids/org.kryptopass.desktop.plasmoid
```
