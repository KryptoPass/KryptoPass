# Textos de Dispositivos: propuesta de la fase 1

Aprobada y aplicada en el código el 22 de diciembre de 2026; falta probarla en la
aplicación. Lleva [`guia-textos-ui.md`](../guia-textos-ui.md) a la
ventana de Dispositivos y la sincronización.

De 357 filas revisadas: 214 cambian, 42 se eliminan y 101 quedan igual (no se listan).

- **✎**: texto corregido por el editor. **[P]**: el texto actual es falso, engañoso
  o de pruebas. **[UI]**: pide tocar también el código de la pantalla.
- Las líneas son las del 22 de diciembre de 2026.

Abreviaturas: QML y DW `DevicesWindow.qml` · DDP `DeviceDetailsPage.qml` · DSP
`DeviceSetupPage.qml` · SKL `SyncKeyList.qml` · SKP `SyncKeysPicker.qml` · SSM/SSP/SSB
`SyncStatus{Model,Popover,Badge}.qml` · PC `peers_controller.rs` · dev, par, wrk, res,
NET, SRV, KT, IKT, VS: `devices`, `pairing`, `pairing/worker`, `resume`, `network`,
`server`, `key_transfer`, `inbound_key_transfer` y `vault_sync` en `peers_controller/` · SKT
`synthetic_key_transfer.rs`.

## Fallos de código encontrados al revisar

Comprobados leyendo el código, sin ejecutarlo. **Corregidos: 3, 4 y 8.** El resto
sigue pendiente:

1. **Comprobar el servidor ignora «Solo por VPN»**, también al guardar uno nuevo
   (`server.rs`, `kp-lan/src/server.rs`).
2. **Una configuración de red ilegible se reescribe con valores por defecto** al
   cambiar un interruptor (`network.rs`, `configure_privacy`).
3. **Recibir una clave puede decir «se descartó lo recibido» con la importación ya en
   marcha.** La clave puede quedar en GnuPG (`inbound_key_transfer.rs`).
4. **El diálogo de recibir clave se queda sin botones** si no se puede enviar la
   respuesta: ni `canDecide` ni `finished` son ciertos.
5. **Un corte de red al vincular se clasifica como fallo de autenticación**
   (`kp-peers/src/lib.rs`, `classify`).

Señalados por los redactores, por comprobar:

6. Al cancelar un envío mientras el teléfono guarda la clave, no se avisa de que quizá
   ya la tiene (`DeviceSetupPage.qml`).
7. `vault_owns_key` responde «no» también cuando no puede abrir la bóveda, y el
   usuario leería que su bóveda no usa esa clave.
8. Varios fallos no quedan en el registro. Hay que añadirlo antes de acortar su texto.

## A. Vincular y lista de dispositivos


### Lista, cabecera y estado vacío

| Dónde | Antes | Después (es) | Después (en) |
|---|---|---|---|
| QML:518 | Tus dispositivos | Dispositivos | Devices |
| QML:524 | Vincula y conecta tus dispositivos | **ELIMINAR** | — |
| QML:524 | Conexión y opciones del dispositivo | **ELIMINAR** | — |
| QML:551 | Actualizar dispositivos y redes | Actualizar | Refresh |
| QML:561 | Borrar todas las vinculaciones… | Desvincular todos… | Unpair All Devices… |
| QML:936 | Dispositivos autorizados | Dispositivos vinculados | Paired Devices |
| QML:942 | Cargando dispositivos autorizados… | Cargando dispositivos… | Loading devices… |
| dev:62 | Cargando dispositivos vinculados… | **ELIMINAR** | — |
| QML:168 | Conectando | Conectando… | Connecting… |
| QML:170 | Reconectando | Reconectando… | Reconnecting… |
| QML:1000 | Más acciones para %1 | Más acciones para «%1» | More actions for “%1” |
| QML:1008 | Ver detalles y opciones | Ver detalles | View Details |
| QML:1056 | Vincula KryptoPass para Android para mantener una conexión segura con este equipo. | Vincula el teléfono para sincronizar la bóveda o enviarle una clave. | Pair your phone to sync your vault or send it a key. |
| dev:115 | No hay dispositivos autorizados. Crea una invitación para vincular Android. | **ELIMINAR** | — |
| dev:117 | Dispositivos recuperados. Selecciona uno y pulsa Reconectar; no necesitas repetir los emojis. | **ELIMINAR** | — |

### Invitación (primer vínculo)

| Dónde | Antes | Después (es) | Después (en) |
|---|---|---|---|
| par:130 | Abriendo identidad protegida por el llavero del sistema… | Preparando la vinculación… | Preparing to pair… |
| QML:247 (nuevo) | En el teléfono, abre Dispositivos y elige Escanear QR. | En el teléfono, abre KryptoPass y escanea este código QR. | On your phone, open KryptoPass and scan this QR code. |
| QML:247 (reconexión) | Escanea el QR y elige Reconectar en Android. El código de conexión caduca en 5 minutos. | **ELIMINAR** | — |
| wrk:204 | Escanea el QR desde Android o copia el código de conexión. | **ELIMINAR** | — |
| QML:637 | Código QR de vinculación local | Código QR para vincular | Pairing QR code |
| QML:656 | Modo emulador: solo para Android en esta computadora. | Modo emulador: solo para Android en este equipo. | Emulator mode: only for Android on this computer. |
| QML:664 | Usar código en lugar de QR | Mostrar código | Show Code |
| QML:679 | Código de invitación de un solo uso | Código de vinculación de un solo uso | Single-use pairing code |

### Comparar los emojis

| Dónde | Antes | Después (es) | Después (en) |
|---|---|---|---|
| QML:692 | Compara los siete elementos | Compara los emojis | Compare the Emojis |
| QML:249 | Compara los siete emojis y sus nombres con Android. Confirma solo si todos coinciden en ambas pantallas. | El teléfono debe mostrar estos siete emojis en el mismo orden. Confirma en ambos solo si coinciden todos. | Your phone should show these seven emojis in the same order. Confirm on both only if all match. |
| wrk:227 | Compara los siete emojis con Android y confirma en ambas pantallas. | **ELIMINAR** | — |
| QML:733 | Elemento %1: %2 | Emoji %1: %2 | Emoji %1: %2 |
| QML:751 | Si un solo emoji o nombre no coincide, rechaza la vinculación. | Si alguno es distinto, pulsa «No coinciden». | If even one is different, select “They Do Not Match”. |
| QML:751 | No se pudo mostrar la comparación completa. Rechaza la vinculación y vuelve a intentarlo. | No se pudieron mostrar los emojis. Pulsa «No coinciden» y vuelve a vincular. | The emojis could not be shown. Select “They Do Not Match” and pair again. |
| QML:251 | La otra pantalla está confirmando la comparación. | Esperando que confirmes en el teléfono… | Waiting for you to confirm on your phone… |
| par:277 | Esperando la confirmación del teléfono… | **ELIMINAR** | — |
| par:279 ✎ | Rechazando… | Vinculación rechazada. | Pairing rejected. |
| wrk:260 | Confianza guardada. Abriendo la sesión autenticada… | Conectando… | Connecting… |

### Reconectar, desconectar y cancelar

| Dónde | Antes | Después (es) | Después (en) |
|---|---|---|---|
| par:49 | Preparando la reconexión LAN con este dispositivo… | Preparando la reconexión… | Preparing to reconnect… |
| par:63 | Listener LAN listo. Abre KryptoPass en Android y pulsa Reconectar para este Desktop. | Abre KryptoPass en el teléfono. Si no se conecta, pulsa «Reconectar». | Open KryptoPass on your phone. If it does not connect, select “Reconnect”. |
| dev:183 | Cerrando la sesión. La confianza guardada se conserva. | Desconectando… | Disconnecting… |
| par:302 | Operación cancelada. La confianza ya guardada se conserva. | Cancelado | Canceled |
| QML:253 | Intentando recuperar la sesión autenticada con este dispositivo. | **ELIMINAR** | — |
| QML:255 | Cerrando el enlace. El dispositivo seguirá emparejado. | **ELIMINAR** | — |
| QML:269 | La operación se canceló. La confianza que ya estaba guardada se conserva. | **ELIMINAR** | — |
| QML:273 | La sesión está desconectada. La confianza guardada se conserva; puedes reconectar el dispositivo. | **ELIMINAR** | — |
| QML:275 | La sesión autenticada está activa. Cerrar esta ventana no la desconecta. | **ELIMINAR** | — |

### Errores (aviso en línea = estado + pista)

| Dónde | Antes | Después (es) | Después (en) |
|---|---|---|---|
| QML:257 | La invitación caducó. Genera una nueva para volver a intentarlo. | Pulsa «Vincular dispositivo» para crear otro. | Select “Pair Device” to get a new one. |
| QML:267 | La vinculación fue rechazada y no se concedió confianza. | El dispositivo no quedó vinculado. | The device was not paired. |
| wrk:299 | La sesión no superó la comprobación de seguridad. La confianza guardada se conserva, pero la conexión se detuvo. | Se detuvo la conexión porque falló una comprobación de seguridad. El dispositivo sigue vinculado. | Connection stopped because a security check failed. The device is still paired. |
| QML:265 | No se autenticó el dispositivo. La confianza no se amplió; genera un código nuevo para reintentar. | **ELIMINAR** | — |
| QML:271 | Comprueba que ambos dispositivos tengan conexión de red y vuelve a intentarlo. | Revisa la red en ambos dispositivos y vuelve a intentarlo. | Check the network on both devices and try again. |
| QML:263 | Comprueba que el llavero del sistema esté disponible y vuelve a intentarlo. | Desbloquéalo y vuelve a intentarlo. | Unlock it and try again. |
| dev:35 | No se pudieron localizar los datos de vinculación. | No se pudieron cargar los dispositivos. | Could not load your devices. |
| res:157 | No se pudieron cargar los dispositivos guardados. | No se pudieron cargar los dispositivos. | Could not load your devices. |
| dev:44, par:192 | No se pudo iniciar el listener de recuperación local. | No se pudo preparar la reconexión. | Could not prepare reconnection. |
| par:75 | No se pudo abrir el perfil existente. No se creó una identidad nueva. | No se pudieron cargar los dispositivos. | Could not load your devices. |
| QML:261 | Vuelve a cargar los dispositivos. Si el problema continúa, consulta el registro de la aplicación. | Cierra KryptoPass, ábrelo de nuevo y vuelve a intentarlo. | Close KryptoPass, open it again and retry. |
| QML:259 | No se cambió la confianza guardada. Comprueba el perfil y vuelve a cargar los dispositivos. | **ELIMINAR** | — |
| par:67 | Este dispositivo ya no está autorizado en este equipo. | Este dispositivo ya no está vinculado. Vuelve a vincularlo. | This device is no longer paired. Pair it again. |
| par:71 | No se pudo iniciar el listener LAN. Revisa la red e inténtalo de nuevo. | No se pudo preparar la reconexión. Revisa la red e inténtalo de nuevo. | Could not prepare reconnection. Check the network and try again. |
| par:165, par:172 | No se pudo localizar el archivo de política de red. / No se pudo leer la política de privacidad de red. No se inició una conexión. | No se pudo leer la configuración de red, así que no se conectó. | Could not read the network settings, so nothing was connected. |
| par:179 | No se pudo guardar la política de red. No se inició una conexión. | No se pudo guardar la configuración de red, así que no se conectó. | Could not save the network settings, so nothing was connected. |
| par:244 | No se pudo preparar el servidor de conexión por Internet. | No se pudo usar el servidor de conexión. Revísalo en «Opciones de conexión». | Could not use the connection server. Check it in Connection Options. |

### Detalle de la conexión (línea bajo el nombre)

| Dónde | Antes | Después (es) | Después (en) |
|---|---|---|---|
| QML:236-241 | igual | **ELIMINAR** | — |
| QML:240 | Comprobando ruta… | Comprobando la conexión… | Checking the connection… |
| dev:457 | Comprobando… | Comprobando la conexión… | Checking the connection… |
| dev (route_label) | (sin traducir) | Red local | Local network |
| dev:459 | Directo | Directo por Internet | Direct over the Internet |
| dev (route_label) ✎ | (sin traducir) | Por Internet, a través del servidor | Over the Internet, through the server |

### Cambiar el nombre

| Dónde | Antes | Después (es) | Después (en) |
|---|---|---|---|
| QML:1436 | Nombre del dispositivo | Cambiar nombre | Rename Device |
| QML:1449 | Nombre del dispositivo | **ELIMINAR** | — |
| QML:1450 | Nombre local del dispositivo | Nombre del dispositivo | Device name |
| QML:1459 | Solo se guarda en este equipo. | Solo se guarda en este equipo. | Only saved on this computer. |
| dev:98 | No se pudieron cargar los nombres locales. La confianza se conserva. | No se pudieron cargar los nombres que pusiste. Los dispositivos siguen vinculados. | Could not load your device names. The devices are still paired. |
| dev:228 | Espera a que termine la operación de conexión antes de cambiar el nombre. | Espera a que termine de conectarse para cambiar el nombre. | Wait for the connection to finish, then rename. |
| dev:234 | Selecciona un dispositivo emparejado. | Elige un dispositivo vinculado. | Choose a paired device. |
| dev:244, 274 | El dispositivo ya no está autorizado. | Este dispositivo ya no está vinculado. | This device is no longer paired. |
| dev:249, 275 | No se pudo localizar el perfil de dispositivos. / No se pudo guardar el nombre. La identidad y la confianza se conservan. | No se pudo guardar el nombre. Inténtalo de nuevo. | Could not save the name. Try again. |
| dev:273 | Usa hasta 64 caracteres y 256 bytes, sin controles ni saltos de línea. | Escribe un nombre más corto, en una sola línea. | Enter a shorter name on a single line. |

### Ya hay una conexión

| Dónde | Antes | Después (es) | Después (en) |
|---|---|---|---|
| QML:1161 | Ahora estás conectado a %1. Para conectar otro dispositivo, abre esta conexión y pulsa Desconectar. Tus dispositivos seguirán vinculados. | Desconecta «%1» para conectar otro dispositivo. | Disconnect “%1” to connect another device. |
| QML:1167 | Volver | Cancelar | Cancel |
| QML:1171 | Ver conexión actual | Ver conexión | View Connection |

### Olvidar y desvincular todo

| Dónde | Antes | Después (es) | Después (en) |
|---|---|---|---|
| QML:1124 | ¿Olvidar dispositivo? | ¿Olvidar «%1»? | Forget “%1”? |
| QML:1128 | Se cerrará la conexión y se eliminarán la autorización y el nombre local de «%1» en este equipo. También olvida este equipo en Android antes de volver a emparejarlos. La bóveda y OpenPGP se conservan. | Dejará de conectarse y sincronizarse, pero conserva lo que ya recibió. Para volver a vincularlo, olvida antes este equipo en él. | It will no longer connect or sync, but it keeps what it already received. To pair it again, first forget this computer on it. |
| QML:1124 | ¿Borrar todas las vinculaciones? | ¿Desvincular todos los dispositivos? | Unpair All Devices? |
| QML:1128 ✎ | Se cerrará la conexión y se borrarán la identidad privada de este perfil de vinculación, sus autorizaciones y nombres locales. La bóveda y las claves OpenPGP se conservan. Para volver a vincular, compara un SAS nuevo. | Perderás los nombres que les pusiste y los teléfonos conservarán lo que ya recibieron. Para volver a vincularlos, olvida antes este equipo en cada uno. | The names you gave them will be lost, and your phones keep what they already received. To pair again, first forget this computer on each one. |
| QML:1138 | Borrar todas las vinculaciones | Desvincular todos | Unpair All |
| dev:351 | Cerrando la sesión y limpiando el perfil de vinculación… | Desvinculando… | Unpairing… |
| dev:414 | Dispositivo olvidado en este equipo. Para volver a vincularlo, compara un SAS nuevo. | Olvida también este equipo en el teléfono. | Now forget this computer on the phone too. |
| dev:418 | Perfil de vinculación eliminado. Crea una invitación para empezar de cero. La bóveda y OpenPGP se conservan. | **ELIMINAR** | — |
| dev:423 | No se completó el borrado. No se creó otra identidad. Puedes reintentar el reinicio del perfil. | No se pudo terminar de desvincular. | Could not finish unpairing. |
| dev:320 | Espera a que termine la operación de la bóveda sintética antes de cambiar el perfil. | **ELIMINAR** | — |
| dev:326 | Cancela la vinculación pendiente antes de borrar dispositivos. | Primero cancela la vinculación en curso. | Cancel the current pairing first. |

## B. Conexión y red


### Estado inicial

| Dónde | Antes | Después (es) | Después (en) |
|---|---|---|---|
| PC:350 | Listo para una prueba local con el emulador. | **ELIMINAR** | — |

### Estado de la conexión (`connection_status`)

| Dónde | Antes | Después (es) | Después (en) |
|---|---|---|---|
| PC:535 (y `pairing/worker.rs` ~260, misma cadena) | Confianza guardada. Abriendo la sesión autenticada… | Conectando… | Connecting… |
| PC:538 | Esperando recuperar la conexión con el dispositivo autorizado… | Reconectando… | Reconnecting… |
| PC:541 | Dispositivo conectado. Sesión autenticada activa. | Conectado | Connected |
| PC:544 | Dispositivo desconectado. La confianza guardada se conserva. | Desconectado | Disconnected |
| PC:547 | La sesión se interrumpió. La confianza guardada se conserva; puedes reconectar. | Conexión interrumpida | Connection interrupted |

### Errores al vincular o conectar (`error_status`)

| Dónde | Antes | Después (es) | Después (en) |
|---|---|---|---|
| PC:438 ✎ | Operación cancelada. | Cancelado | Canceled |
| PC:440 ✎ | La invitación o conexión caducó. Genera otro código. | El código de vinculación caducó. | The pairing code expired. |
| PC:442 | Emparejamiento rechazado. No se concedió confianza. | Vinculación rechazada. | Pairing rejected. |
| PC:444 | No se pudo acceder al llavero del sistema para abrir la identidad de este equipo. | No se pudo abrir el llavero del sistema. | Could not open the system keyring. |
| PC:447 ✎ | No se pudieron cargar los datos de vinculación de este equipo. | No se pudieron cargar los dispositivos. | Could not load your devices. |
| PC:449 ✎ | La confianza se guardó, pero no se pudo abrir la sesión activa. Puedes reconectar. | El dispositivo quedó vinculado, pero no se pudo conectar. | The device was paired but could not connect. |
| PC:452 | El teléfono no completó la conexión de red. Comprueba su error y genera otra invitación; todavía no se verificaron identidades. | No se pudo conectar con el teléfono. | Could not connect to the phone. |
| PC:455 ✎ | La verificación criptográfica no se completó. No se autorizó el dispositivo. Genera una invitación nueva. | No se completó la comprobación de seguridad y el dispositivo no se vinculó. Crea un código nuevo. | The security check was not completed, so the device was not paired. Create a new code. |

### Pausas por las opciones de red (`NetworkPrivacyBlocked`)

| Dónde | Antes | Después (es) | Después (en) |
|---|---|---|---|
| PC:460 | No se puede comprobar si la conexión a Internet pasa por una VPN en este sistema, así que quedó en pausa. | Internet en pausa: no se puede comprobar la VPN. Usa la red local o desactiva «Internet solo por VPN». | Internet is paused: cannot check for a VPN. Use the local network or turn off “Internet only through a VPN”. |
| PC:464 | Elegiste usar Internet solo a través de VPN y ahora no hay una VPN activa. Conéctala para continuar. | «Internet solo por VPN» está activado y tu Internet no pasa por una VPN. Conecta la VPN. | “Internet only through a VPN” is on, and your Internet is not going through one. Connect your VPN. |
| PC:468 | Hay una VPN conectada y «Red local con VPN» está apagado, así que no se usa la red local. | Red local en pausa por la VPN. Activa «Red local con VPN» o desconecta la VPN. | Local network paused because of the VPN. Turn on “Local network with VPN” or disconnect the VPN. |
| PC:478 | La política de privacidad cambió. La operación se cerró sin reutilizar su ruta anterior. | Conexión cerrada porque cambió la configuración de red. | Connection closed because the network settings changed. |
| PC:482 | La ruta de red cambió. La operación se cerró y no se reintentó por otra interfaz. | Conexión cerrada porque cambió la red. Inténtalo de nuevo. | Connection closed because your network changed. Try again. |
| PC:485 | No se pudo verificar la ruta del sistema. La conexión quedó bloqueada. | Conexión bloqueada: no se pudo comprobar la red. Revisa la conexión e inténtalo de nuevo. | Connection blocked: could not check your network. Check that you are online and try again. |

### Resumen de red (una línea «red local · Internet»)

| Dónde | Antes | Después (es) | Después (en) |
|---|---|---|---|
| NET:13 | Interfaz elegida sin dirección | Red elegida sin conexión | Chosen network not connected |
| NET:15 | LAN en %1 direcciones | Red local | Local network |
| NET:16 | LAN apagada con VPN | Red local en pausa por VPN | Local network paused by VPN |
| NET:18 | LAN no disponible | Red local no disponible | Local network unavailable |
| NET:24 | Internet en pausa: sin VPN | Internet en pausa: conecta la VPN | Internet paused: connect your VPN |
| NET:25 | Internet en pausa: no se puede comprobar la VPN | Internet en pausa: no se puede comprobar la VPN | Internet paused: cannot check the VPN |

### Cargar y guardar las opciones de red

| Dónde | Antes | Después (es) | Después (en) |
|---|---|---|---|
| NET:46 | No se pudo leer la política de privacidad de red. Las conexiones de recuperación quedan bloqueadas hasta reparar la configuración. | No se pudo leer la configuración de red y no habrá conexiones. Revisa «Internet solo por VPN» y cambia una opción para guardarla. | Could not read the network settings, so nothing will connect. Check “Internet only through a VPN”, then change an option to save again. |
| NET:162 | No se pudo guardar la interfaz LAN. No se aplicaron cambios. | No se pudo guardar la red elegida. No cambió nada. | Could not save the chosen network. Nothing changed. |
| NET:206 | No se pudo localizar el archivo de política de red. No se aplicaron cambios. | No se pudo guardar la configuración de red. No cambió nada. | Could not save the network settings. Nothing changed. |
| NET:228 | No se pudo guardar la política de red. No se aplicaron cambios. | No se pudo guardar la configuración de red. No cambió nada. | Could not save the network settings. Nothing changed. |
| NET:256 | La política de red cambió. Se está cerrando la operación y no se reutilizará su ruta anterior. | Conexión cerrada porque cambió la configuración de red. | Connection closed because the network settings changed. |

### Lista de redes (Avanzado)

| Dónde | Antes | Después (es) | Después (en) |
|---|---|---|---|
| NET:101 | %1 (no conectada) | %1 — no conectada | %1 — not connected |

### Comprobar el servidor

| Dónde | Antes | Después (es) | Después (en) |
|---|---|---|---|
| SRV:21 | Escribe un nombre de servidor como signal.kryptopass.org, sin ruta. | Escribe solo el nombre del servidor, como signal.kryptopass.org. | Enter just the server name, such as signal.kryptopass.org. |
| SRV:93 | Vincula antes un dispositivo: la comprobación firma con la identidad de este equipo. | No se pudo comprobar el servidor. Si aún no has vinculado un dispositivo, vincula uno. | Could not check the server. If you have not paired a device yet, pair one first. |
| SRV:96 | Servidor correcto · TURN disponible | Servidor disponible | Server available |
| SRV:98 | Servidor correcto · TURN: este equipo no está en la lista de acceso del servidor | El servidor responde, pero no autoriza a este equipo. En algunas redes puede fallar la conexión por Internet. | The server responds but has not authorized this computer. Internet connections may fail on some networks. |
| SRV:100 | Servidor correcto · TURN no disponible | El servidor responde, pero ahora no puede hacer de intermediario. En algunas redes puede fallar la conexión por Internet. | The server responds but cannot relay right now. Internet connections may fail on some networks. |
| SRV:101 | El servidor no responde | El servidor no responde y no habrá conexión por Internet. Revisa su nombre y tu conexión. | The server is not responding, so Internet connections will not work. Check its name and your connection. |

### QML: red, servidor y Avanzado

| Dónde | Antes | Después (es) | Después (en) |
|---|---|---|---|
| QML:796 | Solo por VPN | Internet solo por VPN | Internet only through a VPN |
| QML:828, 845 | Servidor de señalización | Servidor de conexión | Connection server |
| QML:883 | Interfaz LAN: | Adaptador de red local: | Local network adapter: |
| QML:891 | Interfaz LAN | Adaptador de red local | Local network adapter |

## C. Claves y sincronización


### Recién vinculado: «Configurar el teléfono»

| Dónde | Antes | Después (es) | Después (en) |
|---|---|---|---|
| DSP:151,162 | Clave | Clave privada | Private key |
| DSP (nuevo, bajo la lista; solo si no `alreadyThere`) [P][UI] | (no existe) | Se envía una copia a %1, protegida por su contraseña. | A copy goes to %1, still protected by its passphrase. |
| DSP:177 | GnuPG no tiene ninguna clave privada válida que se pueda enviar. | No hay ninguna clave que se pueda enviar. Crea o importa una en Claves. | There is no key that can be sent. Create or import one in Keys. |
| DSP:192 | Detalles | Huella de la clave | Key Fingerprint |
| DSP:205 | Fingerprint completo de tu clave | Huella de la clave | Key fingerprint |

### Envío en curso y aceptación en el teléfono

| Dónde | Antes | Después (es) | Después (en) |
|---|---|---|---|
| DSP:255 | Acéptala en %1. | Acepta la clave en %1. | Accept the key on %1. |
| DW:197 | Enviando tu clave | Enviando la clave… | Sending the key… |
| DW:191 | Lista para enviar la clave elegida | **ELIMINAR** | — |
| DW:193 | Este dispositivo no admite recibir la clave | Este teléfono no puede recibir claves. | This phone cannot receive keys. |
| DW:195 | Esperando que aceptes en el teléfono | **ELIMINAR** | — |
| DW:199 | Esperando que el teléfono la guarde | **ELIMINAR** | — |
| DW:201 | El teléfono guardó tu clave y comprobó que puede descifrar | **ELIMINAR** | — |

### Fallos al enviar

| Dónde | Antes | Después (es) | Después (en) |
|---|---|---|---|
| DW:220 [P][UI] | Android rechazó la oferta | El teléfono rechazó la clave y no la guardó. | The phone rejected the key and did not store it. |
| DW:222 [P][UI] | Transferencia cancelada | El teléfono canceló y no guardó la clave. | The phone canceled and did not store the key. |
| DW:224 [P][UI] | La transferencia caducó | Se agotó el tiempo. El teléfono no guardó la clave. | Time ran out. The phone did not store the key. |
| DW:226 [P][UI] | Conexión perdida; el resultado es incierto | Puede que el teléfono haya guardado la clave. Compruébalo allí antes de reenviarla. | The phone may have stored the key. Check there before sending it again. |
| DW:228 [P][UI] | La transferencia falló | No se pudo enviar la clave. El teléfono no la guardó. | The key could not be sent. The phone did not store it. |
| DSP:118 [P] | Se perdió la conexión antes de que el teléfono confirmara la clave. | Se perdió la conexión. Comprueba si el teléfono ya tiene la clave antes de reenviarla. | Connection lost. Check whether the phone has the key before sending it again. |
| DW:319 | El teléfono no tiene una huella registrada. Regístrala en sus ajustes para recibir la clave. | Para recibir la clave, registra una huella dactilar en los ajustes de Android del teléfono. | To receive the key, add a fingerprint in the phone's Android settings. |
| DW:321 | El teléfono ya guarda el máximo de claves. | El teléfono no admite más claves. Quita una allí primero. | The phone cannot store more keys. Remove one there first. |
| DW:323 | El teléfono no puede recibir claves en este momento. | El teléfono no puede recibir claves ahora. | The phone cannot receive keys right now. |
| DW:325 | Este teléfono no admite la transferencia de claves. | Este teléfono no puede recibir claves. | This phone cannot receive keys. |
| KT:98 | Este teléfono no admite la transferencia de claves. | Este teléfono no puede recibir claves. | This phone cannot receive keys. |
| KT:102 | No se pudo exportar tu clave: se canceló la contraseña o la clave no está disponible. No se envió material privado. | No se envió la clave. Puede que se cancelara la contraseña o que la clave no esté disponible. | The key was not sent. The passphrase may have been canceled, or the key is not available. |
| KT:118 [P] | Ya se inició una transferencia en esta sesión. | Hay otra transferencia de clave en curso. Espera a que termine e inténtalo de nuevo. | Another key transfer is in progress. Wait for it to finish and try again. |
| KT:127 [P] | La sesión o la generación cambió. Vuelve a conectar antes de intentarlo. | La conexión con el teléfono cambió. No se envió la clave; inténtalo de nuevo. | The connection to the phone changed. The key was not sent; try again. |
| KT:194 | Selecciona un teléfono autorizado y conectado. | Elige un teléfono conectado. | Choose a connected phone. |
| KT:202 [P] | La sesión cambió. Vuelve a abrir la confirmación. | La conexión con el teléfono cambió. No se envió la clave; inténtalo de nuevo. | The connection to the phone changed. The key was not sent; try again. |
| KT:221 | La clave elegida no es válida. Vuelve a abrir la selección y revisa su huella. | Esta clave no se puede enviar. Elige otra. | This key cannot be sent. Choose another one. |
| KT:249 | El teléfono ya no está conectado o no admite recibir esta clave. | El teléfono no está listo. Abre KryptoPass en él e inténtalo de nuevo. | The phone is not ready. Open KryptoPass on it and try again. |
| KT:256 [P] | No se pudo acceder al dueño de la sesión activa. | No se pudo enviar la clave. Reconecta el teléfono e inténtalo de nuevo. | The key could not be sent. Reconnect the phone and try again. |
| KT:334 | La sesión cambió antes de activar la transferencia. No se enviará material privado. | La conexión con el teléfono cambió. No se envió la clave; inténtalo de nuevo. | The connection to the phone changed. The key was not sent; try again. |

### Envío terminado

| Dónde | Antes | Después (es) | Después (en) |
|---|---|---|---|
| DSP:275 | La sincronización de la bóveda está activada con este teléfono. | Sincronización activada en este equipo. | Sync is on on this computer. |
| DSP:275 | La bóveda se sincronizará cuando el teléfono se reconecte. | La bóveda se sincronizará al reconectar el teléfono. | The vault will sync when the phone reconnects. |
| DSP:299 [UI] ✎ | Si Sync está desactivado en el teléfono, actívalo allí: Dispositivos → este equipo. | Si está desactivada en el teléfono, actívala en Dispositivos vinculados > este equipo. | If it is off on the phone, turn it on in Linked devices > this computer. |
| VS:251 (éxito) | Clave enviada: sus elementos ya se sincronizan con el teléfono. | **ELIMINAR** | — |

### Detalle del dispositivo

| Dónde | Antes | Después (es) | Después (en) |
|---|---|---|---|
| DDP:80 [UI] | · Vinculado | **ELIMINAR** | — |
| DDP:138 (activada y conectado) [UI] | Activada · se sincroniza mientras la bóveda está desbloqueada. | **ELIMINAR** | — |
| DDP:138 (activada sin conexión) | Activada · esperando que el dispositivo se conecte. | Esperando al teléfono | Waiting for the phone to connect |
| DDP:138 (desactivada) ✎ | Comparte los elementos de esta bóveda. El teléfono necesita su clave OpenPGP y tener Sync activado. | Mantiene al día los elementos en este equipo y en el teléfono. El teléfono necesita tu clave y la sincronización activada. | Keeps items up to date on this computer and the phone. The phone needs your key and sync turned on. |
| DDP:157 [UI] ✎ | El teléfono tiene la clave de %1, pero no se sincroniza. Hasta que la añadas, allí solo se abren los elementos con las claves que sí se sincronizan, aunque esa clave tenga permiso sobre ellos. | El teléfono tiene la clave de %1, pero no se sincroniza. Sus elementos nuevos no llegarán allí. | The phone has %1's key, but it is not syncing. Its new items will not reach the phone. |
| DDP:160 [UI] | Sincronizar la clave de %1 | **ELIMINAR** | — |
| DDP:171 [UI] | La bóveda de Desktop está bloqueada. Los cambios siguen llegando cifrados y se podrán ver al desbloquearla. | **ELIMINAR** | — |
| DDP:177 | La sincronización sigue, pero Desktop no puede abrir lo que llega cifrado para la clave de %1 hasta que la desbloquees. | Desbloquea la clave de %1 para ver los elementos que la usan. | Unlock %1's key to see the items that use it. |
| DDP:205 | Clave OpenPGP | Enviar una clave | Send a Key |
| DDP:209 | Envía una de tus claves privadas a este dispositivo. Sigue protegida por su contraseña. | Copia una de tus claves privadas en este dispositivo, protegida por su contraseña. | Copies one of your private keys to this device, still protected by its passphrase. |
| DDP:216 [UI] | Enviar otra clave… | Enviar clave… | Send Key… |
| DDP:216 [UI] | Enviar clave y sincronizar… | Enviar clave… | Send Key… |
| DDP:270 [UI] | Desconectar conserva la vinculación. Olvidar retira el permiso de este dispositivo en este equipo. | **ELIMINAR** | — |

### Claves sincronizadas y selector

| Dónde | Antes | Después (es) | Después (en) |
|---|---|---|---|
| SKL:47 | El teléfono no tiene esta clave, así que no se sincroniza. | Falta en el teléfono | Missing on the phone |
| SKL:50 | Se sincroniza. | Se sincroniza | Syncing |
| SKL:50 | Se sincroniza. No se pudieron comprobar las claves del teléfono. | Se sincroniza · sin comprobar | Syncing · not checked |
| SKL:53 | El teléfono la tiene, pero no se sincroniza. | No se sincroniza | Not syncing |
| SKL:53 | Solo la tiene el teléfono; Desktop no tiene su clave privada. | Solo en el teléfono | Only on the phone |
| SKL:55 | Solo en Desktop: el teléfono no la tiene. | Solo en este equipo | Only on this computer |
| SKL:55 [P] | Solo en Desktop. | Sin comprobar | Phone not checked |
| SKL:74 | Claves en sincronización (%1 de %2) | Claves sincronizadas (%1 de %2) | Synced keys (%1 of %2) |
| SKL:79 | Actualizar | Sincronizar ahora | Sync Now |
| SKL:85 [P] | Vuelve a negociar con el teléfono para leer sus claves actuales | **ELIMINAR** | — |
| SKL:122 [UI] | Desbloquear… | **ELIMINAR** | — |
| SKL:145 | Aún no hay claves con parte privada en este equipo. | No hay claves privadas en este equipo. | There are no private keys on this computer. |
| SKP:58 (conocidas) [P] | Se sincronizan los elementos cifrados solo con una de las claves marcadas. Solo se muestran las claves que tienen este equipo y el teléfono. | Se sincronizan los elementos que usan alguna de las claves marcadas. | Items that use any checked key are synced. |
| SKP:58 (sin comprobar) [P] | Se sincronizan los elementos cifrados solo con una de las claves marcadas. No se pudo comprobar qué claves tiene el teléfono: marca únicamente las que tiene, o no podrá abrir esos elementos. | Se sincronizan los elementos de las claves marcadas. Marca solo las que tenga el teléfono o no podrá abrirlos. | Items that use any checked key are synced. Check only keys the phone has, or it cannot open them. |
| SKP:24 [UI] | Aceptar | Sincronizar | Sync |
| SKP:79 | No hay claves con clave privada válida en este equipo. | No hay ninguna clave privada válida en este equipo. | There is no valid private key on this computer. |
| SKP:79 | El teléfono no tiene ninguna de las claves de este equipo. Envíale una clave desde Dispositivos primero. | El teléfono no tiene ninguna de tus claves. Envíale una primero. | The phone has none of your keys. Send it one first. |

### Activar, desactivar y sincronizar

| Dónde | Antes | Después (es) | Después (en) |
|---|---|---|---|
| VS:120 [P] ✎ | Sincronización activada. Si el teléfono aún no la tiene activada, actívala allí: Dispositivos → este Desktop → Sincronizar mi bóveda. | Actívala también en el teléfono, en Dispositivos vinculados > este equipo. | Turn it on on the phone too, in Linked devices > this computer. |
| VS:122 [P] | Sincronización desactivada. La bóveda no cambió. | El teléfono conserva lo que ya recibió. | The phone keeps what it already received. |
| VS:7 (guardar) | No se pudo acceder a la configuración de Sync de este equipo. | No se pudo guardar la configuración de sincronización. Inténtalo de nuevo. | The sync settings could not be saved. Try again. |
| VS:251 (fallo al guardar tras enviar) [P][UI] | (usa VS:7) | La clave se envió, pero no se activó la sincronización. Actívala en este dispositivo. | The key was sent, but sync was not turned on. Turn it on in this device. |
| VS:187 (fallo al indexar) [P][UI] | (usa VS:7) | No se pudieron mostrar los cambios recibidos. KryptoPass lo volverá a intentar. | Received changes could not be shown. KryptoPass will try again. |
| VS:179 [UI] | Bóveda sincronizada: %1 recibidos. | **ELIMINAR** | — |
| VS:306 [UI] | Clave desbloqueada. La sincronización continuará en unos segundos. | **ELIMINAR** | — |
| VS:315 [P][UI] | (error crudo) | No se desbloqueó la clave. Inténtalo de nuevo. | The key was not unlocked. Try again. |

### Indicador y ventana flotante de sincronización

| Dónde | Antes | Después (es) | Después (en) |
|---|---|---|---|
| SSB:95 | Estado de la bóveda: %1 | Sincronización: %1 | Sync: %1 |
| SSM:32 | Conectado · ninguna clave se sincroniza | Conectado | Connected |
| SSM:34 | Última sincronización %1 | Sincronizado %1 | Synced %1 |
| SSM:40 | Falló la conexión | Conexión interrumpida | Connection interrupted |
| SSM:101 | Falta una contraseña | Clave bloqueada | A key is locked |
| SSM:118 | La sincronización sigue. Lo que llega cifrado para una clave sin contraseña se verá al desbloquearla. | Desbloquea la clave en Dispositivos para ver los elementos que la usan. | Unlock the key in Devices to see the items that use it. |
| SSM:124 | Sin conexión con %1. La bóveda se sincroniza al volver a conectarse. | Sin conexión con %1. Se sincronizará al reconectar. | No connection with %1. Sync will resume on reconnecting. |
| SSM:128 [UI] | %1 está conectado, pero ninguna clave se sincroniza con él. + Elige las claves en Dispositivos. | Ninguna clave se sincroniza con %1. Elige una en Dispositivos. | No key syncs with %1. Choose one in Devices. |
| SSM:128 | Ninguna clave se sincroniza con %1. | **ELIMINAR** | — |
| SSM:130, SSP:31 [P] | Ningún dispositivo vinculado. La bóveda solo está en este equipo. | Ningún dispositivo vinculado | No paired devices |
| SSP:78 | Actualizar | Sincronizar ahora | Sync Now |

### Recibir una clave desde el teléfono

| Dónde | Antes | Después (es) | Después (en) |
|---|---|---|---|
| DW:1333 | Recibir tu clave OpenPGP desde el teléfono | Recibir clave del teléfono | Receive Key from Phone |
| DW:1344 | Origen: %1 | De: %1 | From: %1 |
| DW:1350 [P] | Fingerprint completo de la clave ofrecida. Compáralo con el que muestra el teléfono: | Acepta solo si esta huella coincide con la del teléfono. | Accept only if this fingerprint matches the one on the phone. |
| DW:1360 | Fingerprint completo de la clave ofrecida | Huella de la clave | Key fingerprint |
| DW:1371 | Solo se aceptará la clave privada protegida con contraseña de esta huella. Después de importarla, GnuPG puede pedirte su contraseña para comprobar que funciona. | La clave privada se añadirá a GnuPG en este equipo. Puede pedirte su contraseña. | The private key will be added to GnuPG on this computer. You may be asked for its passphrase. |
| DW:106, IKT:127 [UI] | Revisando la clave ofrecida… | Comprobando la clave… | Checking the key… (solo DW; ELIMINAR IKT) |
| DW:108 [P][UI] | Esperando tu decisión | **ELIMINAR** | — |
| DW:110 [UI] | Recibiendo (%1 de %2 bytes) | Recibiendo la clave… | Receiving the key… |
| IKT:148 [UI] | Recibiendo la clave del teléfono… | **ELIMINAR** | — |
| DW:112 | Importando en GnuPG | Importando la clave en GnuPG… | Importing the key into GnuPG… |
| IKT:155, IKT:386 [UI] | Clave recibida y verificada (SHA-256). Importando en GnuPG… / Importando la clave en GnuPG… | **ELIMINAR** | — |
| DW:114 | Comprobando el desafío | Comprobando la clave… GnuPG puede pedir su contraseña. | Checking the key… GnuPG may ask for its passphrase. |
| IKT:384 [UI] | Clave importada. Comprobando que descifra el desafío; GnuPG puede pedir su contraseña… | **ELIMINAR** | — |
| DW:116,118,120,122,124 [UI] | Completado / Rechazada / Cancelada por el teléfono / Caducada / Error | **ELIMINAR** | — |
| IKT:318 | Aceptada. Esperando la clave del teléfono… | Esperando la clave del teléfono… | Waiting for the key from the phone… |
| IKT:320 | Rechazaste la transferencia. No se recibirá nada. | Clave rechazada. No se recibió nada. | Key rejected. Nothing was received. |
| IKT:169 | Transferencia rechazada. No se recibió nada. | Clave rechazada. No se recibió nada. | Key rejected. Nothing was received. |
| IKT:342 | No se pudo enviar tu decisión: la sesión cambió o la oferta caducó. | No se pudo enviar tu respuesta. Envía la clave otra vez desde el teléfono. | Your answer could not be sent. Send the key again from the phone. |
| IKT:419 | Clave importada y comprobada. Enviando la confirmación al teléfono… | Confirmando al teléfono… | Confirming to the phone… |
| IKT:163 [P] | Clave importada en GnuPG y comprobada con el desafío. El teléfono recibió la confirmación. | Clave importada | Key imported |
| IKT:176 [P] | El teléfono canceló la transferencia. Se descartó lo recibido. | A: El teléfono canceló el envío. No se importó nada. / B: El teléfono canceló el envío. + B | A: The phone canceled. Nothing was imported. / B: The phone canceled. + B |
| IKT:183 [P] | La transferencia caducó (5 minutos desde la oferta). Se descartó lo recibido. | A: Se agotó el tiempo. No se importó nada. / B: Se agotó el tiempo. + B | A: Time ran out. Nothing was imported. / B: Time ran out. + B |
| IKT:194 | La transferencia no respetó el orden o el tamaño anunciado. Se descartó lo recibido. | La clave llegó incompleta. No se importó nada. Envíala otra vez desde el teléfono. | The key arrived incomplete. Nothing was imported. Send it again from the phone. |
| IKT:197 | La clave recibida no coincide con la oferta (SHA-256). Se descartó. | La clave llegó dañada. No se importó nada. Envíala otra vez desde el teléfono. | The key arrived damaged. Nothing was imported. Send it again from the phone. |
| IKT:201 [P] | El teléfono interrumpió la transferencia. Se descartó lo recibido. | A: El teléfono interrumpió el envío. No se importó nada. / B: El teléfono interrumpió el envío. + B | A: The phone stopped the transfer. Nothing was imported. / B: The phone stopped the transfer. + B |
| IKT:206 [P] | Se perdió la conexión antes de terminar. Se descartó lo recibido. | A: Se perdió la conexión. No se importó nada. / B: Se perdió la conexión. + B | A: Connection lost. Nothing was imported. / B: Connection lost. + B |
| IKT:211 [P] | No se pudo importar o comprobar la clave. Se descartó lo recibido. | A: No se pudo recibir la clave. Envíala otra vez desde el teléfono. / B: No se pudo comprobar la clave. + B | A: The key could not be received. Send it again from the phone. / B: The key could not be checked. + B |
| IKT:430 | La sesión cambió antes de importar. No se importó nada. | La conexión cambió. No se importó nada. Envía la clave otra vez desde el teléfono. | The connection changed. Nothing was imported. Send the key again from the phone. |
| IKT:419 cuando la fase ya es cancelada, caducada o fallida [P][UI] | (Clave importada… Enviando la confirmación…) | La clave se importó en GnuPG, pero el teléfono no recibió confirmación. | The key was imported into GnuPG, but the phone got no confirmation. |
| SKT:220 | La clave ya no pertenece a la bóveda activa. No se importó nada. | La bóveda ya no usa esta clave. No se importó nada. | The vault no longer uses this key. Nothing was imported. |
| SKT:223 | El bloque recibido no es una única clave privada protegida con contraseña con la huella ofrecida. No se importó nada. | Lo recibido no es la clave esperada protegida con contraseña. No se importó nada. | What arrived is not the expected passphrase-protected key. Nothing was imported. |
| SKT:226 [P] | GnuPG no pudo importar la clave. Revisa GnuPG y vuelve a intentarlo desde el teléfono. | GnuPG no pudo importar la clave completa. Revísala en Claves antes de reenviarla. | GnuPG could not import the key completely. Check it in Keys before sending it again. |
| SKT:229 | La clave se importó en GnuPG, pero no se pudo descifrar el desafío (¿contraseña cancelada o incorrecta?). El teléfono no recibirá confirmación. | La clave quedó en GnuPG sin comprobar y el teléfono no recibirá confirmación. Envíala otra vez para comprobarla. | The key is in GnuPG but could not be checked, so the phone gets no confirmation. Send it again to check it. |
| SKT:151 | Es una clave de tu bóveda y no está en GnuPG: se creará al importarla. | Es una clave de tu bóveda. Se añadirá a GnuPG. | A key from your vault. It will be added to GnuPG. |
| SKT:154 | Es una clave de tu bóveda. GnuPG solo tiene su parte pública: se añadirá la parte privada. | Es una clave de tu bóveda. La clave privada se añadirá a la pública que ya tienes. | A key from your vault. The private key will be added to the public one in GnuPG. |
| SKT:157 | Es una clave de tu bóveda y ya está en GnuPG: se combinará (identidades, subclaves y firmas nuevas). No se borra nada. | Esta clave ya está en GnuPG. Se añadirá lo nuevo sin eliminar nada. | This key is already in GnuPG. Anything new is added; nothing is deleted. |
| SKT:160 | Esta clave no es la principal de la bóveda activa ni cifra ninguno de sus elementos. Se rechazó automáticamente. | Rechazada: tu bóveda no usa esta clave. No se recibió nada. | Rejected: your vault does not use this key. Nothing was received. |
| SKT:163 | No hay una bóveda activa con la que comparar. Se rechazó automáticamente. | Rechazada: aún no hay una bóveda en este equipo. | Rejected: there is no vault on this computer yet. |
| SKT:166 | No se pudo consultar GnuPG para revisar la clave. Se rechazó automáticamente. | Rechazada: GnuPG no pudo revisar la clave. Envíala otra vez desde el teléfono. | Rejected: GnuPG could not check the key. Send it again from the phone. |
| IKT:287 [P][UI] | (repetido) | **ELIMINAR** | — |
