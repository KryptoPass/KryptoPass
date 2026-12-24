# Extensión de navegador: lluvia de ideas

Notas del 2026-12-22. Nada de esto está decidido ni implementado; el diseño está
en [`plan-navegador.md`](plan-navegador.md).

## Qué molesta y qué se pide

- El icono tapa el texto, sale sin nada guardado, no se quita con un clic y roba
  la flecha abajo al navegador ([Bitwarden][icono]).
- Muchos pasos con la bóveda bloqueada: un usuario contó 2 en 1Password 7 y 6 en
  la 8 ([foro][pasos]).
- Extensiones que recorren toda la página: congelaron webs con muchos campos
  ([1Password][lento], corregido) y rompieron bloques de código ([caso][codigo]).
- Menús dibujados en la página: 11 de 11 gestores probados eran vulnerables a
  clics robados ([estudio][clics]). Aconseja dar acceso solo al hacer clic.
- Se pide filtrar cuentas al escribir ([hilo][filtrar]), no rotar entre ellas y ver
  de qué cuenta es cada código ([hilo][totp]).

En los foros escribe sobre todo quien se queja, y el menú de Bitwarden también fue
muy pedido. No hay datos de qué prefiere la mayoría.

## Ideas

1. **Un gesto para todo el login.** Un atajo desbloquea si hace falta, rellena el
   usuario, sigue con la contraseña en la pantalla siguiente y acaba con el código.
   Otros gestores copian el código al rellenar; no se encontró ninguno que siga el
   login entero con un atajo.
2. **Un logo que se jubila.** Enseña el atajo y desaparece cuando ya se usa. Se
   quita con un clic y nunca captura flechas.
3. **Elegir escribiendo.** «tra» y el atajo rellenan `trabajo@…` si solo casa una.
4. **Permiso fijo solo para los sitios que lo necesiten**, por ejemplo un login que
   cambia de dominio a mitad.
5. **El aviso dice de qué cuenta es** cada código.

## Un modelo pequeño para entender formularios

Notas del 2026-12-24, para más adelante. Las reglas fallan con textos que nadie
previó («Create *new* account»); un modelo local puede generalizar mejor.

**Un modelo con tres respuestas**, no dos modelos: lee el formulario una vez y
contesta con opciones cerradas y una probabilidad por opción, nunca con texto.

| Pregunta | Opciones |
|---|---|
| ¿Qué es el formulario? | entrar, registro, primer paso de ambos, cambiar, recuperar, código, otro |
| ¿Qué es cada campo? | usuario, contraseña actual, contraseña nueva, código, otro |
| ¿Qué hace cada botón? | enviar, siguiente, mostrar contraseña, entrar con otro servicio, otro |

**Orden:** `autocomplete` claro, después reglas y el modelo solo si hay duda. Si
tampoco está seguro, no se rellena.

**Límites:** el modelo solo describe. No elige sitio ni cuenta, no se salta un veto
de las reglas ni la confirmación, y no recibe lo escrito en los campos. La página
controla los textos que lee, así que puede engañarlo.

### De dónde sale

- **Firefox**: un codificador compartido y una cabeza que mira el campo, el anterior
  y el siguiente. Recibe la pista de las reglas como una entrada más. Ocupa unos
  15 MB en int8, con licencia Apache-2.0 ([codificador][ff-embed],
  [cabeza][ff-head]). Está hecho para direcciones: no distingue usuario, contraseña
  ni código.
- **Los proyectos abiertos inspirados en Jev**: no se usarían ni Jev ni sus
  modelos, solo la forma de entrenar. [Verdict][verdict] (Apache-2.0) publica el
  código sobre ModernBERT, que es un BERT moderno; [Laya][laya] (Apache-2.0) usa la
  misma familia; [Jeva][jeva] es un artículo.

### Qué copiar del entrenamiento

1. **Marcadores.** El formulario entero es una sola secuencia, con una marca delante
   de cada campo y cada botón. Se lee una vez y se clasifica cada marca, así que cada
   campo ve todo el formulario y no solo sus vecinos.
2. **Probabilidades honestas.** Entropía cruzada más Brier: castiga estar muy seguro y
   equivocarse. Después se ajusta una temperatura con datos aparte.
3. **Aprender de la duda.** Un modelo grande etiqueta con porcentajes («70 % registro,
   30 % entrar») y el pequeño aprende esos porcentajes, más una parte de etiquetas
   revisadas a mano. Solo con páginas públicas.
4. **Variantes gemelas.** Verdict baraja las opciones y castiga que cambie la
   respuesta. Aquí las opciones son fijas; lo equivalente es el mismo formulario con
   otros `id`, otro idioma o una palabra intercalada.
5. **Saber abstenerse.** Laya fija el umbral según el error admitido. Aquí sería
   estricto para rellenar y más suelto para ofrecer guardar. Jeva separa «ninguna de
   estas» de «dudo entre dos».

Los resultados que publican son suyos y sobre otras tareas: no dicen cómo irá con
formularios.

### Lo que hay en `experimentos/`

- `form-autofill`: TinyBERT entrenado para 66 tipos de campo, 93,6 % de acierto en
  validación. 57 MB sin cuantizar.
- `form-autofill-experts`: ya prevé el codificador compartido con varias cabezas. La
  de credenciales está vacía: 0 ejemplos.
- `dataset`: 295 pasos (225 de entrar, 70 de registro) de 239 dominios. 242 están en
  inglés y **ninguno en español**.

### Pasos

1. **Datos**: es lo que falta. Más registros, cambios y recuperaciones, y español.
   Etiquetar formulario, campos y botones, y revisar a mano los de prueba.
2. **Separar por dominio** entrenamiento y prueba, con las webs de una misma empresa
   juntas (hay decenas de `hertz.*`). Los 295 pasos ya sirvieron para ajustar las
   reglas: no valen como prueba final.
3. **Comparar tres**: un clasificador sencillo de palabras, el codificador de Firefox
   y un BERT con marcadores. Gana el más pequeño que baste. ModernBERT solo está
   entrenado en inglés; haría falta uno multilingüe con el vocabulario recortado,
   como hizo Firefox.
4. **Medir** contra las reglas solas: aciertos, rellenos equivocados, tamaño y
   tiempo. Ajustar las probabilidades con datos aparte.
5. **Dónde corre**: probar primero el host nativo en Rust, que no carga el modelo en
   el navegador y podría compartirse con Android.

Entra solo si reduce los fallos sin añadir rellenos equivocados.

## Comprobado

- `activeTab` se concede con el atajo, el botón o el menú contextual, y dura
  mientras la pestaña siga en el mismo sitio. Al cambiar de sitio se pierde
  ([Chrome][activetab]). La idea 1 cabe ahí, salvo logins entre dominios.
- Si otra extensión ya usa el atajo, no se registra: hay que detectarlo
  ([Chrome][comandos]).
- Secrets (Mac) no toca la página hasta que se la llama, según su autor
  ([cita][codigo]).
- Apple tiene una API para que un gestor rellene. En Firefox solo consta una idea
  antigua ([1324919][firefox]); en Chromium no se encontró nada.
- El proceso real de Brave Origin es `/opt/brave-origin-bin/brave`; los dos
  `brave-origin` son scripts.
- `Ctrl+Shift+L` no se puede asignar en Brave Origin; `Alt+K` sí.
- El permiso sobrevive a los cambios de página de un login de tres pantallas y se
  pierde al ir a otro sitio (probado con el prototipo).

## Riesgo de la idea 1

Seguir en la pantalla siguiente es rellenar sin un gesto nuevo. Límites: misma
pestaña, mismo origen exacto, misma cuenta, dos minutos, una vez por campo y solo
campos visibles. Se corta al cambiar de sitio, cerrar la pestaña o bloquear.

[icono]: https://community.bitwarden.com/t/hide-annoying-icon-and-pulldown/62846
[pasos]: https://www.1password.community/1password-at-home-31/annoyed-at-number-of-interactions-required-to-autofill-17122/index2.html
[lento]: https://www.1password.community/developers-69/severe-slowdown-in-chrome-with-1password-extension-8-11-12-27-on-pages-with-many-inputs-23141
[codigo]: https://mjtsai.com/blog/2026/01/07/1password-browser-extension-code-injection/
[clics]: https://marektoth.com/blog/dom-based-extension-clickjacking/
[filtrar]: https://community.bitwarden.com/t/inline-autofill-menu-ability-to-filter-items-by-typing-searching/63417
[totp]: https://community.bitwarden.com/t/enhance-totp-inline-autofill-menu-suggestions-display-item-name-identifier-for-clarity-on-multi-match-domains/89609
[activetab]: https://developer.chrome.com/docs/extensions/develop/concepts/activeTab
[comandos]: https://developer.chrome.com/docs/extensions/reference/api/commands
[firefox]: https://bugzilla.mozilla.org/show_bug.cgi?id=1324919
[ff-embed]: https://huggingface.co/rolf-mozilla/form-autofill-embed
[ff-head]: https://huggingface.co/Mozilla/form-autofill-head
[jeva]: https://arxiv.org/abs/2610.18773
[laya]: https://github.com/NandhaKishorM/laya
[verdict]: https://github.com/Heman10x-NGU/openJev-verdict-2.0
