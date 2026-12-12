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

<h3 align="center">Gestor de contraseñas y de claves OpenPGP para KDE Plasma.</h3>

<p align="center">
  Guarda contraseñas, notas y códigos de verificación cifrados con tu clave de
  GnuPG, en una base local. Sin cuentas ni servidores obligatorios.
</p>

<p align="center">
  <a href="https://github.com/KryptoPass/KryptoPass/releases"><b>Descargar la última release</b></a>
  ·
  <a href="BUILD.md">Compilar desde el código</a>
</p>

---

## Funciones

Estado: **Estable** se puede usar a diario. **Laboratorio** funciona, pero no
está auditado para producción.

### Bóveda

| Función | Estado |
|---|---|
| Inicios de sesión, notas, TOTP, claves SSH, Wi-Fi, tarjetas, identidades, licencias y campos propios | Estable |
| Carpetas anidadas, favoritos, papelera y elementos vinculados | Estable |
| Búsqueda en memoria, sin índice de búsqueda en disco | Estable |
| Historial de versiones con restauración | Estable |
| Generador de contraseñas | Estable |
| Portapapeles con borrado automático | Estable |
| Copia de seguridad cifrada en un archivo `.kpb`, con restauración | Estable |
| Importación desde Proton Pass | Estable |
| Bloqueo al bloquear la sesión, al suspender o por inactividad | Estable |

### Claves OpenPGP

| Función | Estado |
|---|---|
| Crear claves Ed25519 (primaria solo certifica) con subclaves Cv25519 y Ed25519 | Estable |
| Añadir subclaves e identidades (UID), cambiar caducidad, revocar | Estable |
| Copiar la clave pública SSH de una subclave | Estable |
| Copia privada y certificado de revocación | Estable |
| Publicar en servidores de claves, con aviso según el servidor | Estable |
| Personas: agrupar claves de contactos y verificar huellas | Estable |
| Vincular una clave con un contacto de KDE | Estable |

### Dispositivos

| Función | Estado |
|---|---|
| Vincular con Android (Noise XX, código SAS, confianza persistente) | Laboratorio |
| Reconexión sin repetir el QR ni el SAS | Laboratorio |
| Conexión por red local o por Internet | Laboratorio |
| Sync de la bóveda entre Desktop y Android | Laboratorio |
| Aprobar en el teléfono las peticiones de GnuPG, viendo qué programa las hace | Laboratorio |
| Transferir la identidad OpenPGP entre Desktop y el teléfono (solo modo debug) | Laboratorio |
| Integración con el navegador | Laboratorio |

### Escritorio

| Función | Estado |
|---|---|
| Interfaz Kirigami que sigue el tema de Plasma | Estable |
| Atajos configurables (KXMLGUI) | Estable |
| Mostrar respaldos en el gestor de archivos (KIO) | Estable |
| Manual sin conexión (KDocTools) | Estable |
| Interfaz en español e inglés (KI18n) | Estable |
| Ventana adaptable: de tres paneles a uno en ventanas estrechas | Estable |

## Cómo protege tus datos

<img src="docs/readme/security.png" alt="Flujo: creas una entrada, OpenPGP la cifra y se guarda en SQLite en tu equipo" width="100%">

- Cada elemento se cifra con OpenPGP antes de guardarse en una base SQLite local.
- Las claves privadas se quedan en el llavero de GnuPG; KryptoPass no las copia.
- Para listar y buscar, el equipo guarda un índice local con el título y la
  carpeta **sin cifrar**, junto a las huellas de los destinatarios. El contenido
  (usuario, contraseña, notas) nunca está en ese índice.
- Al bloquear la bóveda se invalidan el acceso del navegador y las lecturas
  pendientes.

## Capturas

<table>
  <tr>
    <td width="50%"><img src="docs/readme/screenshot-vault.png" alt="Bóveda con carpetas, lista y detalle de un inicio de sesión con código TOTP"></td>
    <td width="50%"><img src="docs/readme/screenshot-keys.png" alt="Ficha de una clave OpenPGP con su primaria y subclaves"></td>
  </tr>
  <tr>
    <td align="center"><sub>Bóveda: inicio de sesión con código TOTP</sub></td>
    <td align="center"><sub>Claves: primaria y subclaves</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/readme/screenshot-key-security.png" alt="Seguridad y recuperación de una clave, con la zona de peligro"></td>
    <td width="50%"><img src="docs/readme/screenshot-key-servers.png" alt="Servidores de claves y certificaciones de terceros"></td>
  </tr>
  <tr>
    <td align="center"><sub>Seguridad y recuperación</sub></td>
    <td align="center"><sub>Servidores de claves</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/readme/screenshot-import.png" alt="Resumen de importación desde Proton Pass"></td>
    <td width="50%"><img src="docs/readme/screenshot-first-run-key.png" alt="Primera ejecución: elegir la clave de la bóveda"></td>
  </tr>
  <tr>
    <td align="center"><sub>Importación desde Proton Pass</sub></td>
    <td align="center"><sub>Primera ejecución: clave de la bóveda</sub></td>
  </tr>
</table>

Las capturas usan un perfil de demostración con datos inventados.

## Estado del proyecto

> [!IMPORTANT]
> KryptoPass Desktop está en desarrollo (0.1.0). Las funciones marcadas como
> **Laboratorio** no han pasado una revisión de seguridad independiente.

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
