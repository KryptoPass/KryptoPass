# Generador de KryptoPass

**Diseño funcional · Formato TOML propuesto `0.1.0`**

Elige una longitud o una cantidad de bits. KryptoPass combina esa preferencia
con las reglas del sitio y cuenta las contraseñas que las cumplen. Si el sitio
impide alcanzar tu objetivo, verás el motivo y la mejor alternativa disponible
antes de decidir si la usas.

**La entropía describe el conjunto de salidas válidas.** Al regenerar con
las mismas reglas, los bits se mantienen aunque cambien las escrituras
y el número de bytes de la contraseña.

| Para generar | Tipo de perfil | Valor inicial en la aplicación |
|---|---|---|
| Contraseña | `password` | 20 caracteres |
| Frase | `passphrase` | 6 palabras para una cuenta y 7 para la bóveda |
| PIN | `pin` | 6 dígitos, con ceros iniciales permitidos |

[Contraseñas](#contraseñas) · [Unicode](#alfabetos-unicode) ·
[Frases y PIN](#frases-y-pin) · [Reglas del sitio](#reglas-del-sitio) ·
[Análisis local](#análisis-local) · [Referencia TOML](#referencia-toml) ·
[Cálculo](#cálculo-de-la-entropía) · [Comparación](#comparación-de-perfiles) ·
[Alcance](#alcance-de-esta-versión) · [Anexo estadístico](#anexo-estadístico)

## Contraseñas

Este perfil genera 20 caracteres. Permite mayúsculas y minúsculas ASCII,
dígitos y signos. Ningún grupo es obligatorio.

```toml
version = "0.1.0"
type = "password"

[requirements]
length = 20
```

### Un objetivo por perfil

Escribe **una sola** de estas opciones en `[requirements]`. Los límites que
impone un sitio se reciben [por separado](#reglas-del-sitio).

| Opción | Qué obtienes |
|---|---|
| `length = 20` | Exactamente 20 caracteres |
| `length = { min = 8, max = 12 }` | La mayor longitud viable entre 8 y 12, ambos incluidos |
| `entropy = 80` | La menor longitud viable que alcance al menos 80 bits |

Con un alfabeto de diez dígitos y sin otras restricciones, 24 posiciones aportan 79,73 bits
y 25 aportan 83,05. Si eliges 80 bits, obtienes 25 dígitos. Si eliges
24 posiciones, obtienes 24 y la aplicación muestra 79,73 bits.

### Qué puede aparecer y qué es obligatorio

Un **conjunto** reúne caracteres. Una **cuota** indica cuántas posiciones
deben pertenecer a ese conjunto. En el archivo hay dos formas de elegir el
alfabeto.

- Si solo escribes el objetivo, se usan los cuatro conjuntos de fábrica.
- Si escribes cuotas, se usan los conjuntos nombrados. Para permitir uno
  sin exigirlo, escribe `{ min = 0 }`.

Por ejemplo, si solo añades `digits = { min = 2 }`, todas las posiciones
serán dígitos. Para pedir dos dígitos y conservar el resto del alfabeto,
incluye también los conjuntos opcionales. La aplicación lo hace por ti
cuando ajustas un mínimo sin desactivar las demás casillas.

```toml
version = "0.1.0"
type = "password"
name = "Cuenta con límite de 12 caracteres"

[requirements]
length = { min = 8, max = 12 }
lowercase = { min = 0 }
uppercase = { min = 0 }
digits = { min = 2, max = 6 }
symbols = 2

[rules]
max-consecutive = 2
```

Aquí caben 12 caracteres. Entre dos y seis son dígitos, exactamente dos
son signos y los demás son letras. `max-consecutive = 2` permite las
secuencias `2233`, `123` y `abc`, y prohíbe `222` y `aaa`. El límite se
refiere al mismo carácter, aunque pertenezca a varios conjuntos.

### Ejemplo completo con español y katakana

Este perfil pide 80 bits, al menos dos dígitos, un signo y un carácter
del conjunto `locales`. Una `ñ` o una `ア` cumplen por sí solas la última cuota.

```toml
version = "0.1.0"
type = "password"
name = "Personal multilingüe"

[requirements]
entropy = 80
lowercase = { min = 0 }
uppercase = { min = 0 }
digits = { min = 2 }
signos = { min = 1 }
locales = { min = 1 }

[sets]
signos = ["!#$%&*"]
locales = ["lang:es", "U+30A2", "U+30AB-U+30AD"]

[rules]
include = ["¡"]
exclude = ["&"]
avoid-confusables = true
max-consecutive = 2
```

**Paso 1. Preparar el alfabeto.** Sin restricciones de sitio, quedan 81
caracteres distintos.

| Origen | Operación | Quedan |
|---|---|---:|
| Letras ASCII | El filtro visual quita `O`, `I` y `l` | 49 |
| Dígitos | El mismo filtro quita `0` y `1` | 8 |
| `signos` | La exclusión global retira `&` | 5 |
| `locales` | 14 letras españolas adicionales y ア, カ, ガ, キ | 18 |
| `include` | Añade `¡` como opción independiente | 1 |

El signo `¡` puede aparecer, pero no satisface la cuota de `signos`. Si
quieres que cuente, añádelo a la definición de ese conjunto.

**Paso 2. Elegir la longitud.** Con 12 posiciones, incluso sin cuotas, el
máximo es 76,08 bits. A partir de 13 hay que contar las cadenas válidas.

| Longitud | Sin cuotas ni límite de repetición | Con todas las reglas | ¿Alcanza 80 bits? |
|---:|---:|---:|---|
| 13 | 82,42 bits | 79,97 bits | No |
| 14 | 88,76 bits | 86,55 bits | Sí |

**Resultado.** KryptoPass genera 14 caracteres. A 13 posiciones la cifra
redondeada a un entero parecería suficiente. El motor compara el número
exacto de salidas con `2^80` antes de redondear.

### Conjuntos superpuestos

Un carácter ocupa una sola posición, aunque satisfaga varias cuotas.

```toml
version = "0.1.0"
type = "password"

[requirements]
length = 3
letters = { min = 3 }
uppercase = { min = 2 }

[sets]
letters = ["a-z", "A-Z"]

[rules]
avoid-confusables = false
```

Las mayúsculas ya están en `letters`. El alfabeto tiene 52 caracteres.
En `ABc`, la A y la B cuentan a la vez como letras y como mayúsculas.

| Resultado | Letras | Mayúsculas | ¿Cumple? |
|---|---:|---:|---|
| `ABc` | 3 | 2 | Sí |
| `ABC` | 3 | 3 | Sí |
| `Abc` | 3 | 1 | No |

Para exigir una mayúscula **o** un dígito, define un conjunto con
`alternativa = ["set:uppercase", "set:digits"]` y pídele un mínimo de uno.
Para exigir una mayúscula **y** un dígito, asigna un mínimo de uno a cada
conjunto por separado.

## Alfabetos Unicode

Para seleccionar caracteres puedes partir de bloques, escrituras, categorías,
idiomas o rangos. Este perfil reúne dos bloques japoneses, retira posiciones
y signos concretos y permite los dígitos del 2 al 9.

```toml
version = "0.1.0"
type = "password"
name = "Kana y dígitos"

[requirements]
length = 20
kana = { min = 1 }
digits = { min = 2 }

[sets.kana]
include = ["block:Hiragana", "block:Katakana"]
exclude = ["U+3040", "U+3097-U+309F", "゠", "・", "ー", "U+30FD-U+30FF"]

[rules]
exclude = ["0", "1"]
avoid-confusables = false
max-consecutive = 2
```

El filtro local de `kana` deja 86 caracteres de hiragana y 90 de katakana.
El filtro global deja ocho dígitos. Con estos 184 caracteres y las reglas
del ejemplo, 20 posiciones aportan **148,25 bits**.

La marca de prolongación `ー` se excluye aquí por elección del perfil.
Otro conjunto podría aportarla sin que cuente para la cuota de `kana`.
Para retirarla de toda la contraseña, añádela al `exclude` de `[rules]`.

### Tres maneras de seleccionar los mismos 176 caracteres

El ejemplo anterior resta caracteres de dos bloques. Puedes sustituir
`[sets.kana]` por cualquiera de estos dos fragmentos.

**Por rangos**, cuando conoces los extremos.

```toml
[sets]
kana = ["U+3041-U+3096", "U+30A1-U+30FA"]
```

**Por categoría**, cuando quieres conservar solo una clase de caracteres.

```toml
[sets.kana]
include = ["block:Hiragana", "block:Katakana"]
keep = ["gc:Lo"]
exclude = ["ゟ", "ヿ"]
```

En [Unicode 17.0](https://www.unicode.org/Public/17.0.0/ucd/UnicodeData.txt),
`・` es puntuación (`Po`), `ー` es una letra modificadora (`Lm`) y los dos
dígrafos excluidos pertenecen a `Lo`. Quitar solo símbolos con `gc:S`
dejaría los cuatro.

### Cuándo usar una escritura en lugar de un bloque

Un bloque cubre un intervalo de códigos. Una escritura puede abarcar varios
bloques. Para seleccionar las letras de katakana dondequiera que estén,
puedes definir este conjunto y activarlo en `[requirements]`.

```toml
[sets.katakana]
include = ["script:Katakana"]
keep = ["gc:L"]
```

El selector usa la propiedad [Script de Unicode](https://www.unicode.org/reports/tr24/).
La marca `ー` está en el bloque Katakana y su escritura es `Common`. Si la
quieres junto a las letras, añádela a `include`. El selector `lang:es` tiene
otra función. Aporta las 14 letras `áéíóúüñÁÉÍÓÚÜÑ` para complementar
los conjuntos ASCII. Tanto `a` como `ñ` pertenecen a `script:Latin`.

## Frases y PIN

### Frases

```toml
version = "0.1.0"
type = "passphrase"
lang = ["es"]
words = 6
separator = "-"
capitalize = false
number = false
accents = false
```

El generador reúne las listas de palabras de [BIP39](https://github.com/bitcoin/bips/tree/master/bip-0039)
que hayas elegido, aplica las opciones de escritura
y elimina duplicados. Cada palabra se elige de forma independiente y puede
repetirse. El separador debe permitir reconocer los límites entre palabras.

Con 2048 palabras distintas, cada elección aporta 11 bits. Seis palabras
aportan 66 bits y siete aportan 77. Si quitar acentos hace coincidir dos
palabras, cuentan una sola vez. Una mayúscula fija no añade azar.

Con `number = true` se eligen una posición de palabra y un dígito del 0 al 9
para colocarlo al final de esa palabra. En una frase de seis palabras, las
60 combinaciones añaden 5,91 bits si todas producen resultados distintos.
Si las opciones impiden distinguir las salidas, el perfil se rechaza antes
de generar.

### PIN

```toml
version = "0.1.0"
type = "pin"

[requirements]
length = 6
```

El PIN conserva los ceros iniciales. Con seis dígitos hay un millón de
resultados posibles, unos 19,93 bits. Puedes añadir `[rules]` con
`max-consecutive = 2`. Se mantienen los diez dígitos y se vuelve a calcular
la entropía con la restricción.

## Reglas del sitio

El **objetivo personal** expresa lo que prefieres. La **política del sitio**
delimita lo que puedes usar. Por ejemplo, tu perfil puede pedir 80 bits y
tu banco admitir entre 8 y 16 caracteres. El objetivo sigue siendo 80 bits.
El intervalo pertenece al banco.

El objetivo del campo de la cuenta tiene prioridad sobre el personal, y
este sobre el de fábrica. La política procede de un ajuste de esa cuenta
o del catálogo local basado en [Password Manager Resources](https://github.com/apple/password-manager-resources).
La aplicación muestra el origen de cada restricción. La consulta usa el
dominio normalizado exacto y solo incluye subdominios indicados por el catálogo.

### Qué puede limitar el sitio

Estos campos pertenecen a la política del sitio. Se pueden revisar en la
cuenta y se entregan al Core separados del TOML personal.

| Campo de la política | Significado |
|---|---|
| `min-length` y `max-length` | Límites positivos e inclusivos en valores escalares Unicode. Cada extremo es opcional |
| `max-bytes` | Máximo positivo de bytes de la salida en UTF-8, después de normalizar a NFC |
| Caracteres admitidos y prohibidos | Una lista cerrada reduce el alfabeto. Una prohibición retira caracteres de todos los conjuntos |
| Cuotas | Mínimos, máximos o cantidades exactas sobre conjuntos de caracteres |
| `max-consecutive` | Máximo de apariciones seguidas del mismo carácter |

Se aplican todas las restricciones activas. Si hay dos límites de repetición
se usa el menor. Si el sitio exige un signo y tu perfil los excluye, se
ofrece cambiar el perfil para esa cuenta. El Core nunca recupera un carácter
excluido por su cuenta.

### Tres resultados posibles

Usaremos el [perfil de español y katakana](#ejemplo-completo-con-español-y-katakana)
sin cambiar sus cuotas ni su objetivo de 80 bits.

| Estado | Política del sitio | Vista previa |
|---|---|---|
| **Objetivo cumplido** | De 8 a 16 caracteres | 14 caracteres · 86,55 bits |
| **Objetivo reducido** | De 8 a 13 caracteres | 13 caracteres · 79,97 bits. El sitio admite 13 como máximo |
| **Sin solución** | Hasta 6 caracteres y al menos 2 de cada uno de 4 conjuntos disjuntos | Las cuotas exigen al menos 8 posiciones. No se genera |

En el segundo caso, la aplicación muestra el objetivo, el valor alcanzado y
la restricción que impide alcanzarlo. **Usar 13 caracteres** acepta la
alternativa para esta ocasión. La preferencia sigue en 80 bits. Un cliente
sin interfaz debe devolver el aviso y esperar una elección explícita antes
de aplicar la alternativa.

Si varias restricciones juntas causan el conflicto, se muestran las que
intervienen. Una política contradictoria y una incompatibilidad entre el
sitio y el perfil tienen orígenes distintos. Se señala cuál debe revisarse.

### Cómo se elige la longitud

| Objetivo | Si se puede cumplir | Si el sitio lo impide y hay salidas válidas |
|---|---|---|
| Longitud fija | Se usa el valor pedido | Se propone la longitud viable más cercana |
| Intervalo personal | Se usa la mayor longitud viable dentro de ambos intervalos | Se propone la longitud viable más cercana al intervalo personal |
| Entropía | Se usa la menor longitud que alcanza los bits pedidos | Se propone la longitud con más salidas válidas |

Si dos longitudes quedan a igual distancia de la preferencia, se elige la
mayor. Si empatan en entropía, se elige la menor. Un máximo de 64 mantiene
una preferencia de 20 cuando 20 es viable.

Solo se ofrece una alternativa cuando se ha comprobado que el objetivo
original queda fuera del alcance del sitio. Si el propio perfil es
contradictorio, se indica el error. Si se agota el presupuesto de cálculo,
se informa que el análisis quedó incompleto. Ninguno de esos fallos autoriza
una reducción automática.

### Por qué importa el límite en bytes

Supón un alfabeto de tres caracteres, `a` (1 byte), `ñ` (2) y `ア` (3).
El sitio acepta de 2 a 4 caracteres y hasta 4 bytes UTF-8.

| Longitud | Cadenas que caben | Total | Entropía |
|---:|---|---:|---:|
| 2 | `aa`, `añ`, `aア`, `ña`, `ññ`, `アa` | 6 | 2,58 bits |
| 3 | `aaa`, `aañ`, `aña`, `ñaa` | 4 | 2 bits |
| 4 | `aaaa` | 1 | 0 bits |

Si pides 3 bits hacen falta 8 salidas. La mejor alternativa tiene dos
caracteres. Si pides expresamente cuatro, queda una sola cadena y la
interfaz advierte que el resultado es predecible. Esta diferencia explica
por qué el Core compara recuentos al resolver un objetivo en bits.

### Qué se guarda

- **Regenerar** elige otra muestra del mismo perfil. **Usar** la copia al
  editor. Solo **Guardar la entrada** conserva los ajustes explícitos
  cifrados por cuenta y campo. Cancelar descarta los cambios.
- Una excepción al catálogo queda asociada al dominio y a la revisión de
  la regla. Si alguno cambia, se revisa antes de reutilizarla. Actualizar
  el catálogo nunca modifica secretos guardados.
- El generador independiente permite copiar sin abrir una cuenta. En una
  frase que no pueda cumplir las reglas del sitio, se ofrece cambiar de
  modo sin perder los ajustes.

## Análisis local

La vista principal muestra la decisión del generador. Los detalles describen
el resultado elegido y se calculan en el dispositivo.

```text
Contraseña       Frase       PIN

Objetivo                        80 bits
Entropía de generación          79,97 bits
Longitud                        13 caracteres

Este sitio admite hasta 13 caracteres.
Con estas reglas necesitas 14 para alcanzar 80 bits.

Ver detalles
                 Cancelar       Usar 13 caracteres
```

### Qué distingue una Ñ de una ア

La ficha describe el texto real. Estos fragmentos ilustran qué cambia al
sustituir o añadir un carácter. Los bytes se cuentan en UTF-8.

| Fragmento | Posiciones | Bytes | Cobertura | Escrituras |
|---|---:|---:|---|---|
| `aZ7!` | 4 | 4 | ASCII | Latina |
| `aÑ7!` | 4 | 5 | Fuera de ASCII, dentro de Latin-1 | Latina |
| `aア7!` | 4 | 6 | Fuera de Latin-1 | Latina y katakana |
| `aÑア7!` | 5 | 8 | Fuera de Latin-1 | Latina y katakana |

Una cadena que contiene Ñ queda fuera del conjunto de cadenas formadas
exclusivamente por ASCII. Eso se puede comprobar. La ficha evita predecir
qué repertorios probará un tercero, en qué orden o durante cuánto tiempo.

- **Cobertura.** Se comprueba si todos los valores están en ASCII
  (U+0000–U+007F), en Latin-1 (hasta U+00FF) o si alguno supera U+00FF.
  El perfil ASCII visible usa 94 caracteres. Incluir el espacio daría 95.
- **Escrituras.** Se cuentan los valores distintos de `Script`, excepto
  `Common` e `Inherited`. Los números y signos comunes no añaden escrituras.
- **Compatibilidad.** Se muestran las posiciones, los bytes UTF-8 y los
  límites conocidos. La ficha no puede garantizar que un sitio conserve
  el texto si su política está incompleta.
- **Edición manual.** Si modificas el resultado, se retira la entropía del
  generador y se actualizan los detalles observables. Un evaluador local de
  patrones como [zxcvbn](https://www.usenix.org/conference/usenixsecurity16/technical-sessions/presentation/wheeler)
  puede aportar avisos sobre palabras, fechas o repeticiones por separado.

### Permitir Unicode o exigirlo

El [perfil C](#comparación-de-perfiles) ofrece 94 caracteres ASCII y 14
letras españolas adicionales en cada una de sus 20 posiciones. ¿Qué
probabilidad hay de que el resultado contenga alguna de esas 14 letras?

| Configuración | Probabilidad de salir de ASCII | Entropía |
|---|---:|---:|
| Solo los 94 caracteres ASCII | 0 % | 131,09 bits |
| Se permiten las 14 letras adicionales | 93,78 % | 135,10 bits |
| Se exige al menos una de esas 14 letras | 100 % | 135,01 bits |

Para la segunda fila, hay `108²⁰` salidas y `94²⁰` son enteramente ASCII.
La proporción buscada es `1 − (94/108)²⁰`. La tercera fila conserva
únicamente las `108²⁰ − 94²⁰` salidas que contienen alguna letra adicional.

Esta proporción describe el perfil. La ficha de una contraseña concreta
indica si contiene esos caracteres. Si quieres exigirlos, añade
`extras = ["lang:es"]` a `[sets]` del perfil C y `extras = { min = 1 }` a
`[requirements]`. La cuota entra en el recuento desde el principio.
Los avisos de la ficha nunca descartan resultados después del sorteo.

## Referencia TOML

### Estructura del archivo

Cada archivo contiene un perfil. Escribe los campos de la raíz antes de la
primera tabla. Los valores obligatorios en el archivo pueden tener un valor
inicial en la aplicación.

| Campo | Tipo y valores admitidos | Si se omite |
|---|---|---|
| `version` | Cadena `"0.1.0"` | Obligatorio |
| `type` | `"password"`, `"passphrase"` o `"pin"` | Obligatorio |
| `name` | Cadena con al menos un carácter visible, solo para presentación | Usar el nombre del archivo |

| Tipo | Otros campos en la raíz | Tablas permitidas |
|---|---|---|
| `password` | Ninguno | `[requirements]` obligatoria, `[sets]` y `[rules]` opcionales |
| `pin` | Ninguno | `[requirements]` obligatoria y `[rules]` opcional |
| `passphrase` | Los seis campos de frase descritos abajo | Ninguna |

Escribe los enteros sin comillas y los booleanos como `true` o `false`.
Las claves distinguen mayúsculas y minúsculas. Se rechazan claves desconocidas,
duplicadas o que pertenezcan a otro tipo de perfil.

### Tabla `[requirements]`

| Campo | Forma admitida | Significado |
|---|---|---|
| `length` | Entero positivo o `{ min = 8, max = 12 }` con ambos extremos positivos e inclusivos | Longitud fija o rango para contraseña y PIN |
| `entropy` | Entero positivo en bits | Solo contraseña. Excluye `length` |
| Nombre de conjunto | `2`, `{ min = 0 }`, `{ max = 3 }` o `{ min = 1, max = 3 }` | Solo contraseña. Activa el conjunto y limita sus apariciones |

Se exige exactamente uno de los dos objetivos. El PIN siempre usa `length`.
Los límites de una cuota admiten cero. `digits = 0` prohíbe dígitos, incluso
si otro conjunto los aporta. `digits = { min = 0 }` permite cualquier cantidad.
Los intervalos requieren `min <= max`. Una tabla de cuota vacía se rechaza.
En modo entropía las cuotas personales usan solo `{ min = n }`. Las reglas
externas del sitio se resuelven [por separado](#límites-de-cálculo).

| Conjunto integrado | Caracteres |
|---|---|
| `lowercase` | `a-z` |
| `uppercase` | `A-Z` |
| `digits` | `0-9` |
| `symbols` | Los 32 signos de ASCII en `U+0021-U+002F`, `U+003A-U+0040`, `U+005B-U+0060` y `U+007B-U+007E` |

### Tabla `[sets]` y tablas `[sets.nombre]`

Los nombres empiezan por una letra ASCII minúscula y continúan con letras
minúsculas, dígitos, guion o guion bajo. Los caracteres del alfabeto pueden
ser Unicode. Se reservan `length`, `entropy` y los cuatro nombres integrados.
Las referencias distinguen mayúsculas y minúsculas.

| Forma | Qué admite |
|---|---|
| `nombre = ["a-z", "ñ"]` dentro de `[sets]` | Forma corta. Equivale a definir solo `include` |
| `[sets.nombre]` | Forma larga. Admite `include`, `keep` y `exclude` |
| `include` | Lista obligatoria de uno o más selectores. Se toma la unión |
| `keep` | Lista opcional no vacía. Se conserva lo que también pertenezca a la unión de estos selectores |
| `exclude` | Lista opcional. Se retira cualquier coincidencia |

Se aplica primero `include`, después `keep` y al final `exclude`, con independencia
del orden de las claves. Dentro de una lista basta coincidir con uno de sus
elementos. Se puede referenciar un conjunto definido más abajo. Se rechazan
las referencias circulares, incluidas las que pasan por `keep` o `exclude`.

### Selectores de caracteres

Cada elemento es una cadena TOML. Se admite la misma sintaxis en las tres
listas de un conjunto y en las listas globales de `[rules]`.

| Forma | Ejemplo | Interpretación |
|---|---|---|
| Literal | `"ñÁ!?"` | Cada carácter aporta una opción independiente |
| Literal explícito | `"text:a-z"` | Las tres opciones `a`, `-` y `z`. Evita interpretar un rango o prefijo |
| Rango literal | `"a-z"`, `"ぁ-ゖ"` | Dos valores escalares separados por un guion ASCII, extremos incluidos |
| Punto de código | `"U+00F1"`, `"U+1F600"` | Un valor Unicode hexadecimal de cuatro a seis cifras |
| Rango de códigos | `"U+30A1-U+30FA"` | Extremos inclusivos, ambos con `U+` |
| Bloque | `"block:Katakana"` | Todas las posiciones del bloque, incluidas las que aún no tienen carácter asignado |
| Escritura | `"script:Katakana"` | Valor exacto de `Script` en `Scripts.txt`, sin ampliar por `Script_Extensions` |
| Categoría | `"gc:P"`, `"gc:Lo"` | Categoría general completa o subcategoría exacta |
| Idioma | `"lang:es"` | Repertorio adicional del catálogo de contraseñas |
| Conjunto | `"set:digits"`, `"set:kana"` | Resultado de la definición, después de sus filtros locales |

Los bloques usan el nombre exacto de [Blocks.txt](https://www.unicode.org/Public/17.0.0/ucd/Blocks.txt), incluidos los espacios,
por ejemplo `"block:Basic Latin"`. Cada bloque abarca un intervalo
de códigos y puede cubrir solo parte de una escritura. Las categorías
admiten las abreviaturas de una letra `L M N P S Z C` o las subcategorías de
dos letras de la tabla de Unicode. `gc:L` reúne las letras y `gc:Lo` selecciona
una de sus subcategorías. Un selector de categoría en `include` puede añadir
caracteres de todo Unicode. Para restringirlo a un bloque se usa `keep`.

Se reconocen primero los prefijos, después los rangos y por último los
literales. Un prefijo desconocido con forma `nombre:`, un código mal formado,
un extremo descendente o un selector vacío son errores. Para escribir esas
secuencias literalmente se usa `text:`. Para el guion, la comilla doble y la
barra inversa también sirven `U+002D`, `U+0022` y `U+005C`.

### Tabla `[rules]`

| Campo | Valores | Si se omite |
|---|---|---|
| `include` | Lista de selectores adicionales, solo contraseña | Sin extras |
| `exclude` | Lista de selectores prohibidos, solo contraseña | Sin exclusiones globales |
| `avoid-confusables` | `true`, `false` o `"unicode"`, solo contraseña | `true` |
| `max-consecutive` | Entero positivo, contraseña o PIN | Sin límite |

**Filtro de caracteres parecidos**

| Valor | Efecto |
|---|---|
| `false` | Mantiene los caracteres que superaron las exclusiones explícitas |
| `true` | Revisa los grupos `0 O` y `1 I l`. Si hay dos o más miembros de un grupo, retira todos los presentes |
| `"unicode"` | Aplica el filtro anterior y compara los caracteres restantes con los datos de [UTS #39](https://www.unicode.org/reports/tr39/) |

La opción `"unicode"` retira los miembros de cada grupo de caracteres
distintos con la misma representación de comparación (*skeleton*). Por
ejemplo, si coinciden `a` latina (U+0061) y `а` cirílica (U+0430), retira
ambas. Se comparan caracteres individuales. El filtro no detecta todas las
secuencias visualmente parecidas ni todas las diferencias entre fuentes.
La representación de comparación nunca sustituye el texto de la contraseña.

`include` y `exclude` globales aceptan listas vacías. El orden de aplicación
es el siguiente.

1. Resolver los filtros locales, unir los conjuntos activos y conservar la pertenencia de cada carácter.
2. Añadir los caracteres de `[rules].include`.
3. Aplicar la lista cerrada de caracteres del sitio, si existe.
4. Retirar las exclusiones globales y aplicar el filtro de caracteres parecidos.
5. Contar las salidas válidas aplicando cuotas, repeticiones y límites en bytes.

Siempre gana la exclusión global. Una referencia a un conjunto reutiliza
sus caracteres sin activar una cuota. Un sitio puede limitar o exigir
caracteres. Si exige uno que desactivaste, se ofrece cambiar esa opción
para la cuenta.

### Campos exclusivos de `passphrase`

| Campo | Valores | Si se omite |
|---|---|---|
| `lang` | Lista no vacía de identificadores del catálogo de diccionarios, por ejemplo `["es", "pt"]` | Obligatorio en el archivo |
| `words` | Entero positivo | Obligatorio en el archivo |
| `separator` | Cadena literal no vacía que permita separar inequívocamente las palabras | `"-"` |
| `capitalize` | Booleano. Pone en mayúscula la inicial de cada palabra | `false` |
| `number` | Booleano. Añade un dígito tras una palabra elegida al azar | `false` |
| `accents` | Booleano. Conserva la ortografía original o usa la variante sin acentos del diccionario | `true` |

El catálogo de diccionarios reconoce `es`, `en`, `fr`, `it`, `pt`,
`cs`, `ja`, `ko`, `zh-Hans` y `zh-Hant`. Los identificadores del catálogo
de alfabetos se resuelven aparte. Un idioma desconocido o una transformación
no disponible se indica al importar. El separador se interpreta literalmente,
sin expandir selectores.

### Longitud y Unicode

Esta versión usa Unicode 17.0 para bloques, [escrituras](https://www.unicode.org/Public/17.0.0/ucd/Scripts.txt)
y [categorías](https://www.unicode.org/reports/tr44/#General_Category_Values).
Se normalizan los literales a [NFC](https://www.unicode.org/reports/tr15/)
antes de reunir los caracteres. La longitud se mide en valores escalares
Unicode. Una `ñ` precompuesta ocupa una posición y dos bytes UTF-8. Un
símbolo visible puede ocupar varias posiciones.

Se descartan los controles, sustitutos UTF-16 y posiciones sin asignar
procedentes de bloques, rangos y categorías. Si se solicita uno de ellos
de forma individual, se indica el error.

**La salida debe estar en NFC antes de contar sus bytes.** Unir dos textos
normalizados [puede cambiar su normalización](https://www.unicode.org/reports/tr15/#Concatenation).
Para contraseñas por caracteres, el alfabeto debe conservar NFC al concatenar
sus miembros. En frases, se normalizan las palabras tras las transformaciones
y se comprueban las uniones con el separador. Si no se puede garantizar NFC,
se señala la combinación no admitida.
Recomponer después del sorteo podría unir resultados distintos, cambiar las
cuotas y sesgar las probabilidades.

Los topes `max-length` y `max-bytes` se aplican a la vez. El Core comprueba
el resultado final antes de entregarlo. Si no coincide con lo contado,
se detiene y comunica un error. Nunca recorta, sustituye ni vuelve a
normalizar una contraseña guardada.

El tope en bytes solo se aplica si se conoce. [OWASP](https://cheatsheetseries.owasp.org/cheatsheets/Password_Storage_Cheat_Sheet.html#bcrypt)
documenta un límite habitual de 72 bytes en bcrypt. El comportamiento varía
entre implementaciones. Por ejemplo, [bcrypt en Go](https://pkg.go.dev/golang.org/x/crypto/bcrypt#GenerateFromPassword)
devuelve un error si se supera. El catálogo no presupone un límite universal.

## Cálculo de la entropía

**Conocido el perfil, ¿cuántas contraseñas distintas puede producir el
generador con la misma probabilidad?**

Para una longitud concreta, el Core cuenta las cadenas finales válidas.
Si el total es `N`, la entropía de generación es **`log₂(N)` bits**.
Cuando cada posición admite libremente los mismos `A` caracteres, basta
multiplicar la longitud por `log₂(A)`. Con cuotas o repeticiones limitadas
se necesita el recuento completo.

### Cómo se cuenta sin enumerar cada contraseña

El Core usa **programación dinámica**. Calcula cuántas formas hay de
completar un prefijo y reutiliza el resultado cuando otro prefijo deja
exactamente las mismas opciones.

1. **Agrupar.** Cada carácter pertenece a un solo grupo según las cuotas
   a las que contribuye. Con un tope de bytes, se divide además por coste
   UTF-8. En el ejemplo de `letters` y `uppercase` hay 26 letras que cuentan
   para una cuota y 26 que cuentan para ambas.
2. **Recordar lo necesario.** El estado contiene las posiciones restantes,
   los mínimos pendientes y los máximos disponibles. Solo cuando hacen
   falta se añaden los bytes restantes, el grupo del último carácter y la
   longitud de su racha. Un mínimo satisfecho permanece en cero.
3. **Contar.** Al elegir un carácter se actualizan todas sus cuotas a la vez.
   Una transición que supera un máximo, el presupuesto de bytes o la racha
   aporta cero. Al terminar, se cuenta una salida si se han satisfecho todos
   los mínimos. Para cada grupo se multiplica el número de continuaciones
   por la cantidad de caracteres que llevan al mismo estado siguiente.
   Se suman esos productos.
4. **Distinguir la repetición.** Si el grupo anterior contiene 26 caracteres,
   uno prolonga la racha y los otros 25 la reinician. Al alcanzar el límite
   solo se prohíbe repetir ese carácter. Guardar únicamente el largo de la
   racha perdería la información de qué grupo contiene la opción repetida.

Este agrupamiento requiere que los miembros del grupo sean intercambiables
para todas las reglas activas, salvo la igualdad con el último carácter.
La generación conserva el carácter concreto para distinguirlo de los demás.

### Cómo se elige una salida uniforme

Con las letras `a b c`, los dígitos `0 1`, longitud tres y al menos uno de
cada tipo, hay 54 cadenas con dos letras y 36 con dos dígitos. Las 90 deben
tener la misma probabilidad. Sortear ambos repartos al 50 % favorecería las
cadenas del grupo pequeño.

| Cambio independiente sobre el ejemplo | Cadenas válidas |
|---|---:|
| Sin cambios | 90 |
| Como máximo un dígito | 54 |
| Excluir el cero | 36 |
| `max-consecutive = 1` | 66 |

Se elige con azar seguro del sistema un índice uniforme entre 0 y `N − 1`.
Para reconstruir la cadena a partir del índice (*unranking*), se asigna a
cada carácter siguiente un intervalo del tamaño de su recuento de
continuaciones. Se toma el intervalo que contiene el índice, se descuenta
su inicio y se repite el proceso hasta completar la cadena.

Los intervalos deben ser disjuntos y cubrir todos los índices. Al final,
cada índice identifica una sola cadena y cada cadena tiene un solo índice.
Así se evita generar contraseñas completas para descartarlas después.
La distribución uniforme presupone un sorteo de enteros sin sesgo. Los
recuentos y la comparación con `2^b` usan enteros exactos.

### Límites de cálculo

Para elegir la longitud se usa el [criterio del objetivo](#cómo-se-elige-la-longitud).
Se calcula un recuento por longitud. Nunca se suman resultados de longitudes
diferentes. Con un tope de bytes, una longitud mayor puede tener menos
salidas. Antes de declarar un objetivo reducido hay que evaluar o descartar
con una cota todas las alternativas que puedan mejorarlo.

- En modo entropía, el TOML admite cuotas mínimas. Si el sitio añade cuotas
  exactas o máximas y existe un máximo de caracteres o de bytes, se examina
  el intervalo finito. Cada posición ocupa al menos un byte.
- Sin un extremo superior, el modo entropía exige al menos dos caracteres
  disponibles, o tres si `max-consecutive = 1`. Con dos caracteres y sin
  repeticiones seguidas solo se puede alternar. Nunca se supera un bit.
  Si el sitio impone cuotas máximas sin un límite de longitud o bytes, esta
  versión pide elegir una longitud para acotar el análisis.
- Las cuotas con mínimo cero y sin máximo activan conjuntos sin añadir
  contadores. La cantidad de estados también depende de los valores de las
  cuotas, los grupos, la longitud, las rachas y los bytes restantes. Un límite
  de seis conjuntos por sí solo no acota el coste de forma útil.

El Core limita el número de estados, las transiciones y el tamaño de los
enteros antes de agotar la memoria. Los presupuestos lógicos son comunes
a todas las plataformas. Hay que medir los perfiles máximos en teléfonos,
escritorio y extensiones antes de fijar cifras o prometer una latencia.

### Errores y límites

| Situación | Qué puede hacer la persona |
|---|---|
| El archivo declara `length` y `entropy` | Conservar un solo objetivo |
| El perfil personal pide 80 bits y exactamente dos signos | Elegir longitud o cambiar la cuota a un mínimo si se aceptan más signos |
| Un filtro dejó vacío un conjunto obligatorio | Revisar las exclusiones y la lista de caracteres del sitio |
| El perfil no admite ninguna salida | Revisar las cuotas o los límites incompatibles y su origen |
| Una regla del sitio no se puede representar | Revisarla antes de decidir si se ignora para esa cuenta |
| El análisis agotó el presupuesto de cálculo | Acotar el alfabeto o reducir las cuotas simultáneas |

Un archivo inválido, una regla no admitida y un cálculo incompleto impiden
emitir el dictamen de compatibilidad. La aplicación conserva los ajustes y
explica el motivo. Ninguno equivale a demostrar que no hay solución.

## Comparación de perfiles

Los tres ejemplos usan 20 posiciones sin cuotas obligatorias, sin límite
de repeticiones y con el filtro visual desactivado. Los nombres A, B y C
identifican ejemplos de diseño. No describen la frecuencia de uso real de
estos perfiles.

```toml
version = "0.1.0"
type = "password"
name = "A · Alfanumérico"

[requirements]
length = 20
alphabet = { min = 0 }

[sets]
alphabet = ["set:lowercase", "set:uppercase", "set:digits"]

[rules]
avoid-confusables = false
```

Para reproducir B y C, cambia el nombre del perfil y sustituye únicamente
la línea `alphabet` dentro de `[sets]` por la correspondiente.

| Perfil | Definición en `[sets]` |
|---|---|
| B · ASCII visible | `alphabet = ["set:lowercase", "set:uppercase", "set:digits", "set:symbols"]` |
| C · ASCII y español | `alphabet = ["set:lowercase", "set:uppercase", "set:digits", "set:symbols", "lang:es"]` |

| Perfil | Caracteres disponibles | Bits a 20 posiciones | Longitud mínima para 128 bits |
|---|---:|---:|---:|
| A · Alfanumérico | 62 | 119,08 | 22 |
| B · ASCII visible | 94 | 131,09 | 20 |
| C · ASCII y español | 108 | 135,10 | 19 |
| ASCII visible + 176 kana, sin cuotas | 270 | 161,54 | 16 |

La última fila se obtiene al añadir `"U+3041-U+3096"` y `"U+30A1-U+30FA"`
a la lista de B. El perfil de fábrica usa el filtro visual. Con las cinco exclusiones de
esta versión quedan 89 caracteres y se obtienen 129,51 bits a 20 posiciones.
Para reproducir la última columna, sustituye `length = 20` por `entropy = 128`.

### ¿Cuánto aporta la Ñ?

Con 20 posiciones libres y el filtro visual desactivado, se puede aislar el
efecto de cada cambio.

| Alfabeto o condición | Salidas | Entropía |
|---|---:|---:|
| De A a Z | `26²⁰` | 94,01 bits |
| De A a Y y además Ñ | `26²⁰` | 94,01 bits |
| De A a Z y además Ñ | `27²⁰` | 95,10 bits |
| De A a Z y además Ñ, con al menos una Ñ obligatoria | `27²⁰ − 26²⁰` | 94,18 bits |

Sustituir una letra mantiene el número de opciones. Añadir una lo aumenta.
Exigir que aparezca elimina las cadenas que no la contienen. Una vez fijado
el perfil, que la contraseña elegida incluya Ñ, ñ o ア no añade una bonificación
a los bits mostrados.

## Alcance de esta versión

Desktop, Android y las extensiones usan el mismo Core para resolver las
reglas y calcular la entropía. Con el mismo perfil, política, datos versionados
y presupuesto de cálculo, coinciden en la longitud, el recuento y los motivos
del resultado. La elección de la contraseña es aleatoria. Sus bytes y
escrituras pueden variar.

Los clientes traducen los resultados tipados del Core. El análisis devuelve
el objetivo solicitado, las reglas aplicadas y su origen, junto con la
longitud y el recuento cuando se conocen. Los diagnósticos nunca incluyen
el secreto. El análisis se realiza sin enviar el dominio ni la contraseña
a un servicio.

Los patrones por posición, el campo antiguo `min-entropy-bits` y las
expresiones lógicas arbitrarias quedan fuera de `0.1.0`. Al importar un
perfil incompatible se señala la regla y se conserva el original. Convertir
un mínimo obligatorio en una preferencia editable cambiaría su significado.

Antes de implementar quedan por fijar los límites de trabajo comunes a
los dispositivos, la distribución de los catálogos versionados, los
repertorios adicionales a `lang:es` y el tratamiento de caracteres invisibles
y secuencias Unicode que requieran varias posiciones.

## Anexo estadístico

Solo la **entropía de generación** determina si se alcanzó el objetivo en
bits. Las otras tres medidas de esta sección permiten comparar modelos.
Quedan fuera del TOML, de la interfaz y de la elección de contraseñas.

### Dos distribuciones y cuatro preguntas

`P` describe cómo el generador elige cadenas completas. `Q` representa una
hipótesis externa sobre qué cadenas son más probables. Las dos se definen
sobre el mismo universo de resultados.

| Medida | Pregunta | Unidad |
|---|---|---|
| Entropía `H(P)` | ¿Qué incertidumbre tiene la generación? | bits |
| Entropía cruzada `H(P,Q)` | ¿Qué información media atribuye Q a resultados de P? | bits |
| Divergencia `D_KL(P ‖ Q)` | ¿Cuánto aumenta esa media al usar Q en vez de P? | bits |
| Posición media según Q, o *mismatched guesswork* | ¿Qué posición media ocupan los resultados de P en el orden de probabilidad de Q? | posiciones |

La información que Q asigna a una cadena concreta `x` es `−log₂ Q(x)`.
Su promedio bajo P da la entropía cruzada. La divergencia es la diferencia
`H(P,Q) − H(P)`. Si Q excluye un resultado que P puede generar, ambas medidas
son infinitas. Eso revela una carencia del modelo externo.

### Ejemplo hipotético con los perfiles A, B y C

Supongamos que Q asigna un 60 % al perfil A, un 30 % al B y un 10 % al C.
Dentro de cada perfil, las cadenas son equiprobables. Una cadena compatible
con varios perfiles recibe la contribución de cada uno. En cada columna,
P es el perfil indicado. Los porcentajes son supuestos del ejemplo.

| Medida | A · Alfanumérico | B · ASCII visible | C · ASCII y español |
|---|---:|---:|---:|
| Entropía de generación | 119,08 bits | 131,09 bits | 135,10 bits |
| Entropía cruzada | 119,82 bits | 132,80 bits | 138,07 bits |
| Divergencia KL | 0,74 bits | 1,70 bits | 2,97 bits |
| Posición media según Q | 3,52 × 10³⁵ | 1,45 × 10³⁹ | 2,33 × 10⁴⁰ |

Aquí A está contenido en B y B en C. Para cada perfil, todas sus salidas
ocupan las primeras `N` posiciones de Q, así que la media sigue siendo
`(N + 1) / 2`. La divergencia es positiva y la posición media coincide
con la que se obtiene conociendo el perfil. **Los bits de divergencia
no son bits adicionales de seguridad.**

### Qué cambia al sustituir Z por Ñ

Volvamos a los dos alfabetos de 26 letras. Supongamos que Q asigna un
75 % al perfil de A a Z y un 25 % al de A a Y con Ñ. En este ejemplo, el
segundo perfil tiene una posición media un 59,10 % mayor. La entropía
de ambos sigue siendo 94,01 bits.

Si invertimos los porcentajes, la diferencia favorece al otro perfil.
El 59,10 % describe el efecto de esa hipótesis sobre la posición media.
No permite atribuir una ventaja fija a la Ñ ni predecir un tiempo real.

Una tabla de frecuencias de letras tampoco determina la probabilidad de
una contraseña completa. Para evaluar textos elegidos por personas, un
estimador local como [zxcvbn](https://www.usenix.org/conference/usenixsecurity16/technical-sessions/presentation/wheeler)
puede considerar palabras, fechas y repeticiones. Esa evaluación queda
separada de la garantía del generador. El modelo de posición se describe
en [Mismatched Guesswork](https://arxiv.org/abs/1907.00531).

## Referencias

- Los diseños de KryptoPass en [PASSWORD.md](https://github.com/KryptoPass/kryptopass-utils/blob/60a230c6566b41e32795d0f9bbc499a472745577/PASSWORD.md),
  [PASSWORDS.md](https://github.com/KryptoPass/kryptopass-utils/blob/60a230c6566b41e32795d0f9bbc499a472745577/docs/generator/PASSWORDS.md)
  y [PASSWORDS_PAPER.md](https://github.com/KryptoPass/kryptopass-utils/blob/60a230c6566b41e32795d0f9bbc499a472745577/docs/generator/PASSWORDS_PAPER.md)
  documentan los formatos anteriores.
- [Apple Password Manager Resources](https://github.com/apple/password-manager-resources)
  y su [guía de reglas](https://github.com/apple/password-manager-resources/blob/main/CONTRIBUTING.md#crafting-a-rule)
  describen las restricciones por dominio.
- Unicode define los [bloques](https://www.unicode.org/Public/17.0.0/ucd/Blocks.txt),
  las [categorías](https://www.unicode.org/reports/tr44/#General_Category_Values)
  y la [normalización](https://www.unicode.org/reports/tr15/).
- [BIP39](https://github.com/bitcoin/bips/tree/master/bip-0039) proporciona
  los diccionarios de referencia para las frases.
