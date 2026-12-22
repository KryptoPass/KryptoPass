# Guía de textos de la interfaz

Reglas para todo texto que ve el usuario de KryptoPass Desktop: QML, C++ nativo,
Rust (incluidos los mensajes que vienen de `kryptopass-core`), notificaciones,
KRunner y diálogos de aprobación.

- **DEBE / NO DEBE**: obligatorio. Un texto que lo incumple no se acepta.
- **Prefiere**: regla por defecto; apartarse exige un motivo concreto.
- Cada regla tiene un código (`C2`, `E4`…) para citarla en revisiones.

Cómo marcar y traducir cadenas está en
[`escritorio-kde/traducciones-ki18n.md`](escritorio-kde/traducciones-ki18n.md).

## 1. La regla principal

> El texto dice **qué le pasa al usuario y qué puede hacer**. No cuenta qué hizo
> el programa por dentro.

Antes de escribir, responde en orden:

1. **¿Hace falta?** Si la pantalla ya lo muestra, no hay texto.
2. **¿Qué decide o hace el usuario aquí?** Eso va primero.
3. **¿Qué puede perder, exponer o no poder deshacer?** Eso se dice siempre.
4. **¿Queda algo?** Va a Detalles, a Avanzado, al registro o se elimina.

## 2. Para quién se escribe

La app tiene dos zonas, y cada texto pertenece a una sola.

| Zona | Dónde | Vocabulario |
|---|---|---|
| **General** | Bóveda, bloqueo, primer inicio, dispositivos, sincronización, copias de seguridad, importación, navegador, KRunner, aprobaciones, configuración | Palabras corrientes. Sin términos de criptografía, red ni sistema |
| **Experta** | Gestión de claves OpenPGP, servidores de claves, apartados Avanzado y Detalles | Términos correctos del dominio: subclave, huella, revocar, certificar |

- **Z1.** Ante la duda, un texto DEBE tratarse como zona general.
- **Z2.** La zona experta permite términos **de OpenPGP**, no términos
  **internos de KryptoPass** ni de su implementación.
- **Z3.** Si un flujo general necesita un término experto (por ejemplo, elegir
  una clave), DEBE entenderse qué hacer sin conocer su definición.
- **Z4.** La zona experta también cumple las reglas de brevedad, errores y tono.

## 3. Dónde va cada detalle

Aplica la primera fila que se cumpla.

| El detalle… | Va en… |
|---|---|
| Implica pérdida, exposición, coste o algo irreversible | Texto principal, siempre visible |
| Cambia lo que el usuario decide o hace ahora | Texto principal |
| Resuelve una duda frecuente, pero no hace falta para seguir | Ayuda contextual (`HelpButton`) |
| Le sirve a un experto o para pedir soporte | Detalles o Avanzado |
| Solo sirve para depurar | Registro |
| Confirma que algo normal salió normal | Ningún sitio |

- **D1.** NO DEBE haber más de dos niveles: lo visible y un nivel de detalle.
- **D2.** Un riesgo NO DEBE aparecer solo en una ayuda, en Detalles o en el
  registro.
- **D3.** Quitar un detalle técnico de la interfaz NO DEBE perderlo: si sirve
  para diagnosticar, DEBE quedar en el registro, sin secretos ni datos
  personales.
- **D4.** NO DEBE simplificarse un texto hasta volverlo falso. Si la versión corta
  promete más seguridad de la que hay, se usa la larga.
- **D5.** Un control que abre más información DEBE nombrar lo que contiene:
  «Detalles de la conexión», no «Más».

### Qué no aparece nunca en la zona general

| Tipo | Ejemplos |
|---|---|
| Protocolos y siglas | SAS, TURN, ICE, LAN, Noise, HKP, JSON, D-Bus |
| Piezas internas | listener, sesión autenticada, desafío, política de red, perfil de vinculación, broker, generación |
| Procesos ajenos | pinentry, gpg-agent |
| Unidades de programador | bytes en límites de texto, códigos de error, rutas internas, nombres de archivos de configuración |
| Entornos de prueba | sintético, debug, emulador, prototipo |

- **D6.** Los textos de depuración DEBEN existir solo en compilaciones de
  depuración.
- **D7.** Siglas permitidas sin explicar: QR, PDF, PNG, JPEG, USB, VPN, SSH, URL
  y los nombres de producto. Cualquier otra se sustituye por palabras.

## 4. Claridad y brevedad

- **C1.** Una frase, una idea.
- **C2.** Lo importante DEBE ir al principio: primero el resultado o la acción,
  luego la condición.
- **C3.** Voz activa y presente. «KryptoPass bloquea la bóveda», no «La bóveda
  será bloqueada». «Se» impersonal vale cuando no importa quién lo hace.
- **C4.** NO DEBE describirse lo evidente: ni párrafos que expliquen la pantalla
  ni subtítulos que repitan el título.
- **C5.** En un ajuste se describe lo que hace **activado**; lo contrario se
  deduce.
- **C6.** NO DEBEN aparecer palabras de relleno: «por favor», «simplemente»,
  «actualmente», «correctamente», «con éxito», «ten en cuenta que», «cabe
  destacar».
- **C7.** NO DEBE tranquilizarse sobre algo que el usuario no temía. «La confianza
  guardada se conserva» solo se escribe si la acción podría hacerle creer que la
  perdió.
- **C8.** Prefiere afirmar. «Elige una carpeta local», no «La ruta no es una
  carpeta local válida».
- **C9.** NO DEBEN usarse paréntesis para meter un segundo mensaje ni un
  sinónimo: «Contraseña de la clave», no «Contraseña de la clave (passphrase)».

### Límites de longitud

Se miden en español y sin contar los valores insertados. Son límites propios de
KryptoPass.

| Elemento | Máximo |
|---|---|
| Botón o acción de menú | 3 palabras; 4 si hace falta el objeto |
| Título de ventana o sección | 5 palabras |
| Etiqueta de campo o de ajuste | 5 palabras |
| Estado | 4 palabras |
| Descripción de un ajuste | 1 frase, 90 caracteres |
| Notificación pasajera | 1 frase, 80 caracteres |
| Error o aviso en línea | 2 frases, 140 caracteres |
| Ayuda contextual | 2 frases, 180 caracteres |
| Cuerpo de una confirmación | 3 frases, 200 caracteres |

- **C10.** Un texto que excede el límite DEBE recortarse o repartirse según la
  sección 3. Solo un riesgo (D2) justifica pasarse.
- **C11.** Si no cabe tras recortarlo, el problema es el diseño: se revisa el
  flujo, no se añade un párrafo.

## 5. Voz y tono

KryptoPass habla como un profesional tranquilo: directo, preciso y sin
dramatismo.

- **T1.** En español se tutea. NO DEBEN mezclarse «tú» y «usted».
- **T2.** El español base (`es`) usa palabras que se entienden igual en todos los
  países: «equipo», no «computadora» ni «ordenador». Lo propio de cada región va
  en su variante (sección 11), no se prohíbe ni se mezcla en la base.
- **T3.** NO DEBE usarse «nosotros». El sujeto es el usuario, KryptoPass o la
  cosa afectada.
- **T4.** NO DEBE culparse al usuario: nada de «incorrecto por tu parte»,
  «ilegal» o «no permitido» sin decir qué sí se puede hacer.
- **T5.** NO DEBE haber signos de exclamación, emojis, bromas ni «¡ups!». Los
  emojis de la comparación al vincular son datos, no texto.
- **T6.** NO DEBE usarse miedo ni promesas absolutas: «100 % seguro»,
  «imposible de descifrar», «grado militar».
- **T7.** «Tu» solo si distingue algo tuyo de algo ajeno. «Bóveda», no «Tu
  bóveda», salvo que se compare con otra.

## 6. Reglas por componente

### Botones y acciones

- **B1.** DEBEN empezar por un verbo en infinitivo que diga el resultado:
  «Exportar copia», «Vincular dispositivo».
- **B2.** NO DEBEN usarse «Sí», «No», «Aceptar» ni «OK» cuando existe un verbo
  concreto. «Aceptar» solo vale para aceptar una oferta de otra parte.
- **B3.** Llevan «…» solo si falta otra decisión o dato antes de actuar.
- **B4.** El botón, el título del diálogo que abre y su confirmación DEBEN usar el
  mismo verbo: «Eliminar carpeta…» → «¿Eliminar la carpeta?» → «Eliminar».
- **B5.** «Cancelar» abandona sin cambios. «Cerrar» cierra algo que ya terminó o
  que sigue en segundo plano. NO DEBEN intercambiarse.
- **B6.** Un botón de solo icono DEBE tener texto accesible y ayuda emergente.
- **B7.** Un control desactivado DEBE tener el motivo visible o a la vista cerca,
  si no es evidente.

### Títulos

- **H1.** Nombran el contenido o la tarea, sin punto final.
- **H2.** Una confirmación se titula con una pregunta concreta: «¿Olvidar
  «Pixel 8»?», nunca «¿Estás seguro?» ni «Atención».

### Campos y ajustes

- **F1.** La etiqueta es un sustantivo y siempre está visible. El texto de ejemplo
  NO DEBE sustituirla.
- **F2.** El formato esperado se muestra como ejemplo: `nombre@ejemplo.com`.
- **F3.** Los interruptores y casillas describen el estado activado: «Bloquear al
  suspender». NO DEBEN redactarse en negativo.
- **F4.** Una descripción solo existe si la etiqueta no basta, y NO DEBE
  repetirla.

### Estados y progreso

- **S1.** Un estado es una palabra o un sintagma, sin punto: «Conectado», «Sin
  conexión».
- **S2.** El progreso usa gerundio y «…»: «Importando claves…».
- **S3.** El progreso nombra la tarea del usuario, no el paso interno:
  «Comprobando la clave…», no «Comprobando el desafío».
- **S4.** Si hay que hacer algo en otro aparato, el estado DEBE decirlo: «Acepta
  la solicitud en el teléfono».

### Éxito

- **X1.** Si el resultado ya se ve en pantalla, NO DEBE haber mensaje.
- **X2.** Si no se ve, se confirma con el objeto y el participio: «Copia
  guardada», «Contraseña copiada».

### Estados vacíos

- **V1.** Título con lo que falta, y un botón con el siguiente paso. Se añade una
  frase solo si no se entiende para qué sirve.
- **V2.** Una búsqueda sin resultados DEBE distinguirse de una lista vacía.

### Ayuda contextual

- **A1.** Responde a una sola pregunta: «¿qué es?» o «¿qué cambia si lo uso?».
- **A2.** NO DEBE contener instrucciones imprescindibles ni riesgos.

### Notificaciones

- **N1.** Solo interrumpen si el usuario debe actuar o si pidió ser avisado.
- **N2.** NO DEBEN mostrar contraseñas, códigos ni contenido de notas.
- **N3.** NO DEBE haber avisos permanentes sobre algo que el usuario ya decidió.

## 7. Errores

Estructura obligatoria:

> **Qué no se pudo hacer** + **causa, si se conoce y ayuda** + **qué hacer ahora**

- **E1.** DEBE nombrarse la tarea del usuario: «No se pudo guardar la copia», no
  «Error de escritura».
- **E2.** DEBE haber una salida: una acción, un botón o un ajuste concreto. Si no
  existe ninguna, se dice en qué estado queda todo.
- **E3.** La causa solo se afirma si el código la conoce. Si hay varias posibles,
  se dice «puede que» y se nombran dos como máximo.
- **E4.** «Inténtalo de nuevo» solo se usa si repetir puede funcionar sin cambiar
  nada.
- **E5.** Se dice que los datos están a salvo solo si había riesgo real de
  perderlos, y solo si está comprobado en el código.
- **E6.** NO DEBE aparecer el texto crudo de GnuPG, SQLite, Rust o Qt en el
  mensaje principal. Va en Detalles si ayuda, y en el registro.
- **E7.** NO DEBE remitirse al registro como única solución en la zona general.
- **E8.** Prefiere evitar el error: impedir la opción o avisar en el campo antes
  de confirmar.
- **E9.** El error se muestra junto a lo que lo causó. Un diálogo solo se usa si
  bloquea la tarea.
- **E10.** Un fallo de seguridad NO DEBE disfrazarse de fallo común: si los emojis
  no coinciden, el texto dice que no se debe continuar.

| Situación | Texto |
|---|---|
| Causa conocida y corregible | No se pudo guardar la copia. Elige una carpeta en la que puedas escribir. |
| Causa desconocida, repetible | No se pudo conectar con el teléfono. Inténtalo de nuevo. |
| Sin nada que hacer | No se pudo importar el archivo. La bóveda no ha cambiado. |
| Dato mal escrito | Escribe solo el nombre del servidor, como signal.kryptopass.org |

## 8. Seguridad, riesgos y acciones destructivas

- **R1.** DEBE decirse el efecto concreto para la persona, no la operación
  técnica: «No podrás abrir los elementos cifrados con ella».
- **R2.** Una confirmación destructiva DEBE contener: el objeto por su nombre, qué
  se pierde y si se puede deshacer.
- **R3.** Lo que **no** se borra se menciona solo si es fácil creer que también se
  borra.
- **R4.** «Esta acción no se puede deshacer» solo se usa si es cierto.
- **R5.** Si algo sale del equipo, DEBE decirse qué se envía, a quién y si se puede
  retirar.
- **R6.** Una solicitud de permiso DEBE decir quién pide, qué pide y cuánto dura.
- **R7.** Las limitaciones conocidas DEBEN decirse. NO DEBE llamarse «verificado»,
  «seguro» o «protegido» a algo que el código no haya comprobado.
- **R8.** Al comparar emojis o huellas DEBE decirse cuándo confirmar **y** qué
  hacer si no coinciden.
- **R9.** La opción segura es la destacada; la peligrosa usa un verbo explícito.
- **R10.** Cuando se pide un secreto DEBE quedar claro de qué es la contraseña: de
  la clave, del archivo o de la clave SSH.

## 9. Glosario obligatorio

Un concepto, un nombre. NO DEBEN usarse sinónimos para variar.
Los términos en español son los de la base; las diferencias por región están en la
sección 11.

### Zona general

| Usa (es) | Usa (en) | No uses | Nota |
|---|---|---|---|
| bóveda | vault | almacén, base de datos | |
| elemento | item | entrada, registro, secreto | |
| papelera | trash | | |
| dispositivo | device | peer, par | Cualquier aparato vinculado |
| este equipo | this computer | este Desktop, esta computadora, este dispositivo | El aparato donde corre Desktop |
| teléfono | phone | Android, móvil | «Android» solo para el sistema o el nombre de la app |
| vincular, desvincular | pair, unpair | emparejar, enlazar | Entre dispositivos y con el navegador |
| asociar | link | vincular | Un contacto con una clave, o dos elementos |
| conectar, desconectar | connect, disconnect | abrir o cerrar la sesión, el enlace | No afecta a la vinculación |
| olvidar | forget | borrar la confianza | Hasta que llegue «Quitar dispositivo» |
| red local | local network | LAN | |
| contraseña de la clave | key passphrase | frase de contraseña, passphrase | «Contraseña» a secas si solo hay una posible |
| copia de seguridad | backup | respaldo | De la bóveda |
| respaldo de la clave | key backup | copia de seguridad | De una clave privada |
| configuración | settings | ajustes, preferencias | |
| en línea | online | online (en español) | |
| caducar, caducidad | expire, expiry | vencer, expirar | |

### Zona experta

| Usa (es) | Usa (en) | No uses |
|---|---|---|
| clave pública, clave privada | public key, private key | material privado, material secreto, parte privada |
| clave principal | primary key | clave primaria, clave maestra |
| subclave | subkey | clave secundaria |
| huella | fingerprint | fingerprint (en español), hash |
| UID | user ID | identidad |
| llavero | keyring | keybox |
| certificar | certify | firmar (una identidad) |
| revocar | revoke | anular, invalidar |
| clave OpenPGP | OpenPGP key | clave GPG, clave PGP |
| GnuPG | GnuPG | GPG, gpg |

- **G1.** «Huella» es la de la clave. Para el sensor del teléfono DEBE decirse
  «huella dactilar».
- **G2.** «GnuPG» solo aparece si el usuario verá su ventana, si la acción cambia
  su llavero o si el ajuste es suyo. En lo demás, el sujeto es KryptoPass.
- **G3.** «Identidad» es la persona con sus claves. El nombre y correo dentro de
  una clave es un «UID», solo en la zona experta. Al vincular NO DEBE hablarse de
  identidades: se dice «este equipo», «el teléfono» o «el dispositivo».
- **G4.** Un término nuevo se añade a esta tabla antes de usarse.

### Verbos

| Verbo | Significa | Inglés |
|---|---|---|
| **Añadir** (no «agregar») | Sumar algo a una lista o elemento | Add |
| **Crear** | Hacer algo que no existía | Create |
| **Quitar** | Sacar de una lista o relación; el objeto sigue existiendo | Remove |
| **Eliminar** (no «borrar») | Destruir los datos | Delete |
| **Limpiar** | Vaciar un campo, un filtro o el portapapeles | Clear |
| **Elegir** (no «seleccionar») | Escoger una opción | Choose |
| **Pulsar** (no «hacer clic», «tocar») | Accionar un botón | Select |
| **Permitir / Rechazar** | Responder a un permiso | Allow / Deny |

## 10. Formato

- **P1.** En español, mayúscula solo en la primera palabra y en nombres propios.
- **P2.** En inglés, según las guías de KDE: *Title Case* en botones, menús y
  títulos; *Sentence case* en casillas, etiquetas, ayudas, estados y frases.
- **P3.** Las frases completas terminan en punto. Botones, títulos, etiquetas y
  estados, no.
- **P4.** Los nombres puestos por el usuario van entre «comillas angulares» en
  español y “comillas curvas” en inglés.
- **P5.** Se usa «…» (U+2026), nunca tres puntos.
- **P6.** NO DEBEN escribirse plurales con paréntesis: «clave(s)». Se usa
  `i18np`/`i18ncp`.
- **P7.** Fechas, números y tamaños según la configuración regional. NO DEBEN
  mostrarse bytes sin convertir. Una caducidad lleva fecha exacta.
- **P8.** Una ruta de menús se evita: se ofrece un botón que lleve allí. Si no se
  puede, se escribe «Configuración > Dispositivos».

## 11. Inglés y español

- **I1.** El texto fuente es el inglés. Un cambio DEBE hacerse en la fuente y en
  `po/es/`, en el mismo commit.
- **I2.** El español NO es una traducción literal: cumple esta guía por sí mismo.
  Ambos dicen lo mismo, con los mismos riesgos.
- **I3.** NO DEBEN componerse frases uniendo trozos. Cada frase es una cadena con
  marcadores `%1`.
- **I4.** Toda cadena DEBE llevar contexto (`i18nc`) con su función, y una
  aclaración si es ambigua: `"@info key status"`.
- **I5.** Dos situaciones iguales DEBEN reutilizar el mismo texto exacto.

### Variantes regionales

Una buena traducción suena natural donde se lee. El glosario fija los términos de
la base; una variante puede cambiar los de esta tabla.

| Base (`es`) | España | Latinoamérica |
|---|---|---|
| equipo | ordenador | computadora |
| teléfono | móvil | celular |
| configuración | ajustes | configuración |
| añadir | añadir | agregar |
| pulsar | pulsar | presionar |
| caducar | caducar | vencer |

- **I6.** Una variante solo contiene los textos que cambian; el resto sale de la
  base.
- **I7.** NO DEBEN mezclarse palabras de dos regiones en una misma variante.
- **I8.** Una variante cambia vocabulario y trato, nunca el significado, los
  riesgos ni los términos de OpenPGP.
- **I9.** El voseo solo se usa en una variante de país, completa y revisada por
  alguien de allí.
- **I10.** Un país se separa de «Latinoamérica» solo si la palabra común suena
  ajena o significa otra cosa allí. Se añade a la tabla con el motivo.
- **I11.** La primera variante será la de Venezuela y Colombia: vocabulario
  natural de ambos países, con tuteo y registro profesional. Sin jerga, chistes
  ni guiños locales.

## 12. Antes y después

Textos reales del catálogo. Los nuevos son propuestas: se comprueba el
comportamiento en el código antes de aplicarlos.

| Antes | Después | Reglas |
|---|---|---|
| Listener LAN listo. Abre KryptoPass en Android y pulsa Reconectar para este Desktop. | Abre KryptoPass en el teléfono y pulsa Reconectar. | D3, C2 |
| Dispositivo olvidado en este equipo. Para volver a vincularlo, compara un SAS nuevo. | Dispositivo olvidado. Para usarlo de nuevo, vuelve a vincularlo. | C1, glosario |
| La política de red cambió. Se está cerrando la operación y no se reutilizará su ruta anterior. | Conexión cerrada porque cambió la configuración de red. | C2, D3 |
| Clave importada. Comprobando que descifra el desafío; GnuPG puede pedir su contraseña… | Comprobando la clave… GnuPG puede pedir su contraseña. | S3 |
| Clave pública y material privado eliminados para %1. | Clave «%1» eliminada | X2, glosario |
| Cambiar contraseña (passphrase) | Cambiar contraseña | C9 |
| La identidad debe tener entre 1 y 255 bytes y no contener controles. | Escribe un nombre más corto y sin caracteres especiales. | C8, E2 |
| Se añadieron %1 subclave(s). | Se añadió %1 subclave / Se añadieron %1 subclaves | P6 |
| Compara los siete emojis con Android y confirma en ambas pantallas. | Compara los siete emojis en ambas pantallas. Si alguno no coincide, cancela. | R8 |

**Caso completo: eliminar una clave privada.**

Antes (230 caracteres): «Se eliminará la parte privada de la clave %1 y se
conservará la parte pública. Sin respaldo no podrás volver a usar esta clave para
descifrar o firmar. El borrado local no revoca la clave y una copia de respaldo
puede restaurarla.»

Después:

- Título: **¿Eliminar la clave privada de «%1»?**
- Cuerpo: Sin un respaldo, no podrás volver a descifrar ni firmar con ella.
- Botones: **Eliminar clave privada** · Cancelar
- A la ayuda contextual: eliminarla no revoca la clave.

## 13. Lista de revisión

Un texto se acepta si todas las respuestas son «sí»:

1. ¿La pantalla se entendería peor sin él?
2. ¿Empieza por lo que importa al usuario?
3. ¿Lo entiende alguien que no sabe qué es OpenPGP, si es zona general?
4. ¿Usa los nombres y verbos exactos del glosario?
5. ¿Cabe en el límite de su componente?
6. Si es un error, ¿dice qué hacer?
7. Si es un riesgo, ¿dice qué se pierde y está a la vista?
8. ¿Es cierto según el código, en todos los casos en que aparece?
9. ¿Lo técnico que se quitó sigue en Detalles o en el registro, si servía?
10. ¿Están cambiados el inglés y el español?

Prueba final: léelo en voz alta. Si no se lo dirías así a una persona sentada
delante de la pantalla, reescríbelo.

## 14. Excepciones

Una excepción a un **DEBE** se anota aquí con el texto, la regla y el motivo.

| Texto | Regla | Motivo |
|---|---|---|
| CVV, PIN, WEP, WPA | D7 | Así aparecen en la tarjeta y en el router |

## Fuentes

- [KDE HIG: Text and labels](https://develop.kde.org/hig/text_and_labels/)
- [Apple HIG: Writing](https://developer.apple.com/design/human-interface-guidelines/writing)
- [GNOME HIG: Writing style](https://developer.gnome.org/hig/guidelines/writing-style.html)
- [Microsoft: Writing style](https://learn.microsoft.com/en-us/windows/apps/design/style/writing-style)
- [1Password Style Guide](https://support.1password.com/style-guide/)
- [37signals: Copywriting is interface design](https://basecamp.com/gettingreal/09.7-copywriting-is-interface-design)
- [NN/g: Progressive disclosure](https://www.nngroup.com/articles/progressive-disclosure/)
  y [Error-message guidelines](https://www.nngroup.com/articles/error-message-guidelines/)
- [Joel Spolsky: Designing for people who have better things to do](https://www.joelonsoftware.com/2000/04/26/designing-for-people-who-have-better-things-to-do-with-their-lives/)
- [Signal: Safety number updates](https://signal.org/blog/safety-number-updates/)
- [Firefox UX: Designing better security warnings](https://blog.mozilla.org/ux/2019/03/designing-better-security-warnings/)
