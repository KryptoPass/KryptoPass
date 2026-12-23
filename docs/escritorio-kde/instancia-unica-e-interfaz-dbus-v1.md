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

`/Runner` ya no existe. El runner vive en su propio repo, `kryptopass-krunner`, y
se instala aparte en el mismo prefijo que la app: solo se confía en el que está
junto a su binario, y sin él no aparece su página de ajustes. El runner `org.kryptopass.krunner` (binario
`kryptopass-krunner`, en `/runner`) implementa `org.kde.krunner1`, se activa
con el prefijo `kp` y usa `org.kryptopass.Vault.Items`: `Search` para los
resultados, `Icon` para el icono de cada entrada y `Copy` para copiar. Los
iconos de tema viajan como nombre de icono y las imágenes o favicons como
RGBA normalizado de 64×64 en la propiedad `icon-data` de KRunner. Es un
programa de confianza (nivel 2 sin preguntar), pero copiar pasa por la
aprobación de nivel 3 en la app, según «Preguntar antes de copiar»: una vez por
sesión (por defecto), por cada elemento o nunca. Esa elección la guarda la app
(`KRunnerCopyConfirmation` en `org.kryptopass.desktoprc`), no el archivo del
plugin; un valor desconocido pregunta por cada elemento.

Con la bóveda bloqueada ofrece un único resultado que abre la pantalla de
desbloqueo. Si se desbloquea antes de 2 minutos, KRunner vuelve a abrirse con la
misma búsqueda, sin copiar nada. La búsqueda pendiente solo está en memoria.

El formato de sus preferencias es de la crate `kp-krunner-settings`, en Core. Se editan en la sección «KRunner» de la configuración de
KryptoPass y se guardan en `$XDG_CONFIG_HOME/org.kryptopass.desktop/krunner-v1.json`;
el runner las relee en cada consulta. Incluyen encender o apagar la
integración, qué copia Intro, mostrar usuario y sitio, notificaciones al
copiar, acciones de copia permitidas (contraseña, usuario y TOTP) y, en
Avanzado, la prioridad de categoría de KRunner (0, 30, 50, 70 o 100) y la lista
blanca de programas autorizados. Siempre muestra 8 resultados como máximo y
busca también por carpeta y tipo. Por defecto la lista blanca es KRunner y plasmashell
(`/usr/bin/krunner` y `/usr/bin/plasmashell`, o `KP_KRUNNER_CALLERS` al
compilar); si queda vacía se rechazan todas las llamadas.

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
