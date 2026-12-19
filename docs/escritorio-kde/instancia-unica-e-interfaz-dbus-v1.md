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

## `org.kryptopass.Vault`

La interfaz `/Vault` ya no existe. El widget de Plasma usa ahora la API del
dueño de la bóveda, `org.kryptopass.Vault` en `/org/kryptopass/Vault`, que
sirve la crate `kp-bus`. Los métodos, los datos y el nivel de acceso de cada
uno están en [`plan-api-dbus.md`](../plan-api-dbus.md). Si la app no está en
marcha, una llamada la arranca oculta y bloqueada
(`packaging/dbus/org.kryptopass.Vault.service.in`).

```bash
busctl --user get-property org.kryptopass.Vault /org/kryptopass/Vault org.kryptopass.Vault.Session Locked
busctl --user call org.kryptopass.Vault /org/kryptopass/Vault org.kryptopass.Vault.Window Show
busctl --user call org.kryptopass.Vault /org/kryptopass/Vault org.kryptopass.Vault.Devices List
```

## KRunner

`/Runner` ya no existe. El runner `org.kryptopass.krunner` (binario
`kryptopass-krunner`, en `/runner`) implementa `org.kde.krunner1`, se activa
con el prefijo `kp` y usa `org.kryptopass.Vault.Items`: `Search` para los
resultados y `Copy` para copiar. Es un programa de confianza (nivel 2 sin
preguntar), pero cada copia pasa por la aprobación de nivel 3 en la app. Solo
acepta llamadas de KRunner y de plasmashell (`KP_KRUNNER_CALLERS`).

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
