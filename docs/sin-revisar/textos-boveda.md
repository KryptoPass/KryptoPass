# Textos de la bóveda: propuesta de la fase 2

Aprobada y aplicada en el código el 22 de diciembre de 2026; falta probarla en la
aplicación. Lleva [`guia-textos-ui.md`](../guia-textos-ui.md) a
desbloquear, lista, detalle, edición, acceso, carpetas, eliminación, versiones y
conflictos.

242 textos cambian y 13 se eliminan de lo visible. Lo que no aparece se queda igual.

- **[P]**: el texto actual es falso o calla algo importante. **[UI]**: hay que tocar
  también la pantalla.
- «igual» en la columna de inglés: solo cambia el español.
- Las líneas son las del 22 de diciembre de 2026.

Fuera de esta fase: la vista de Claves, el selector de cuándo pedir la contraseña
(Configuración), importación, copias de seguridad y primer inicio.

Cambios respecto a la propuesta:

- En los diálogos de eliminar, el nombre va en el cuerpo y no en el título: el título
  interpreta etiquetas y recorta los nombres largos.
- «Código temporal que se renueva automáticamente» se queda: solo lo lee el lector de
  pantalla y evita que anuncie la cuenta atrás cada segundo.
- La dirección web no válida dice «Revisa %1: la dirección web no es válida».

## Decisiones de vocabulario

| Ahora | Propuesta | Motivo |
|---|---|---|
| Elemento **vinculado** | Elemento **asociado** | «Vincular» es solo para dispositivos y el navegador (glosario) |
| TOTP, semilla, Base32 | **Código de verificación** y **clave de configuración** | Son los nombres que muestran los sitios web |
| Secreto personalizado | **Elemento personalizado** | «Elemento» es el nombre de todo lo guardado |
| Spoiler | **Texto oculto** | |
| Vencimiento | **Caducidad** | Glosario |
| Agregar, seleccionar | **Añadir, elegir** | Glosario |

Excepción que habría que anotar en la guía: **CVV**, **PIN**, **WEP** y **WPA** se
quedan, porque así aparecen en la tarjeta y en el router.

## Textos que nadie ve

El controlador de la bóveda escribe 25 estados («Bóveda cargada», «Elemento listo
para editar», «Descifrando…») en una propiedad que ninguna pantalla muestra. No hace
falta pulirlos: se vacían y dejan de traducirse. Están en `secrets_controller.rs`,
`conflicts.rs`, `detail.rs`, `editor.rs`, `lifecycle.rs` y `organize.rs`.

## Fallos de código vistos al revisar

Solo anotados, leyendo el código. No son parte de este trabajo.

1. La contraseña de una clave SSH no se comprueba al importarla
   (`editor.rs`, `prepare_ssh_key`): una equivocada se guarda sin aviso.
2. Si no se puede recordar qué bóveda está activa, el aviso va a una propiedad que no
   se muestra (`lifecycle.rs`, `set_active_vault`).
3. Al guardar, el contenido y el acceso se cambian en dos pasos. Si falla el segundo,
   se lee «no se pudo guardar» aunque el contenido ya cambió (`editor.rs`).
4. La papelera vacía ofrece «Crear elemento…» (`EntryListPane.qml`).

## 1. Bloquear y desbloquear

| Dónde | Antes | Después (es) | Después (en) |
|---|---|---|---|
| lifecycle:214 | No se pudo verificar tu clave. La bóveda sigue bloqueada. | No se pudo desbloquear la bóveda. Inténtalo de nuevo. | The vault could not be unlocked. Try again. |
| lifecycle:200 | No hay en este equipo una clave privada de esta bóveda. Importa tu clave para desbloquearla. | Este equipo no tiene la clave de esta bóveda. Impórtala para desbloquearla. | This computer does not have the key for this vault. Import it to unlock the vault. |
| lifecycle:150 | Desbloquea la sesión del escritorio antes de acceder a la bóveda. | Desbloquea la sesión del equipo para abrir la bóveda. | Unlock your computer session to open the vault. |
| lifecycle:156 | Espera a que termine la operación antes de acceder a la bóveda. | Espera a que termine la operación en curso. | Wait for the current operation to finish. |
| lifecycle:134 | Espera a que termine el guardado antes de bloquear la bóveda. | Espera a que termine la operación en curso.<br>_El bloqueo también espera por otras operaciones, no solo al guardar_ | Wait for the current operation to finish. |
| Main:244 | Espera a que termine la operación actual antes de bloquear la bóveda. | Espera a que termine la operación en curso. | Wait for the current operation to finish. |
| Main:253, lifecycle:69 | Espera a que termine la operación actual antes de cambiar de bóveda. | Espera a que termine la operación en curso. | Wait for the current operation to finish. |
| Main:300 | Espera a que termine la operación actual antes de continuar. | Espera a que termine la operación en curso. | Wait for the current operation to finish. |
| Main:349 | Espera a que termine la operación actual antes de salir. | Espera a que termine la operación en curso. | Wait for the current operation to finish. |
| Main:466 | Guarda o descarta los cambios de carpeta antes de salir. | Guarda o descarta los cambios de la carpeta para salir. | Save or discard the folder changes to quit. |
| Main:543 | GnuPG sigue recordando la contraseña de una de tus claves. KryptoPass seguirá intentando borrarla. | Una de tus claves sigue desbloqueada en GnuPG. KryptoPass volverá a intentar bloquearla.<br>_Riesgo real: se permite pasar de 80 caracteres_ | One of your keys is still unlocked in GnuPG. KryptoPass will try to lock it again. |
| lifecycle:56 | No se pudo cargar la bóveda. | No se pudo abrir la bóveda. Inténtalo de nuevo. | The vault could not be opened. Try again. |
| lifecycle:76 | Selecciona un archivo local de bóveda existente. | Elige un archivo de bóveda de este equipo. | Choose a vault file on this computer. |
| lifecycle:124 | No se pudo abrir la bóveda restaurada. La bóveda activa no cambió. | No se pudo abrir la bóveda restaurada. Prueba con otra copia de seguridad.<br>_[P] «No cambió» no siempre es cierto: puede fallar después de cambiarla_ | The restored vault could not be opened. Try another backup. |
| lifecycle:233 | No se pudo guardar la configuración inicial. | No se pudo guardar la configuración. Inténtalo de nuevo. | Could not save the settings. Try again. |
| lifecycle:247 | La clave elegida para la bóveda no es válida. | No se puede usar esa clave. Elige otra. | That key cannot be used. Choose another one. |
| lifecycle:252 | No se pudo guardar la clave principal de la bóveda. | No se pudo cambiar la clave de la bóveda. Inténtalo de nuevo. | Could not change the vault key. Try again. |
| secrets_controller:516 | Desbloquea la bóveda antes de modificarla. | Desbloquea la bóveda para hacer cambios. | Unlock the vault to make changes. |
| editor:100 | Desbloquea la bóveda antes de guardar un elemento. | Desbloquea la bóveda para guardar el elemento. | Unlock the vault to save the item. |
| generator:18 | Desbloquea la bóveda antes de generar una contraseña. | Desbloquea la bóveda para generar una contraseña. | Unlock the vault to generate a password. |

## 2. Navegación y lista

| Dónde | Antes | Después (es) | Después (en) |
|---|---|---|---|
| EntryListPane:190 | Cambiar orden por nombre | Cambiar el orden | Change sort order |
| EntryListPane:198 | La búsqueda no está disponible para esta consulta. | Ese texto no se puede buscar. Prueba con otro. | That text cannot be searched. Try another one. |
| EntryListPane:198 | Preparando la búsqueda de usuarios… | Preparando la búsqueda… | Preparing the search… |
| EntryListPane:198 | La búsqueda de usuarios está incompleta. | Puede que falten resultados. | Some results may be missing. |
| EntryListPane:409 | Carpeta vacía | No hay elementos aquí<br>_[P][UI] También sale en Favoritos y Papelera, que no son carpetas_ | No items here |
| EntryListPane:409 | No se pudo cargar la bóveda | No se pudo abrir la bóveda | The vault could not be opened |
| EntryListPane:409 | Actualizando elementos… | Cargando elementos… | Loading items… |
| EntryListPane:419 | Consultando el almacenamiento local cifrado. | **Eliminar** | — |
| EntryListPane:419 | Crea un elemento para empezar. | **Eliminar**<br>_Lo dice el botón de debajo_ | — |
| EntryListPane:419 | Prueba con otro título, carpeta o tipo. | Prueba con otro nombre, carpeta o tipo. | Try another name, folder or type. |
| EntryListPane:273 | Vinculado con %1 | Asociado a %1<br>_«Vincular» queda solo para dispositivos y navegador_ | igual |
| EntryListPane:273 | Vinculado | Asociado | igual |
| NavigationItem:207 | Arrastra para mover esta carpeta con sus hijos. Suelta en el centro para anidar, o en un borde para ordenar. | Arrastra para mover. Suelta en el centro para meterla en otra carpeta, o en el borde para ordenarla. | Drag to move. Drop in the middle to put it inside another folder, or on an edge to reorder. |
| NavigationItem:207 | Mover dentro de «%1» | Mover a «%1» | igual |
| SidebarPane:63 | Cambiar sección: %1 | Sección: %1<br>_Texto accesible; %1 es la sección actual_ | Section: %1 |
| SidebarPane:169 | Mover al nivel principal | Sacar de la carpeta | Move out of folder |
| Main:1203 | Mostrar detalle | Mostrar detalles | igual |
| Main:1069 | &Preferencias | &Configuración | igual |
| secrets_projection:254 | Pendiente de abrir | Aún sin abrir | Not opened yet |
| secrets_projection:256 | No legible en este dispositivo | Falta la clave | Key missing |

## 3. Detalle de un elemento

| Dónde | Antes | Después (es) | Después (en) |
|---|---|---|---|
| EntryDetailPane:172 | Selecciona un elemento para ver sus detalles | Elige un elemento de la lista | Choose an item from the list |
| EntryDetailPane:397 | Ningún elemento seleccionado | Elige un elemento de la lista | Choose an item from the list |
| EntryDetailPane:398 | Selecciona un elemento de la lista para ver su contenido. | **Eliminar** | — |
| EntryDetailPane:80 | Detalle | Detalles | igual |
| EntryDetailPane:242 | La bóveda está bloqueada. Desbloquéala para abrir este elemento. | Desbloquea la bóveda para ver este elemento. | Unlock the vault to see this item. |
| EntryDetailPane:250 | Descifrando el contenido del elemento… | Abriendo elemento… | Opening item… |
| EntryDetailPane:258 | Este elemento se editó en dos dispositivos a la vez. Hasta que elijas qué conservar se muestra la versión de este equipo. | Este elemento se editó en dos dispositivos. Ves la versión de este equipo hasta que elijas qué conservar. | This item was edited on two devices. You see this computer's version until you choose what to keep. |
| EntryDetailPane:276 | Este elemento está cifrado para una clave que no tienes en este dispositivo. Se guarda y se sincroniza igual, y podrás abrirlo si importas esa clave. | Este equipo no tiene la clave de este elemento. Importa la clave para abrirlo. | This computer does not have this item's key. Import the key to open it. |
| EntryDetailPane:276 | Este elemento está cifrado para una clave de este dispositivo, pero todavía no se pudo abrir. Se reintenta solo al desbloquear la clave; si sigue así, es un fallo y queda en el registro. | Este elemento aún no se pudo abrir. Se volverá a intentar al desbloquear su clave. | This item could not be opened yet. KryptoPass will try again when its key is unlocked. |
| detail:127 | Este elemento está cifrado para una clave que no está en este dispositivo. | Este equipo no tiene la clave de este elemento. Importa la clave para abrirlo. | This computer does not have this item's key. Import the key to open it. |
| detail:129 | No se pudo abrir el contenido del elemento. | No se pudo abrir el elemento. Inténtalo de nuevo. | The item could not be opened. Try again. |
| detail:119 | No se pudo mostrar el contenido del elemento. | No se pudo abrir el elemento. Inténtalo de nuevo. | The item could not be opened. Try again. |
| detail:36 | No se pudo abrir el elemento seleccionado. | No se pudo abrir el elemento. Inténtalo de nuevo. | The item could not be opened. Try again. |
| EntryDetailPane:335 | Elemento vinculado %1, en la papelera | Elemento asociado %1, en la papelera | igual |
| EntryDetailPane:335 | Abrir elemento vinculado %1 | Abrir elemento asociado %1 | igual |
| EntryDetailPane:336 | Elemento vinculado · %1 | Elemento asociado · %1 | igual |
| EntryDetailPane:355 | Elemento vinculado · %1 · En la papelera | Elemento asociado · %1 · En la papelera | igual |
| EntryDetailPane:382 | El elemento vinculado no está disponible. Puedes cambiar o quitar el vínculo al editar este elemento. | El elemento asociado no está disponible. Edita este elemento para elegir otro. | The linked item is not available. Edit this item to choose another one. |
| DetailActionBar:73 | Crear elemento vinculado | Crear elemento asociado | igual |
| DetailActionBar:78 | Crear un elemento vinculado a este | Crear un elemento asociado a este | igual |
| SecretDetail:127 | No se puede mostrar este tipo de elemento. | Esta versión de KryptoPass no puede mostrar este elemento. | This version of KryptoPass cannot show this item. |
| SecretDetail:48 | Editado en un dispositivo retirado | Editado en otro dispositivo<br>_[P] Es el caso por defecto: el código no sabe si se quitó_ | Edited on another device |
| SecretDetail:230 | Aún no hay versiones anteriores. Se guardan cuando actualizas los datos de esta credencial. | **Eliminar**<br>_Nunca se ve: su marco solo aparece si hay versiones_ | — |
| SecretDetail:184 | Consultar | Ver | igual |
| SecretDetail:259 | Consultar versión anterior del %1 | Ver la versión del %1 | View the version from %1 |
| WebsiteListCard:112 | No hay sitios web guardados. | Sin sitios web | No websites |
| WebsiteListCard:53 | Invalid link | Enlace no válido<br>_Hoy sale en inglés: falta en el catálogo_ | igual |
| LoginDetail:68, StructuredSecretDetail:42 | Código temporal que se renueva automáticamente. | **Eliminar**<br>_Ya se ve la cuenta atrás «Se renueva en…»_ | — |
| StructuredSecretDetail:67 | Emisor: %1 | Servicio: %1 | Service: %1 |
| WifiFields:102, expanded:191 | El QR de conexión está disponible para redes abiertas, WEP y WPA/WPA2. | Las redes WPA3 no tienen código QR para conectarse.<br>_[P] Solo sale con WPA3, pero no lo decía_ | WPA3 networks have no QR code to connect. |
| detail:248 | No se pudo generar el QR. El contenido puede superar la capacidad del código. | No se pudo crear el código QR. Puede que el contenido sea demasiado largo. | Could not create the QR code. The content may be too long. |
| sensitive_clipboard:83 | No se pudo copiar el contenido sensible al portapapeles. | No se pudo copiar. Inténtalo de nuevo. | Could not copy. Try again. |
| NoteDetail:24 | Esta nota no tiene contenido. | Nota vacía | Empty note |
| NoteDetail:25, NoteFields:44 | Contenido Markdown de la nota segura | Contenido de la nota | Note content |
| MarkdownView:164 | Mostrar spoiler %1 | Mostrar texto oculto %1 | Show hidden text %1 |
| MarkdownView:164 | Ocultar spoiler %1 | Ocultar texto oculto %1 | Hide hidden text %1 |
| MarkdownView:15 | Documento Markdown | Texto con formato | Formatted text |
| markdown_document:185 | No se pudo preparar el documento Markdown. | No se pudo mostrar el texto con formato. | The formatted text could not be shown. |
| markdown:79 | El documento Markdown supera el límite de 256 KiB. | El texto supera el máximo de 256 KiB. | The text is over the 256 KiB limit. |

## 4. Tipos de elemento

| Dónde | Antes | Después (es) | Después (en) |
|---|---|---|---|
| EntryTypes:27 | Secreto personalizado | Elemento personalizado | Custom Item |
| EntryTypes:41 | Autenticador TOTP | Código de verificación<br>_Mismo nombre que ya usa el detalle_ | Verification Code |
| content:410 | Vencimiento | Caducidad | igual |

## 5. Crear y editar

| Dónde | Antes | Después (es) | Después (en) |
|---|---|---|---|
| SecretEditor:56 | Falta completar: %1. | Falta: %1. | Missing: %1. |
| SecretEditor:58 | Falta completar: %1 y %2. | Faltan: %1 y %2.<br>_Si faltan más de dos, solo nombra dos_ | Missing: %1 and %2. |
| SecretEditor:60 | Elige al menos una clave válida para cifrar el elemento. | Elige quién puede abrir este elemento. | Choose who can open this item. |
| SecretEditor:529 | El tipo no se puede cambiar al editar un elemento existente. | El tipo solo se elige al crear el elemento. | The type can only be chosen when creating the item. |
| SecretEditor:529 | Cambia el tipo para elegir otro formulario antes de escribir los datos. | **Eliminar** | — |
| SecretEditor:618 | Obligatorio. Identifica el elemento en la lista. | Obligatorio | Required |
| SecretEditor:619 | Por ejemplo: correo personal | Correo personal | Personal email |
| SecretEditor:587 | Usar favicon automático | Usar icono automático | Use Automatic Icon |
| SecretEditor:602 | Elegir icono del tema… | Elegir icono… | Choose Icon… |
| EntryIconWindow:34 | Icono del tema | Elegir icono | Choose Icon |
| EntryIconWindow:154 | Aceptar | Usar icono | Use Icon |
| SecretEditor:177 | No se puede editar este tipo de elemento. | Esta versión de KryptoPass no puede editar este elemento. | This version of KryptoPass cannot edit this item. |
| SecretEditor:203 | No se puede crear el elemento vinculado. | No se pudo crear el elemento asociado. Inténtalo de nuevo. | The linked item could not be created. Try again. |
| SecretEditor:206 | Elemento vinculado de %1 | Asociado a %1 | Linked to %1 |
| SecretEditor:729, FolderEditor:353 | Descartar cambios | ¿Descartar los cambios? | Discard Changes? |
| SecretEditor:746, FolderEditor:369 | Hay cambios sin guardar. Si continúas, se descartarán. | Los cambios sin guardar se perderán. | Unsaved changes will be lost. |
| LoginFields:183 | Autenticación de dos pasos (TOTP) | Verificación en dos pasos | Two-step verification |
| LoginFields:197 | Base32 u otpauth:// (opcional) | Clave de configuración o enlace otpauth:// | Setup key or otpauth:// link |
| TotpFields:85 | Base32 u otpauth:// | Clave de configuración o enlace otpauth:// | Setup key or otpauth:// link |
| LoginFields:198 | Semilla TOTP, inicialmente oculta | Clave de configuración, oculta | Setup key, hidden |
| TotpFields:86 | Semilla o URI TOTP, inicialmente oculta | Clave de configuración, oculta | Setup key, hidden |
| TotpFields:72 | Semilla o URI TOTP | Clave de configuración | Setup key |
| LoginFields:207, TotpFields:90 | Mostrar semilla TOTP | Mostrar clave de configuración | Show Setup Key |
| LoginFields:207, TotpFields:90 | Ocultar semilla TOTP | Ocultar clave de configuración | Hide Setup Key |
| LoginFields:199 | La semilla TOTP no es válida. %1 | Revisa la clave de configuración. %1 | Check the setup key. %1 |
| LoginFields:232 | La semilla se guarda cifrada. Déjala vacía para quitar TOTP; no aparece en la vista de lectura. | Te la da el sitio web al activar la verificación. Déjala vacía para no usar códigos. | The website gives it to you when you turn on verification. Leave it empty to not use codes. |
| TotpFields:103 | Introduce la semilla Base32 completa o una URI otpauth://. También puedes leerla desde una imagen QR. | Te la da el sitio web al activar la verificación en dos pasos. | The website gives it to you when you turn on two-step verification. |
| TotpFields:56 | Importar código QR de TOTP | Elegir imagen del código QR | Choose QR Code Image |
| TotpFields:108 | Leer código QR de una imagen… | Leer imagen QR… | Read QR Image… |
| LoginFields:258 | La primera dirección se conserva como sitio principal. | La primera dirección es el sitio principal. | The first address is the main website. |
| LoginFields:249 | Revisa las direcciones web. %1 | Revisa los sitios web. %1 | Check the websites. %1 |
| LoginFields:268 | Añade contexto opcional para reconocer este elemento. | **Eliminar**<br>_Texto de ejemplo; la etiqueta «Notas» basta_ | — |
| NotesEditor:46 | Añade contexto opcional. | **Eliminar** | — |
| LoginFields:269 | Notas de la credencial | Notas | Notes |
| NoteFields:45 | Escribe el contenido que quieres guardar cifrado. | Escribe la nota | Write the note |
| MarkdownEditor:25 | Escribe el texto que quieres guardar cifrado. | Escribe aquí | Write here |
| SshKeyFields:95 | Importa un archivo de clave privada OpenSSH. Si está cifrado, escribe su frase de contraseña. | Si la clave SSH tiene contraseña, escríbela antes de elegir el archivo.<br>_[P] El orden importa: la contraseña se lee al elegir el archivo_ | If the SSH key has a passphrase, enter it before choosing the file. |
| SshKeyFields:101 | Frase de contraseña | Contraseña de la clave SSH | SSH key passphrase |
| SshKeyFields:116 | La clave seleccionada está lista para guardar. | Clave lista para guardar | Key ready to save |
| SshKeyFields:130 | Datos públicos de la clave | Clave pública | Public key |
| SshKeyFields:173 | Equipos | Servidores | Servers |
| SshKeyFields:173 | Equipo o host | Servidor | Server |
| SshKeyFields:175 | Agregar equipo | Añadir servidor | Add Server |
| editor:335 | No se pudo importar la clave SSH. Usa una clave privada OpenSSH válida y revisa su frase de contraseña. | No se pudo importar la clave SSH. Elige un archivo de clave privada OpenSSH.<br>_[P] El código no comprueba la contraseña, así que no puede ser la causa_ | The SSH key could not be imported. Choose an OpenSSH private key file. |
| editor:147 | Importa una clave SSH antes de guardar el elemento. | Elige el archivo de la clave SSH antes de guardar. | Choose the SSH key file before saving. |
| editor:281 | Selecciona un archivo local de clave privada SSH. | Elige un archivo de este equipo. | Choose a file on this computer. |
| editor:352 | Selecciona una imagen local con el QR del autenticador. | Elige un archivo de este equipo. | Choose a file on this computer. |
| editor:243 | Elige una imagen local. | Elige un archivo de este equipo. | Choose a file on this computer. |
| editor:264 | No se pudo usar esa imagen. Elige un PNG, JPEG o WebP estático de hasta 4 MB, con lados de hasta 4096 píxeles y un máximo de 4 millones de píxeles. | No se pudo usar esa imagen. Elige un PNG, JPEG o WebP sin animación, de hasta 4 MB y 2000 × 2000 píxeles.<br>_2000 × 2000 cumple los dos límites reales_ | That image cannot be used. Choose a PNG, JPEG or WebP without animation, up to 4 MB and 2000 × 2000 pixels. |
| editor:393 | No se pudo leer el autenticador. Elige una imagen PNG o JPEG de hasta 8 MB con un único QR TOTP válido. | No se pudo leer el código QR. Elige una imagen PNG o JPEG, de hasta 8 MB, con un solo código. | The QR code could not be read. Choose a PNG or JPEG image, up to 8 MB, with a single code. |
| editor:387 | No se pudo preparar la configuración TOTP. | No se pudo leer el código QR. Inténtalo de nuevo. | The QR code could not be read. Try again. |
| WifiFields:54 | Nombre de la red (SSID) | Nombre de la red | Network name |
| WifiFields:110 | La red Wi-Fi está oculta | Red oculta | Hidden network |
| CardFields:89 | Mes de vencimiento | Mes de caducidad | igual |
| CardFields:103 | Año de vencimiento | Año de caducidad | igual |
| LicenseFields:119 | Fecha de vencimiento | Fecha de caducidad | igual |
| CustomFields:138 | Añade los datos que necesites. Los campos pueden repetirse y cambiar de orden. | **Eliminar** | — |
| CustomFields:234 | Ocultar en el detalle | Ocultar el valor | Hide the value |
| CustomFields:235 | Ocultar %1 en el detalle | Ocultar el valor de %1 | Hide the value of %1 |
| CustomFields:245 | Agregar campo | Añadir campo | igual |
| StringListEditor:15 | Agregar elemento | Añadir | Add |
| PasswordGenerator:60 | Elige la longitud y las clases de caracteres. Se incluirá al menos un carácter de cada clase seleccionada. | La contraseña tendrá al menos un carácter de cada tipo elegido. | The password will have at least one character of each chosen type. |
| PasswordGenerator:113 | Caracteres que quieres excluir | Caracteres excluidos | Excluded characters |
| PasswordGenerator:119 | Por ejemplo: 0O1l | 0O1l | 0O1l |
| PasswordGenerator:125 | Generando con el generador criptográfico del sistema… | **Eliminar**<br>_El botón ya dice «Generando…»_ | — |
| PasswordGenerator:38 | No se pudo generar la contraseña. Revisa las opciones e inténtalo de nuevo. | No se pudo generar la contraseña. Elige más tipos de caracteres o excluye menos. | The password could not be generated. Choose more character types or exclude fewer. |
| generator:23 | No se pudo generar la contraseña. | No se pudo generar la contraseña. Elige más tipos de caracteres o excluye menos.<br>_Falla por las opciones: repetir igual no sirve_ | The password could not be generated. Choose more character types or exclude fewer. |

## 6. Elementos asociados

| Dónde | Antes | Después (es) | Después (en) |
|---|---|---|---|
| RelatedEntryPicker:12 | Elemento vinculado | Elemento asociado | igual |
| RelatedEntryPicker:26 | Sin vínculo | Ninguno | None |
| RelatedEntryPicker:53 | Elemento vinculado no disponible | Elemento asociado no disponible | igual |
| RelatedEntryPicker:164 | Cambiar vínculo… | Cambiar elemento… | Change Item… |
| RelatedEntryPicker:164 | Vincular elemento… | Asociar elemento… | igual |
| RelatedEntryPicker:164, EntryPickerDialog:83 | Vincular elemento | Asociar elemento | igual |
| RelatedEntryPicker:12, EntryPickerDialog:23 | Vincular | Asociar | igual |
| RelatedEntryPicker:171 | Desvincular | Quitar asociación | Remove Link |
| RelatedEntryPicker:181 | Vincula un elemento complementario. Ambos elementos mostrarán esta relación. | Los dos elementos mostrarán la asociación. | Both items will show the link. |
| EntryPickerDialog:20 | Elementos disponibles para vincular | Elementos para asociar | Items to link |
| EntryPickerDialog:21 | No hay elementos disponibles. Los que ya tienen un vínculo no aparecen aquí. | No hay elementos libres. Cada uno solo puede asociarse a otro. | No items available. Each one can only be linked to one other. |
| EntryPickerDialog:119 | Buscar elemento | Buscar | Search |
| mutation:51 | El elemento elegido ya tiene un vínculo. Elige otro o quita su vínculo primero. | Ese elemento ya está asociado a otro. Elige uno distinto. | That item is already linked to another. Choose a different one. |
| mutation:54 | El elemento vinculado ya no está disponible. Elige otro o selecciona Sin vínculo. | El elemento asociado ya no está disponible. Elige otro o quita la asociación. | The linked item is no longer available. Choose another one or remove the link. |

## 7. Quién tiene acceso

| Dónde | Antes | Después (es) | Después (en) |
|---|---|---|---|
| RecipientsChooser:146 | Elige quién puede abrir este elemento con su clave privada OpenPGP. | Elige quién puede abrir este elemento. | Choose who can open this item. |
| RecipientsChooser:155 | Buscar personas con clave OpenPGP | Buscar personas | Search people |
| RecipientsChooser:164 | Añadir o importar clave | Añadir clave | Add Key |
| RecipientsChooser:166 | Añadir o importar una clave de acceso | Añadir una clave | Add a key |
| RecipientsChooser:168 | Actualizar contactos, importar una clave o buscarla en un servidor | **Eliminar**<br>_Repite el menú que abre_ | — |
| RecipientsChooser:174 | Actualizar contactos de KDE | Actualizar contactos | Refresh Contacts |
| RecipientsChooser:211 | Consultando o actualizando KDE Contacts… | Actualizando contactos… | Updating contacts… |
| RecipientsChooser:187 | Obtener clave del servidor… | Buscar clave en un servidor… | Find Key on a Server… |
| RecipientsChooser:194 | Elegir desde contactos | Elegir de los contactos… | Choose from Contacts… |
| RecipientsChooser:49 | Elegir un contacto vinculado | Elegir contacto | Choose Contact |
| RecipientsChooser:62 | Elige un contacto ya vinculado a una de estas claves. La coincidencia se hace por huella completa, nunca por correo. | Solo aparecen los contactos asociados a una de estas claves. | Only contacts linked to one of these keys appear. |
| RecipientsChooser:228 | No hay claves que coincidan con la búsqueda. | Sin coincidencias | No matches |
| RecipientsChooser:306 | Contactos vinculados: %1 | Contactos asociados: %1 | igual |
| RecipientsChooser:321 | Editar contacto %1 vinculado a %2 | Editar contacto %1, asociado a %2 | igual |
| RecipientsChooser:327 | Vincular a contacto de KDE… | Asociar a un contacto… | Link to a Contact… |
| RecipientsChooser:330 | Añadir vínculo de contacto para la clave %1 | Asociar la clave %1 a un contacto | Link key %1 to a contact |
| RecipientsChooser:352 | %1 · sin clave válida para cifrar | %1 · Clave no disponible | %1 · Key unavailable |
| RecipientsChooser:347 | Clave de acceso original no disponible, huella %1 | Clave no disponible, huella %1 | Key unavailable, fingerprint %1 |
| RecipientsChooser:378 | Se conserva cada huella original. Desmarca las claves no disponibles o elige una clave válida antes de guardar. | Para guardar, desmarca las claves no disponibles. Quien las use no podrá abrir los cambios nuevos.<br>_[P] Hoy no dice qué pasa al quitarlas_ | To save, uncheck the unavailable keys. Anyone using them will not be able to open new changes. |
| RecipientsChooser:370 | No hay claves válidas con capacidad de cifrado. Actualiza el llavero o revisa las claves. | No hay claves que puedan abrir elementos. Añade una clave. | There are no keys that can open items. Add a key. |
| RecipientsChooser:362 | Consultando claves OpenPGP… | Cargando claves… | Loading keys… |
| editor:166 | Revisa los datos del elemento y quién tiene acceso. | No se pudo guardar. Revisa los campos y quién tiene acceso. | Could not save. Check the fields and who has access. |

## 8. Errores al guardar

| Dónde | Antes | Después (es) | Después (en) |
|---|---|---|---|
| item_issues:79 | El elemento no es válido. | No se pudo guardar. Revisa los campos. | Could not save. Check the fields. |
| mutation:56 | El elemento no es válido. Revisa sus campos. | No se pudo guardar. Revisa los campos. | Could not save. Check the fields. |
| editor:125 | El borrador del elemento no es válido. | No se pudo guardar el elemento. Inténtalo de nuevo. | The item could not be saved. Try again. |
| editor:109 | No hay un borrador abierto para guardar. | No se pudo guardar el elemento. Inténtalo de nuevo. | The item could not be saved. Try again. |
| SecretEditor:440, editor:177 | No se pudo guardar el elemento. | No se pudo guardar el elemento. Inténtalo de nuevo. | The item could not be saved. Try again. |
| editor:119 | El borrador supera el tamaño permitido. | El elemento es demasiado grande. Acorta las notas o los campos. | The item is too large. Shorten the notes or fields. |
| editor:132 | El borrador ya no corresponde al elemento abierto. | Este elemento cambió mientras lo editabas. Copia tus cambios y ábrelo de nuevo. | This item changed while you were editing it. Copy your changes and open it again. |
| mutation:58 | Este elemento cambió mientras lo editabas. Ábrelo de nuevo para no perder esos cambios. | Este elemento cambió mientras lo editabas. Copia tus cambios y ábrelo de nuevo.<br>_[P] Al reabrirlo se pierde lo que escribiste, y no lo decía_ | This item changed while you were editing it. Copy your changes and open it again. |
| editor:38 | No se pudo abrir el elemento para editarlo. | No se pudo abrir el elemento. Inténtalo de nuevo. | The item could not be opened. Try again. |
| editor:22 | No se pudo preparar el elemento para editarlo. | No se pudo abrir el elemento. Inténtalo de nuevo. | The item could not be opened. Try again. |
| secrets_controller:550 | Cambio guardado; no se pudo actualizar la lista. Vuelve a cargarla. | Cambio guardado, pero la lista no se actualizó. Recarga la bóveda. | Change saved, but the list was not updated. Reload the vault. |
| secrets_controller:481 | No se pudo actualizar el elemento. | No se pudo cambiar el elemento. Inténtalo de nuevo. | The item could not be changed. Try again. |
| secrets_controller:474, conflicts:13, organize:163 | El elemento seleccionado no es válido. | No se encontró el elemento. Recarga la bóveda. | The item was not found. Reload the vault. |
| item_issues:111 | %1 supera el máximo de %2 bytes. | %1 supera la longitud máxima. | %1 is over the maximum length. |
| item_issues:117 | %1 no contiene una dirección web válida. | %1 necesita una dirección web, como https://ejemplo.com. | %1 needs a web address, such as https://example.com. |
| item_issues:120 | %1 no contiene un correo válido. | %1 necesita un correo, como nombre@ejemplo.com. | %1 needs an email address, such as name@example.com. |
| item_issues:123 | %1 no contiene un teléfono válido. | %1 necesita un número de teléfono. | %1 needs a phone number. |
| item_issues:126 | %1 no contiene un número válido. | %1 necesita un número. | %1 needs a number. |
| item_issues:129 | %1 no contiene una fecha válida; usa AAAA-MM-DD. | %1 necesita una fecha, como 2027-03-31. | %1 needs a date, such as 2027-03-31. |
| item_issues:132 | %1 no contiene una semilla TOTP válida (Base32 u otpauth://). | %1 necesita la clave de configuración o un enlace otpauth://. | %1 needs the setup key or an otpauth:// link. |
| item_issues:135 | %1 no contiene un número de tarjeta válido. | %1 no es un número de tarjeta válido. Revisa las cifras. | %1 is not a valid card number. Check the digits. |
| item_issues:138 | %1 no tiene la cantidad de dígitos esperada. | %1 no tiene la cantidad de cifras correcta. | %1 does not have the right number of digits. |
| item_issues:141 | %1 tiene una opción que no existe. | %1 tiene una opción que no existe. Elige otra. | %1 has an option that does not exist. Choose another one. |
| item_issues:144 | %1 contiene caracteres no permitidos. | %1 tiene caracteres que no se pueden usar. | %1 has characters that cannot be used. |
| item_issues:156 | %1 no tiene un valor válido. | Revisa %1. | Check %1. |

## 9. Carpetas y mover

| Dónde | Antes | Después (es) | Después (en) |
|---|---|---|---|
| FolderEditor:252 | Dentro de: | Dentro de | igual |
| FolderEditor:260, MoveFolderDialog:44 | Carpetas principales | Sin carpeta | No folder |
| FolderPicker:74 | Seleccionar carpeta | Elegir carpeta | Choose folder |
| FolderPicker:74 | Seleccionada | Elegida | Chosen |
| FolderAppearancePicker:175 | Seleccionar color | Elegir color | Choose color |
| FolderAppearancePicker:175 | Color seleccionado | Color elegido | Chosen color |
| FolderAppearancePicker:255 | Seleccionar icono | Elegir icono | Choose icon |
| FolderAppearancePicker:255 | Icono seleccionado | Icono elegido | Chosen icon |
| MoveFolderDialog:35 | Elige la carpeta superior. También se moverán las subcarpetas y los elementos. | Se moverá con todo su contenido. | It will be moved with everything in it. |
| MoveEntryDialog:73 | Mover solo cambia la carpeta. Se conserva quién tiene acceso. | **Eliminar**<br>_Nadie espera que mover cambie el acceso (C7)_ | — |
| FolderEditor:169, organize:59 | No se pudo guardar la carpeta. | No se pudo guardar la carpeta. Inténtalo de nuevo. | The folder could not be saved. Try again. |
| DeleteFolderDialog:57, organize:256 | No se pudo eliminar la carpeta. | No se pudo eliminar la carpeta. Inténtalo de nuevo. | The folder could not be deleted. Try again. |
| organize:103 | No se pudo cambiar el orden de la carpeta. | No se pudo ordenar la carpeta. Inténtalo de nuevo. | The folder could not be reordered. Try again. |
| organize:146 | No se pudo mover la carpeta. No puede colocarse dentro de sí misma ni de sus descendientes. | No se pudo mover la carpeta. No puede ir dentro de sí misma ni de sus subcarpetas. | The folder could not be moved. It cannot go inside itself or its subfolders. |
| MoveEntryDialog:59, organize:183 | No se pudo mover el elemento. | No se pudo mover el elemento. Inténtalo de nuevo. | The item could not be moved. Try again. |
| organize:27 | El icono o el color de la carpeta no son válidos. | Elige otro icono o color. | Choose another icon or color. |
| organize:38 | La carpeta seleccionada no es válida. | No se encontró la carpeta. Recarga la bóveda. | The folder was not found. Reload the vault. |
| organize:50 | La carpeta de destino no es válida. | No se encontró la carpeta de destino. Elige otra. | The destination folder was not found. Choose another one. |

## 10. Eliminar

| Dónde | Antes | Después (es) | Después (en) |
|---|---|---|---|
| DeleteFolderDialog:104, DeleteEntryDialog:22 | Eliminar definitivamente | ¿Eliminar «%1» definitivamente?<br>_[UI] Solo como título del diálogo; el botón queda igual_ | Delete “%1” Permanently? |
| DeleteEntryDialog:70 | ¿Eliminar definitivamente «%1»? Esta acción no se puede deshacer. | También se eliminará de los dispositivos sincronizados. No podrás recuperarlo.<br>_[P] La eliminación se sincroniza y hoy no se avisa_ | It will also be deleted from synced devices. You will not be able to recover it. |
| DeleteEntryDialog:56, organize:223 | No se pudo eliminar el elemento. | No se pudo eliminar el elemento. Inténtalo de nuevo. | The item could not be deleted. Try again. |
| DeleteFolderDialog:71 | ¿Eliminar la carpeta «%1»? | ¿Eliminar la carpeta «%1»?<br>_[UI] Pasa al título del diálogo_ | Delete Folder “%1”? |
| DeleteFolderDialog:77 | La carpeta, sus subcarpetas y todos sus elementos, incluidos los de la papelera, se eliminarán definitivamente. Esta acción no se puede deshacer. | Se eliminará con todo su contenido, también en la papelera y en los dispositivos sincronizados. No podrás recuperarlo.<br>_[P] Igual que el anterior_ | It will be deleted with everything in it, also from the trash and from synced devices. You will not be able to recover it. |
| DeleteFolderDialog:77 | Sus elementos y subcarpetas pasarán a la carpeta superior. | Su contenido pasará a la carpeta superior. | Its contents will move to the parent folder. |
| DeleteFolderDialog:83 | Eliminar también los elementos y subcarpetas | Eliminar también su contenido | Also delete its contents |

## 11. Versiones y conflictos

| Dónde | Antes | Después (es) | Después (en) |
|---|---|---|---|
| VersionDialog:77 | Solo lectura. Consultar o copiar estos datos no modifica el actual. | **Eliminar**<br>_Nadie espera que ver o copiar cambie algo (C7)_ | — |
| VersionDialog:24 | Fecha no disponible | Fecha desconocida | Unknown date |
| VersionDialog:156 | Configuración de verificación guardada | Clave de configuración guardada | Setup key saved |
| VersionDialog:157 | Copiar configuración anterior | Copiar clave de configuración | Copy Setup Key |
| history:42 | No se pudo abrir esa versión del elemento. | No se pudo abrir esa versión. Inténtalo de nuevo. | That version could not be opened. Try again. |
| ConflictDialog:56 | Guardar combinación | Guardar elección | Save Choice |
| ConflictDialog:134 | (vacío) | Vacío | Empty |
| conflicts:38 | Este elemento ya no tiene conflictos. | Las diferencias ya se resolvieron. | The differences were already resolved. |
| conflicts:43 | Una de las versiones usa una clave que no está en este dispositivo. Resuélvelo desde un dispositivo que la tenga. | Este equipo no tiene la clave de una de las versiones. Elige desde un dispositivo que la tenga. | This computer does not have the key for one of the versions. Choose from a device that has it. |
| conflicts:45 | No se pudieron abrir las versiones en conflicto. | No se pudieron abrir las dos versiones. Inténtalo de nuevo. | The two versions could not be opened. Try again. |
| conflicts:146 | No se pudieron mostrar las versiones en conflicto. | No se pudieron abrir las dos versiones. Inténtalo de nuevo. | The two versions could not be opened. Try again. |
| conflicts:84 | La selección de la combinación no es válida. | Elige qué versión conservar en cada campo. | Choose which version to keep for each field. |
| conflicts:113 | No se pudo guardar la combinación. El conflicto sigue abierto. | No se pudo guardar tu elección. Las dos versiones siguen guardadas. | Your choice could not be saved. Both versions are still stored. |

## 12. Editor de texto con formato

| Dónde | Antes | Después (es) | Después (en) |
|---|---|---|---|
| MarkdownEditor:24 | Fuente Markdown | Texto de la nota | Note text |
| MarkdownEditor:137 | Insertar spoiler | Insertar texto oculto | Insert Hidden Text |
| MarkdownEditor:414 | Modo de edición | Vista del editor | Editor view |
| MarkdownEditor:432 | Editar Markdown | Editar el texto | Edit the text |
| MarkdownEditor:450 | Previsualizar Markdown | Ver con formato | View formatted |
| MarkdownEditor:441 | Previsualizar | Vista previa | igual |
| MarkdownEditor:549 | No hay contenido para previsualizar. | Nada que mostrar | Nothing to show |
