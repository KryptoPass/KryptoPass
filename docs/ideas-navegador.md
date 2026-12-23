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
