# Contraseñas nuevas en el navegador

Aprobado y hecho el 2026-12-27, menos lo de «Queda». Crear una cuenta o cambiar una contraseña con el
mismo gesto que rellenar: `Alt+K`. La extensión lee las
reglas (`packages/password-rules`) y lleva el ciclo (`packages/password-flow`).

## Lo que ve la persona

**1. Crear cuenta.** Con `Alt+K` en el registro sale el panel de siempre, bajo el campo:

```text
┌──────────────────────────────────────────────┐
│ [K]  example.org                Cuenta nueva │
│                                              │
│   k7#RmVq2Tz!x9LwPd4s                 [Otra] │
│   Muy segura · 20 caracteres                 │
│   ana@example.org                            │
│ ──────────────────────────────────────────── │
│   Ajustar                              Alt+A │
└──────────────────────────────────────────────┘
```

Intro la usa: se escribe en los dos campos y el panel se va. El formulario lo envía la
persona. Cuando la página avanza, la cuenta queda guardada, sin otra pregunta: ya dijo
que sí al usarla. Una notificación lo confirma.

**Si el usuario está vacío**, el panel lo pide con el mismo selector de cuentas que para
entrar: buscador arriba, filas, una raya y debajo la contraseña. Lo que se escribe y no está
sale como «Nuevo». Un solo Intro escribe todo. Al cambiar la contraseña, la cuenta se elige
igual. El panel sale junto al campo donde está la persona; repetir el gesto en el usuario lo cambia. Un campo de correo solo ofrece correos;
uno de usuario, primero los nombres.

Lo que se lee de una página puede estar mal leído, así que el panel no lo afirma: dice
«Reglas detectadas» y «Puede que…». El idioma que elige la persona se usa siempre
(`ownLetters`), aunque las reglas parezcan dejar fuera sus letras. Si solo es el recordado
de otra vez, ahí se usa «Universal», y el selector lo muestra. Una lista de símbolos no dice
nada de las letras. Si el sitio rechaza la contraseña, la siguiente ya sigue lo detectado.

**2. Ajustar.** El mismo panel crece; no abre otra ventana:

```text
│   Longitud      ────────●───────          16 │
│   [Mayúsculas]  [Números]  [Símbolos]        │
│   Idioma        Español (ñ, á)             ▾ │
│   No usar       < > "                        │
│ ──────────────────────────────────────────── │
│   La página pide de 8 a 16 caracteres        │
```

- Cada cambio se ve al momento. Son los mismos controles que la ventana del generador.
- Lo que la página no admite sale desactivado, con el motivo en la última línea.
- Las reglas leídas son un límite, no una orden: se pueden quitar si se leyeron mal.

**3. La página la rechaza.** Se vuelve a leer y se corrige sola **una vez**:

```text
│   Contraseña cambiada: máximo 16 caracteres  │
```

El aviso dura unos segundos y no quita el teclado. La persona vuelve a enviar. Si falla
otra vez, o no se entiende el motivo, el panel sale en «Ajustar».

**4. Cambiar contraseña.** El panel dice de qué cuenta es. Un solo Intro escribe la actual
y la nueva. La anterior sigue en la bóveda hasta que la página acepte, y después en el historial.

Repetir `Alt+K` en una contraseña recién puesta abre «Ajustar», igual que hoy cambia de cuenta.

## Cómo se sabe que falló

La extensión mira después de escribir y después de enviar. Basta una señal:

| Señal | Ejemplo |
|---|---|
| El campo queda marcado como inválido | `aria-invalid`, o el control del propio navegador |
| Aparece una regla que antes no estaba | «Máximo 16 caracteres» |

- Muchas páginas avisan mientras se escribe: se corrige antes de que la persona envíe.
- KryptoPass comprueba si la contraseña incumple lo nuevo. Si la cumple, el fallo es de
  otra cosa, como un usuario repetido, y no se toca. Si la página vació el campo, se
  escribe la misma.
- Nunca se envía el formulario por la persona.

## API

Interfaz nueva `org.kryptopass.Vault.NewPassword`, nivel 3, solo para navegadores
reconocidos. La extensión no elige ni guarda contraseñas: pasa lo que pide la página.

| Método | Qué hace | Devuelve |
|---|---|---|
| `Propose(origin, operation, page, hints)` | Enseña el panel. `operation`: `create`, `change` o `reset` | vale y valores, por tubería |
| `Adjust(ticket, origin, reason, page, hints)` | La página la rechazó o pide algo más | valores nuevos, o ninguno si ya cumplía |

- `page` (`a{sv}`): `rules` y `excluded`, tal como salen de `password-rules`.
- `hints`: el lugar de los campos y el usuario que se ve, como en `Fill.Start`. Con el campo del
  usuario vacío, `wanted` (`email` o `name`).
- El vale va ligado al navegador, al origen y a la cuenta, y dura 10 minutos.
- `reason`: `rules` (enseña otras reglas), `refused` (marca el campo), `emptied` (lo vació)
  o `gesture` (la persona quiere otra).
- **No hay `Accepted`.** Que la página avanzó lo dice `Save.Offer`: si trae la contraseña de un
  vale vivo, se guarda sin preguntar. Así un fallo de la extensión no puede guardar otra cosa.
- `Adjust` responde sin preguntar solo la primera vez. Después abre el panel.
- `Cancel` y `Notice` siguen siendo los de `Fill`.

## Para no perder ninguna

**Se guarda antes de escribirla en la página**, en un historial local cifrado con la clave de
la persona. No se sincroniza ni cambia el formato de la bóveda. Cuando la página la acepta se
copia a la bóveda y en el historial queda como «Guardada».

| Estado | Cuándo | Se borra |
| --- | --- | --- |
| Sin guardar | No se sabe cómo acabó | Solo la persona |
| Guardada | Está en un elemento | A los 90 días o si hay más de 128 |
| Sin usar | La página la rechazó, se cambió por otra o se descartó | Igual |

- Una sin guardar sale en el panel al volver al sitio («Sin confirmar, de hoy»).
- A los 10 minutos sin saber cómo acabó, KryptoPass pregunta. Si la bóveda se bloqueó o la app
  se cerró antes, al desbloquear avisa una sola vez: «Tienes 1 contraseña sin guardar».
- Las que se usan desde la ventana del generador también entran. Al guardar un elemento con una
  de ellas pasa a «Guardada».
- Se ve en Ver → Contraseñas generadas y con «Historial» en la ventana del generador.

En disco: `vault.new-passwords/`. Añadir una solo escribe un archivo suelto; al leer, los sueltos
se juntan en `history.pgp`. Un archivo suelto se borra cuando el historial que lo contiene ya está
en disco, y uno que no se puede abrir se queda donde está.

## Seguridad

- **Una página puede pedir reglas absurdas para que salga una débil.** Si el resultado
  baja de «segura», no hay corrección automática: el panel lo avisa y pide un sí.
- **El panel nunca enseña texto de la página**, solo las reglas ya interpretadas. Si no,
  un sitio podría escribir dentro de una ventana de KryptoPass.
- La contraseña no pasa por el bus ni por el registro, y la extensión no la guarda.

## Orden

1. Core: contraseñas sin confirmar y `NewPassword`, con pruebas.
2. Desktop: el panel, con el generador compartido entre él y la ventana actual.
3. Extensión y host: crear cuenta de principio a fin.
4. Rechazo: volver a leer, corregir una vez y abrir «Ajustar».
5. Cambiar y recuperar contraseña.

## Queda

- El historial es de este equipo: no llega a los demás dispositivos.

Fuera de esto: correo y datos personales, y rellenar dentro de marcos.
