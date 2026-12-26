# Guía de importadores

Cómo se añade un gestor de contraseñas a KryptoPass. El modelo a imitar es
**Proton Pass**: léelo entero antes de empezar otro.

- **DEBE / NO DEBE**: obligatorio. Un importador que lo incumple no se acepta.
- **Prefiere**: regla por defecto; apartarse exige un motivo concreto.
- Cada regla tiene un código (`D2`, `I5`…) para citarla en revisiones.

Los textos siguen además la [guía de textos](guia-textos-ui.md).

## 1. La regla principal

> Quien llega de otro gestor **no sabe dónde está el botón de exportar**. Un
> importador está terminado cuando esa persona consigue el archivo sin buscar en
> otra parte, no cuando el archivo se lee.

Por eso cada importador son tres piezas, y se entregan juntas:

| Pieza | Dónde |
|---|---|
| Lector del archivo | `kryptopass-core/crates/kp-import/src/importers/<gestor>/` |
| `ExportGuide`: la frase corta de la pantalla | El mismo lector |
| Tutorial ilustrado | `doc/index.docbook`, `doc/illustrations/` |

La interfaz **no se toca**. La cuadrícula, el logo, los formatos, la frase y el
enlace salen del catálogo, en el setup y en la ventana de importar.

- **G1.** NO DEBE haber nombres de gestores, ni `if` por gestor, en QML. Si hace
  falta un dato nuevo, se añade a la API para todos.

## 2. Pasos, en orden

1. **Comprobar** en la ayuda oficial cómo se exporta y en qué formatos (§3).
2. **Capturar** las pantallas reales, solo como referencia (§6).
3. **Escribir el lector** y registrarlo en `importers/mod.rs`
   (`AVAILABLE_IMPORTERS`) y en `kp-app/src/import/mod.rs` (`importers`).
4. **Rellenar `ExportGuide`** (§4).
5. **Escribir el tutorial** (§5) y **dibujar** sus ilustraciones (§6).
6. **Traducir**: `just i18n-extract`, completar `po/es`, `just i18n-check`.
7. **Comprobar** (§8).

## 3. Datos

- **D1.** Todo lo que se diga del otro gestor DEBE salir de su ayuda oficial o de
  una pantalla real. NO DEBE escribirse de memoria.
- **D2.** Los nombres de menús, pestañas y formatos DEBEN ser los que el gestor
  muestra en español, letra por letra. Si no se pudieron ver, se dice al
  entregar.
- **D3.** Hay que averiguar qué **frena** a alguien: una app que no exporta, un
  formato que no leemos, una contraseña que se pedirá después.
- **D4.** Si el gestor ofrece un formato que no leemos, el tutorial DEBE decirlo.

## 4. El lector y su `ExportGuide`

`export_guide` es obligatorio: sin él no compila.

```rust
fn export_guide(&self) -> ExportGuide {
    ExportGuide {
        menu_path: vec![ki18n!("Settings"), ki18n!("Export")],
        format: ki18n!("PGP or ZIP"),
        note: Some(ki18n!("The mobile app cannot export.")),
        handbook_section: "import-proton",
        official_url: "https://proton.me/support/pass-export",
    }
}
```

KryptoPass arma lo demás: «En **Proton Pass**, exporta en formato **PGP o ZIP**
desde:», debajo la ruta **Ajustes** y **Exportar** con el icono del tema entre
ambos, y al final la nota.

- **L1.** `menu_path` lleva los menús en orden, uno por elemento y sin separador.
- **L2.** `format` nombra solo formatos que leemos y completa «en formato…».
- **L3.** `note` es **una** frase con lo que más frena. Si nada frena, `None`. Lo
  demás va al tutorial.
- **L11.** NO DEBE haber símbolos Unicode haciendo de icono (flechas, rayas de
  menú, marcas) en estos textos ni en el tutorial. Se usa un icono del tema o se
  dice con palabras.
- **L4.** `handbook_section` es `import-<gestor>`.
- **L5.** `website` DEBE devolver el sitio del gestor, si tiene: de ahí sale el
  logo. NO DEBE pedirse el logo hasta que se abre la página que lo muestra.
- **L6.** `detect` no descifra, no pide contraseñas y no lee del disco ni de la
  red.
- **L7.** `import` aplica `ImportLimits` antes de abrir el archivo comprimido o
  descifrar, y no guarda nada.
- **L8.** Los errores y registros NO DEBEN llevar valores del archivo ni mensajes
  del analizador. El texto en claro se borra de la memoria al terminar.
- **L9.** Lo que no se pueda traer DEBE salir como aviso (`EntryWarningKind`).
  NO DEBE perderse en silencio.
- **L10.** Se prefiere conservar un dato como nota o campo adicional antes que
  descartarlo.

## 5. El tutorial en la ayuda

Cada gestor tiene **su propia página**, dentro del capítulo «Importar desde otro
gestor». Quien usa uno no ve los pasos de los demás.

- **T1.** DEBE ser un `<sect1 id="import-<gestor>">` del capítulo `import`,
  **después** de `import-steps`. DocBook mete la primera sección en la página del
  capítulo: si fuera la primera, el enlace de la app no abriría.
- **T2.** DEBE aparecer en la lista de gestores de `import-steps`, con un enlace.
- **T3.** Orden fijo: desde dónde se puede exportar, pasos, aviso de borrar el
  archivo, enlace oficial. Nada más.
- **T4.** Un paso es **una** acción, y empieza por el verbo.
- **T5.** El primer paso DEBE decir cómo se abre el gestor.
- **T6.** El último paso DEBE devolver a KryptoPass y decir dónde quedó el archivo.
- **T7.** Si se puede elegir formato, primero va el más seguro, y cada uno dice
  qué implica.
- **T8.** DEBE terminar con el aviso de borrar el archivo exportado.
- **T9.** DEBE tener al menos una ilustración, y cada una con su texto
  alternativo (`<textobject>`), que nombra lo que señala cada número.

## 6. Las ilustraciones

Se **dibujan** en HTML y se convierten a PNG. NO DEBEN ser capturas: salen
borrosas, traen datos reales y no se pueden corregir. La captura solo sirve para
copiar textos, orden y proporciones.

### Que se sepa dónde está

- **I1.** DEBE verse la **ventana completa**: el navegador con su barra, o la
  ventana de la app. Un recorte suelto no dice dónde mirar.
- **I2.** Los menús y pestañas DEBEN salir enteros y en su orden, no solo lo que
  se pulsa.
- **I3.** Una ilustración por pantalla. Dos o tres por tutorial.

### Que se sepa qué pulsar

- **I4.** Cada control va **enmarcado** (`hit`) y con un **número y una flecha**
  que termina en él. Los que solo se comprueban llevan flecha, sin marco.
- **I5.** El número DEBE ser el del paso escrito. Siguen seguidos de una imagen a
  otra; no se empieza otra vez en 1.
- **I6.** Número y flecha NO DEBEN tapar texto ni controles. Si no hay sitio, se
  mueve el número.
- **I7.** Las flechas DEBEN hacerse con `<call-out>`. NO DEBEN dibujarse a mano,
  ni cambiar de color, tamaño o forma en una ilustración.
- **I8.** Lo que KryptoPass no lee lleva la etiqueta «KryptoPass no lo lee»
  (`tag`).

### Cómo se hacen las flechas

```html
<span class="hit">Exportar</span>
<call-out n="4" to="left"></call-out>
```

`n` es el número del paso y `to`, hacia dónde apunta: `left`, `right`, `up` o
`down`. `callout.js` dibuja lo demás, siempre igual:

| Parte | Medida | Para qué |
|---|---|---|
| Número | Círculo de 30, borde blanco de 2, texto oscuro en negrita | Se lee antes que la flecha |
| Línea | 3,5 de grosor, puntas redondas | Se ve en pequeño sin tapar |
| Punta | Triángulo relleno de 12 × 14 | Marca el punto exacto |
| Contorno | La misma flecha debajo, en blanco y más gruesa (6) | La separa de cualquier fondo |
| Marco (`hit`) | 3 de grosor, separado 3 del control | Rodea sin pisar el control |
| Color | Azul de KDE Breeze, `#3daee9` (`--mark` en `shared.css`) | El de la ayuda de KDE: se nota que es nuestro y no del gestor |

Dónde ponerlas:

1. **Horizontal si cabe**, con el número en la zona vacía de al lado.
2. Si el control tiene vecinos a los lados, como una pestaña, **desde arriba**. Si
   ocupa todo el ancho, como un botón, **desde abajo**.
3. La punta queda junto al marco, sin tocarlo ni entrar en él.
4. El número nunca va **dentro** del control: parecería parte del programa.
5. Nunca en diagonal, ni una flecha cruzando otra.

Para colocarla con precisión, `style="position:absolute;…"` dentro de un
contenedor con `position:relative`.

### Sin datos de nadie

- **I9.** La cuenta es siempre **Ana Pérez**, `ana@example.org`, con elementos
  inventados. Correos y sitios, solo de `example.org` o `example.com`.
- **I10.** NO DEBE guardarse en el repositorio la captura de referencia, ni
  recortada, ni difuminada, ni tapada.

### Formato

- **I11.** `doc/illustrations/import-<gestor>-<pantalla>.html` genera
  `doc/import-<gestor>-<pantalla>.png`. Ancho de 860, al doble de resolución, y
  `width="700"` en el manual. Sin `<informalfigure>`, que añade un recuadro gris.
- **I12.** Se parte de `_plantilla.html`. El navegador, los marcos y las flechas
  están en `shared.css` y `callout.js`; los colores del gestor, en
  `<gestor>.css`.

```sh
just handbook-illustrations /ruta/a/chromium
```

## 7. Quien importa

Esto ya funciona para todos. Un importador nuevo NO DEBE romperlo:

- **U1.** Se ve qué hay en el archivo antes de crear la clave o importar.
- **U2.** Las contraseñas no se quedan en memoria mientras se crea la clave: el
  archivo se vuelve a leer al final.
- **U3.** Si el archivo cambió o no se puede leer, no se importa solo.
- **U4.** Al terminar se pide borrar el archivo, sin afirmar si estaba cifrado.

## 8. Antes de darlo por terminado

```sh
just handbook        # manual válido, y cada importador con su tutorial
just i18n-check
```

`just handbook` revisa con `tools/check_importers.py` lo que se puede medir: la
sección existe y tiene página propia, está en la lista, enlaza a la ayuda oficial,
avisa de borrar el archivo, sus imágenes existen y tienen su HTML, los números van
seguidos y no hay correos reales. Lo demás se mira:

- [ ] Un archivo **sintético** de cada formato admitido se lee, y el cifrado también.
- [ ] Una **exportación real** entra completa. Si no se probó, se dice.
- [ ] El logo sale en la **app instalada**, no solo en una simulación.
- [ ] «Ver todos los pasos» abre su página.
- [ ] La página se ha **mirado dibujada**: tamaño, flechas y nada cortado.
- [ ] Alguien que no usa ese gestor sabría seguirla.
