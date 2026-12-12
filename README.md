<!--
SPDX-FileCopyrightText: 2026 KryptoPass contributors
SPDX-License-Identifier: GPL-3.0-or-later
-->

<div align="center">
  <img src="docs/readme/hero.png" alt="KryptoPass Desktop: contraseñas y notas seguras, cifradas con OpenPGP" width="100%">
</div>

<p align="center">
  <a href="https://github.com/KryptoPass/KryptoPass/releases"><img src="https://img.shields.io/github/v/release/KryptoPass/KryptoPass?label=release&sort=semver" alt="Última release"></a>
  <a href="https://develop.kde.org/frameworks/kirigami/"><img src="https://img.shields.io/badge/Qt_6-Kirigami-1d99f3" alt="Qt 6 y Kirigami"></a>
  <a href="https://api.reuse.software/info/github.com/KryptoPass/KryptoPass"><img src="https://api.reuse.software/badge/github.com/KryptoPass/KryptoPass" alt="Estado REUSE"></a>
  <a href="COPYING"><img src="https://img.shields.io/badge/license-GPL--3.0--or--later-blue.svg" alt="Licencia GPL-3.0-or-later"></a>
</p>

<h3 align="center">Tu bóveda personal, cifrada con OpenPGP y sin salir de tu equipo.</h3>

<p align="center">
  KryptoPass Desktop organiza contraseñas, notas y códigos de verificación en una
  aplicación nativa de KDE. El contenido sensible se cifra antes de guardarse y las
  claves viven en tu llavero de GnuPG.
</p>

<p align="center">
  <a href="https://github.com/KryptoPass/KryptoPass/releases"><b>Descargar la última release</b></a>
  ·
  <a href="BUILD.md">Compilar desde el código</a>
</p>

---

## Un vistazo

<table>
  <tr>
    <td width="50%"><img src="docs/readme/screenshot-vault.png" alt="Ventana principal con carpetas, búsqueda y detalle"></td>
    <td width="50%"><img src="docs/readme/screenshot-first-run.png" alt="Primera ejecución de KryptoPass"></td>
  </tr>
  <tr>
    <td align="center"><sub><b>Una bóveda, tres paneles.</b> Carpetas, búsqueda y detalle sin perder el contexto.</sub></td>
    <td align="center"><sub><b>Empieza en segundos.</b> Crea una clave dedicada o restaura una copia cifrada.</sub></td>
  </tr>
</table>

## Todo lo que guardas, en su sitio

KryptoPass no es solo un listado de contraseñas. Reúne en una misma bóveda
logins, notas, códigos TOTP, claves SSH, redes Wi-Fi, tarjetas, identidades,
licencias y campos personalizados. Organiza todo en carpetas, marca favoritos,
recupera versiones anteriores y encuentra un login al instante con la búsqueda
privada en memoria.

- **Generador de contraseñas** y códigos de verificación siempre a mano.
- **Copias de seguridad cifradas** en un único archivo `.kpb`, con restauración
  y selección de destinatarios.
- **Importación desde Proton Pass**, con un flujo que conserva lo que puede y te
  avisa de lo que no.
- **Portapapeles sensible** con borrado automático.
- **Códigos TOTP** con aviso en ámbar y rojo cuando están a punto de renovarse.

## Tus claves OpenPGP, administradas aquí

La vista **Claves** es un gestor completo del llavero de GnuPG, sin tener que
abrir la terminal:

- **Claves modernas por defecto:** las claves nuevas usan Ed25519 para la
  primaria (solo certifica), con subclaves Cv25519 para cifrar y Ed25519 para
  firmar.
- **Subclaves, identidades (UID) y caducidad** desde la propia ficha: añadir,
  revocar, cambiar la fecha y copiar la clave pública SSH de una subclave.
- **Seguridad y recuperación:** copia privada, certificado de revocación y una
  zona de peligro que avisa del motivo cuando algo está bloqueado (por ejemplo,
  no se puede borrar la clave de la bóveda sin copia).
- **Servidores de claves** con un aviso propio de cada servidor antes de
  publicar (verificación por correo en keys.openpgp.org, publicación permanente
  en los que sincronizan).
- **Personas:** agrupa las claves públicas de cada contacto, verifica huellas y
  vincula la clave con su contacto de KDE.

## Seguridad que no depende de una nube

<img src="docs/readme/security.png" alt="Flujo: creas una entrada, OpenPGP la cifra y se guarda en SQLite en tu equipo" width="100%">

Tú creas la entrada, OpenPGP la cifra con tu clave de GnuPG y el resultado se
guarda en una base SQLite local. KryptoPass no necesita subir tus secretos a
ningún servidor para funcionar.

> Cada versión viaja y se guarda con su nombre y carpeta cifrados. Para poder
> listar y buscar la bóveda, este equipo mantiene un índice local con esos datos
> sin cifrar, junto con las huellas de los destinatarios.

La bóveda se bloquea al bloquear la sesión, al suspender el equipo o tras un
periodo de inactividad. El acceso del navegador y las lecturas pendientes se
invalidan al bloquear.

## Hecho para sentirse en casa en KDE Plasma

- Atajos configurables con **KXMLGUI** y el diálogo nativo de KDE.
- **KIO** para mostrar los respaldos en el gestor de archivos que uses.
- Tema, iconos y controles **Kirigami** que siguen a tu escritorio.
- Manual sin conexión con **KDocTools** y diálogo «Acerca de» nativo.
- Interfaz traducida al español con **KI18n**; los textos de origen están en
  inglés y listos para más idiomas.
- Ventanas adaptables: la composición pasa de tres paneles a uno en ventanas
  estrechas sin perder el editor ni la selección.

## Tus dispositivos, conectados con cuidado

KryptoPass Desktop incluye integración con el navegador y vinculación con la app
Android mediante **Noise XX**, **SAS** y confianza persistente. La reconexión de
dispositivos ya autorizados no vuelve a pedir el QR ni el SAS.

<img src="docs/readme/screenshot-devices.png" alt="Diálogo de dispositivos autorizados con la opción de reconectar" width="100%">

<p align="center"><sub><b>Reconectar sin repetir el ritual.</b> Los dispositivos autorizados conservan su confianza.</sub></p>

Cada dispositivo vinculado aparece con el nombre que él mismo anuncia (el de tu
equipo o el de tu teléfono), salvo que le pongas otro.

- **Sync de la bóveda** entre Desktop y Android: funciona en el uso básico;
  faltan pruebas profundas de conflictos y borrados.
- **Aprobar desde el teléfono:** KryptoPass trae su propio pinentry. Cuando
  GnuPG pide confirmar una clave o su contraseña, muestra qué programa lo pide
  (Git, SSH, un agente de IA…) y puedes responder en el teléfono.
- **Transferencia de la identidad OpenPGP** en los dos sentidos, Desktop →
  teléfono y teléfono → Desktop.

Todo esto, junto con el transporte por Internet, está en fase de laboratorio y
no se presenta como una función auditada para producción.

## Estado

> [!IMPORTANT]
> KryptoPass Desktop está en desarrollo (0.1.0). La bóveda, la importación, los
> respaldos, la gestión de claves OpenPGP y la integración de escritorio son
> utilizables. La vinculación con Android, el transporte por Internet, Sync y
> la aprobación desde el teléfono son laboratorio y no deben considerarse
> auditados para producción. La transferencia de la identidad OpenPGP entre
> dispositivos está limitada al modo debug y sigue pendiente de una revisión de
> seguridad independiente.

KryptoPass es un proyecto independiente y no forma parte oficial de KDE.

## Compilar y ejecutar

Requisitos, dependencias y detalles de empaquetado: [BUILD.md](BUILD.md).

```bash
just build       # compila el binario de desarrollo
just run         # abre la aplicación
just install     # instala en ~/.local
just verify      # puerta local: formato, Clippy, lint QML, pruebas y metadatos
```

Para distribuciones, el proyecto usa el flujo estándar de CMake/KDE:

```bash
cmake -B build -DCMAKE_INSTALL_PREFIX=/usr
cmake --build build
```

Las releases incluyen el tarball de fuentes y un árbol instalable para Arch
Linux x86_64; no son paquetes portables para otras distribuciones.

## Enlaces

- [Compilación y empaquetado](BUILD.md)
- [Releases](https://github.com/KryptoPass/KryptoPass/releases)
- [Incidencias](https://github.com/KryptoPass/KryptoPass/issues)
- [Procedencia y licencias](REUSE.toml)

## Contribuir

Las contribuciones son bienvenidas mediante incidencias y pull requests. Antes
de enviar un cambio, ejecuta `just verify` y `just clean`; las recetas están
descritas en [BUILD.md](BUILD.md). Los mensajes de commit siguen
[Conventional Commits](https://www.conventionalcommits.org/).

Las releases se publican solo al empujar una etiqueta `v<versión>` que coincida
con `Cargo.toml`. Los commits normales no generan releases.

## Licencia

KryptoPass Desktop se distribuye bajo [GPL-3.0-or-later](COPYING). Los metadatos
de AppStream usan CC0-1.0. La procedencia de cada archivo se declara en
[REUSE.toml](REUSE.toml) y se comprueba con `just licenses`.
