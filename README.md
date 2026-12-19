<!--
SPDX-FileCopyrightText: 2026 KryptoPass contributors
SPDX-License-Identifier: GPL-3.0-or-later
-->

<div align="center">

<img src="docs/readme/hero.png" alt="KryptoPass Desktop: contraseñas y notas seguras, cifradas con OpenPGP" width="100%">

<br>
<br>

<img src="packaging/icons/org.kryptopass.desktop.svg" alt="" width="72">

# KryptoPass

### Tus contraseñas y tus claves OpenPGP, en tu equipo.

Un gestor de contraseñas nativo de KDE Plasma que cifra cada secreto con tu propia clave de GnuPG.

<br>

![Para KDE Plasma](https://img.shields.io/badge/Para-KDE%20Plasma-1D6FB0?style=for-the-badge&logo=kde&logoColor=white)
![Cifrado OpenPGP](https://img.shields.io/badge/Cifrado-OpenPGP-1D6FB0?style=for-the-badge&logo=gnuprivacyguard&logoColor=white)
![Hecho con Rust y Qt](https://img.shields.io/badge/Hecho%20con-Rust%20%2B%20Qt-1D6FB0?style=for-the-badge&logo=rust&logoColor=white)
[![Ask DeepWiki](https://deepwiki.com/badge.svg)](https://deepwiki.com/KryptoPass/KryptoPass)

[![Última release](https://img.shields.io/github/v/release/KryptoPass/KryptoPass?label=release&sort=semver)](https://github.com/KryptoPass/KryptoPass/releases)
[![Licencia GPL-3.0-or-later](https://img.shields.io/badge/license-GPL--3.0--or--later-blue.svg)](COPYING)
[![Estado REUSE](https://api.reuse.software/badge/github.com/KryptoPass/KryptoPass)](https://api.reuse.software/info/github.com/KryptoPass/KryptoPass)

**[Descargar la última release](https://github.com/KryptoPass/KryptoPass/releases)**

</div>

<br>

## Tus secretos, sin entregárselos a nadie

Casi todos los gestores de contraseñas guardan tu bóveda en sus servidores y te piden confiar en
ellos. **KryptoPass la guarda en tu equipo.** Cada contraseña, nota o código se cifra con tu clave
de GnuPG antes de tocar el disco, y esa clave nunca sale de tu llavero. Sin cuentas, sin
suscripciones y sin nube obligatoria.

<br>

<table>
  <tr>
    <td width="55%"><img src="docs/readme/screenshot-vault.png" alt="Bóveda con carpetas, lista y detalle de un inicio de sesión con código TOTP"></td>
    <td width="45%">
      <h3>🗂️ Todo en su sitio</h3>
      <p>Inicios de sesión, notas, códigos de verificación, claves SSH, redes Wi-Fi, tarjetas e
      identidades, en carpetas y con favoritos. La búsqueda es instantánea y no deja índice en
      disco.</p>
    </td>
  </tr>
  <tr>
    <td width="45%">
      <h3>🔑 Tus claves OpenPGP, sin terminal</h3>
      <p>Crea claves modernas (Ed25519) con una subclave para cada tarea, añade identidades,
      cambia la caducidad y copia tu clave SSH. Todo lo que antes era <code>gpg --edit-key</code>,
      con botones.</p>
    </td>
    <td width="55%"><img src="docs/readme/screenshot-keys.png" alt="Ficha de una clave OpenPGP con su primaria y subclaves"></td>
  </tr>
  <tr>
    <td width="55%"><img src="docs/readme/screenshot-key-security.png" alt="Seguridad y recuperación de una clave, con la zona de peligro"></td>
    <td width="45%">
      <h3>🛟 Preparado para lo peor</h3>
      <p>Te recuerda guardar una copia de tu clave y su certificado de revocación. Las acciones
      que no tienen vuelta atrás están aparte y te dicen por qué están bloqueadas: no puedes
      borrar la clave de tu bóveda sin tener copia.</p>
    </td>
  </tr>
  <tr>
    <td width="45%">
      <h3>📥 Trae lo que ya tienes</h3>
      <p>Importa tu bóveda de Proton Pass. Antes de importar ves qué entra y con qué clave se
      cifra, y lo que no tiene equivalente se conserva en vez de perderse.</p>
    </td>
    <td width="55%"><img src="docs/readme/screenshot-import.png" alt="Resumen de importación desde Proton Pass"></td>
  </tr>
</table>

<br>

## Y además

<table>
  <tr>
    <td width="50%" valign="top">
      <h4>⏱️ Códigos de verificación</h4>
      Los códigos TOTP se renuevan solos y la barra cambia a ámbar y a rojo cuando están a punto
      de caducar, para que no copies uno que ya no sirve.
    </td>
    <td width="50%" valign="top">
      <h4>💾 Copias cifradas</h4>
      Toda la bóveda en un único archivo <code>.kpb</code>, cifrado igual que el original. Se
      restaura en otro equipo con tu clave.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h4>🌐 Servidores de claves</h4>
      Publica y actualiza tu clave pública. Antes de publicar te avisa de lo que hace cada servidor:
      unos verifican tu correo y otros la guardan para siempre.
    </td>
    <td width="50%" valign="top">
      <h4>👥 Personas</h4>
      Agrupa las claves de tus contactos, verifica sus huellas y vincúlalas con tu agenda de KDE.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h4>🔒 Se bloquea solo</h4>
      Al bloquear la sesión, suspender el equipo o tras un rato sin uso. El portapapeles se borra
      solo después de copiar una contraseña.
    </td>
    <td width="50%" valign="top">
      <h4>🖥️ Nativo de Plasma</h4>
      Sigue tu tema, tus iconos y tus atajos, y trae su manual sin conexión. En ventanas estrechas pasa de
      tres paneles a uno. En español e inglés.
    </td>
  </tr>
</table>

<br>

## Con tu teléfono

> [!NOTE]
> En pruebas: funciona, pero aún no tiene una revisión de seguridad independiente.

- **Vincula** la app de Android con un código QR y una comprobación de seis cifras. Después se
  reconecta sola, en la red local o por Internet.
- **Sincroniza** la bóveda entre el escritorio y el teléfono.
- **Aprueba en el teléfono** cuando GnuPG pide tu clave, viendo qué programa la pide: Git, SSH o un
  agente de IA.
- **Lleva tu identidad** OpenPGP de un dispositivo a otro (por ahora, solo en compilaciones de
  desarrollo).

<br>

## Seguro por diseño

<img src="docs/readme/security.png" alt="Flujo: creas una entrada, OpenPGP la cifra y se guarda en SQLite en tu equipo" width="100%">

- **Cifrado antes de guardar:** el contenido de cada elemento se cifra con OpenPGP y se guarda en
  una base local.
- **Tus claves no se mueven:** las claves privadas se quedan en tu llavero de GnuPG.
- **Sin secretos ocultos:** para listar y buscar, el título, la carpeta y las huellas de los
  destinatarios quedan en un índice local sin cifrar. Usuario, contraseña y notas, nunca.

<br>

<div align="center">

<sub>KryptoPass Desktop 0.1.0 está en desarrollo. Es un proyecto independiente y no forma parte
oficial de KDE. Las capturas usan un perfil de demostración con datos inventados.</sub>

<br>
<br>

**[Descargar](https://github.com/KryptoPass/KryptoPass/releases)** ·
**[Informar de un problema](https://github.com/KryptoPass/KryptoPass/issues)**

<sub>¿Vas a compilar, empaquetar o contribuir? Todo lo técnico está en <a href="BUILD.md">BUILD.md</a>.
Las contribuciones siguen <a href="https://www.conventionalcommits.org/">Conventional Commits</a> y pasan
<code>just verify</code>.<br>
Licencia <a href="COPYING">GPL-3.0-or-later</a>; metadatos de AppStream en CC0-1.0. Procedencia de
cada archivo en <a href="REUSE.toml">REUSE.toml</a>.</sub>

</div>
