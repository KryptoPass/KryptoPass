# Plan: `kp-openpgp` y núcleo compartido con UniFFI

Estado al 2026-12-12: **Fase 1** (§3) y **paso 0 de `kp-ffi`** (§5) hechos; lo demás, sin empezar. Común a
Core, Desktop y Android. Mapa comprobado contra el código ese día.

## Decisiones cerradas

- **Opción A, híbrida.** GnuPG (gpgme + gpg-agent) sigue siendo el motor de
  Desktop Linux y la bóveda sigue en `~/.gnupg`: compatibilidad con Kleopatra,
  gpg-agent, `kp-pinentry` y la aprobación desde el teléfono. Sequoia es el
  motor de Android, iOS y, por defecto, Windows y macOS; GnuPG es opcional allí
  si el usuario ya tiene Gpg4win o GPG Suite.
- **`kp-openpgp`**, punto único de entrada a OpenPGP: Facade sobre motores
  intercambiables (Strategy/Adapter). El motor (`backends/`) va separado de la
  integración con el sistema (`platform/`): por sistema solo cambian la
  custodia de claves y el motor por defecto.
- **Dos fases.** Fase 1: mover sin reescribir. Fase 2: Sequoia y custodia
  nativa, solo con la Fase 1 en verde.
- **Sequoia sin RustCrypto**: `default-features = false` y motor criptográfico
  por target (OpenSSL o CNG).
- **Núcleo compartido con UniFFI (`kp-ffi`).** Android deja de reimplementar
  Core en Kotlin, por pasos. Cambia la regla «100% Kotlin, sin Rust ni JNI».
- **Sin migraciones ni compatibilidad hacia atrás en Android** (versión 0.1,
  sin datos reales): cada paso borra el módulo de Kotlin sustituido, se
  reinstala limpio y se vuelve a vincular.
- **Pruebas cruzadas gpgme ↔ Sequoia en CI** desde la Fase 2, con claves
  efímeras generadas dentro del test. Ninguna clave versionada.

## 0. Orden respecto a la hoja de ruta

Hoy cada área de P0.1 (revisión de seguridad) se revisa dos veces, en Rust y
en Kotlin. Orden:

1. **Fase 1** de `kp-openpgp` (mover, barato).
2. **`kp-ffi` paso 0 + paso 1** (protocolo, identidad, pairing en Android).
3. **Resto de P0.1.** Emparejamiento, identidad y protocolo se revisan solo en
   Rust. Lo que no tiene fecha de migración (`peers`, `device-core`) se revisa
   en Kotlin como hasta ahora.
4. Fase 2 y pasos 2–4 de `kp-ffi`.

## 1. Mapa de crates objetivo

```
                 Desktop (Qt/QML)        Android (Compose)       iOS (SwiftUI)
                        │                        │                     │
                        │                  kp-ffi (UniFFI: Kotlin / Swift)
                        │                        │                     │
 ┌──────────────────────┴────────────────────────┴─────────────────────┴───┐
 │ portable    kp-protocol  kp-identity  kp-pairing  kp-sync  kp-template  │
 │             kp-core  kp-store  kp-search  kp-generator  kp-import       │
 │             kp-devices  kp-transport  kp-memsec                         │
 │             kp-openpgp ── backends/gpgme │ backends/sequoia             │
 │                        └─ platform/<sistema>                            │
 ├─────────────────────────────────────────────────────────────────────────┤
 │ por sistema kp-lan (webrtc-rs; en móvil, el SDK nativo vía PeerTransport)│
 │             kp-peers (perfil, rutas, política de red)                   │
 ├─────────────────────────────────────────────────────────────────────────┤
 │ Desktop     kp-backend  kp-app  kp-keystate  kp-approval  kp-pinentry   │
 │ (Linux)     kp-process  kp-browser                                      │
 └─────────────────────────────────────────────────────────────────────────┘
```

| Crate | Cambio |
|---|---|
| `kp-keyring` | Desaparece al final de la Fase 1: todo su código pasa a `kp-openpgp`. |
| `kp-backend` | `infrastructure/openpgp.rs` e `infrastructure/openpgp/inbound_key.rs` pasan a `kp-openpgp` en la **Fase 1b**: dependen de `kp-backend::approvals` y de `crate::i18n`, así que no se pueden mover sin reescribir. `keyring/*` (catálogo, salud, peticiones, publicación, errores con textos) **se queda**: son casos de uso de Desktop, no motor. |
| `kp-app`, `kp-keystate` | Solo cambian imports (`kryptopass_keyring` → `kryptopass_openpgp`). |
| `kp-core` | Sin cambios. Sigue definiendo la interfaz `vault::Cipher`; `kp-openpgp` la implementa, no la duplica. |
| `kp-ffi` (nueva) | Fachada UniFFI. Única crate con `crate-type = ["cdylib", "staticlib"]`. |
| Desktop | Imports en `keyring_controller.rs`, `keyring_projection.rs`, `backup_controller.rs`, `secrets_controller.rs` y `secrets_controller/lifecycle.rs`. Su `Cargo.toml` declara `gpgme` sin usarlo en `src/`: se quita. |

## 2. Estructura de `kp-openpgp`

Cada archivo de `platform/` se crea cuando llega su turno, no como stub: un
stub que ningún target compila se queda obsoleto sin que nadie lo note.

```
crates/kp-openpgp/
├── Cargo.toml
├── src/
│   ├── lib.rs              Facade: re-exports y selección de motor
│   ├── engine.rs           interfaces comunes (abajo)
│   ├── types.rs            tipos validados (Fingerprint, UserId, Expiry…)  ← kp-keyring/types.rs
│   ├── error.rs            errores tipados, sin texto para personas        ← kp-keyring/error.rs
│   ├── vault.rs            impl kryptopass_core::vault::Cipher             ← kp-keyring/vault.rs
│   ├── backends/
│   │   ├── mod.rs
│   │   ├── gpgme/          Fase 1
│   │   │   ├── mod.rs
│   │   │   ├── keyring.rs      ← kp-keyring/keyring.rs
│   │   │   ├── backend.rs      ← kp-keyring/backend.rs
│   │   │   ├── crypto.rs       ← kp-keyring/crypto.rs
│   │   │   ├── agent.rs        ← kp-keyring/agent.rs
│   │   │   ├── gpg_cli.rs      ← kp-keyring/gpg_cli.rs
│   │   │   ├── files.rs        ← kp-keyring/files.rs
│   │   │   ├── model.rs        ← kp-keyring/model.rs
│   │   │   ├── operation.rs    ← kp-keyring/operation.rs
│   │   │   ├── revocation.rs   ← kp-keyring/revocation.rs
│   │   │   ├── context.rs      Fase 1b ← kp-backend/infrastructure/openpgp.rs
│   │   │   └── inbound_key.rs  Fase 1b ← kp-backend/infrastructure/openpgp/inbound_key.rs
│   │   └── sequoia/        Fase 2
│   └── platform/
│       ├── mod.rs          default_engine() por #[cfg]
│       ├── linux.rs        Fase 1: gpgme por defecto
│       ├── android.rs      paso 2 de kp-ffi: puente a Keystore
│       ├── macos.rs        cuando se porte Desktop a macOS
│       ├── windows.rs      cuando se porte Desktop a Windows
│       └── ios.rs          cuando exista la app de iOS
└── tests/
    ├── gpgme/              ← kp-keyring/tests/{flows,hostile_input,support}
    └── interop/            Fase 2
```

### Interfaces (`engine.rs`)

Una interfaz diseñada con un único motor acaba calcando a ese motor. Por eso
la Fase 1 define solo lo que ya pide `kp-core::Cipher`; el resto se diseña en
la Fase 2, con Sequoia como segunda implementación.

**Fase 1:**

```rust
pub enum EngineKind { Gpgme, Sequoia }

/// Cifrar y descifrar. Lo mínimo que todo motor implementa.
pub trait OpenPgpCrypto: Send + Sync {
    fn kind(&self) -> EngineKind;
    fn check_recipients(&self, recipients: &[Fingerprint]) -> Result<()>;
    fn encrypt(&self, plaintext: &[u8], recipients: &[Fingerprint], limit: usize) -> Result<Vec<u8>>;
    fn decrypt(&self, ciphertext: &[u8], unlock: Unlock, limit: usize) -> Result<SensitiveBytes>;
    fn secret_keys(&self) -> Result<Vec<Fingerprint>>;
}
```

**Fase 2, a diseñar con las dos implementaciones delante:**
- `KeyManagement`: listar, generar, caducar, revocar, importar y exportar.
  Sequoia no tiene por qué cubrir desde el primer día todo lo de GnuPG.
- `EngineCapabilities`: servidores, certificación, tarjetas, caché de agente.
- `KeyCustody`: custodia de la clave secreta, propia de cada sistema.

`AgentCachePort` (hoy en `kp-keyring/agent.rs`) sigue siendo propio de GnuPG
y no entra en las interfaces comunes.

**Custodia por envoltura.** Ni Keystore ni Secure Enclave operan con claves
Curve25519 de OpenPGP (Secure Enclave solo admite P-256). La clave secreta
OpenPGP se guarda cifrada con una clave de envoltura de hardware: AES-GCM en
Keystore, ECIES P-256 en Secure Enclave, DPAPI en Windows. Se desenvuelve en
`kp-memsec` solo durante la operación. Con GnuPG, la custodia es gpg-agent y
no hay material secreto en el proceso.

## 3. Fase 1: mover sin reescribir

Objetivo: misma conducta, mismos tests, nuevas rutas. Nada de Sequoia.

**Hecha el 2026-12-12.** Core: `789890e` (movimiento puro), `e4d339c` (rutas,
nombre e imports de `kp-app`, `kp-backend` y `kp-keystate`), `55f2fcc`
(interfaz y `platform/linux.rs`). Desktop: `c4b5189`. Verificado: los mismos
59 tests en verde antes y después, clippy y fmt limpios en Core y Desktop, y
la referencia cifrada con `kp-keyring` se descifra idéntica con
`kp-openpgp`. Desviaciones respecto a lo previsto:

- El paso 3 pasó a la Fase 1b (ver la tabla del §1).
- `gpgme` sigue siendo obligatorio: `error.rs` envuelve `gpgme::Error`, así
  que hacerlo opcional exige separar los errores por motor (Fase 2).
- Los archivos movidos no cambian: `lib.rs` los vuelve a exponer con sus
  rutas de antes (`crate::keyring`, `crate::crypto`…).
- Los imports de los usuarios se renombraron en el mismo commit que las rutas,
  porque el test `vault_flow` de `kp-app` usa el soporte de tests movido.
- Queda pendiente la prueba manual en Desktop (abrir la bóveda, cifrar y
  descifrar, crear una clave, aprobar una firma desde el teléfono).

**Antes de mover nada: comprobación de referencia local.** Con una clave de
prueba generada en un `GNUPGHOME` temporal, cifrar con el código actual unos
mensajes (uno y varios destinatarios) y guardar clave y textos cifrados en
`KP_SYNTHETIC_FIXTURE_DIR`, fuera del repositorio. Al terminar la Fase 1, el
código movido debe descifrarlos. Esa carpeta no se versiona ni se lleva a CI.

1. Crear `crates/kp-openpgp` en `[workspace] members`, con feature `gpgme`
   (por defecto en Linux) y feature `vault` (la de `kp-keyring`).
2. `git mv` de `kp-keyring/src/*` según el árbol del §2, para conservar el
   historial (`git log --follow`, `blame`). Solo cambian rutas `mod`/`use` y
   visibilidad (`pub(crate)` → `pub(in crate::backends::gpgme)` si hace
   falta). Ninguna función cambia de cuerpo.
3. `git mv` de `kp-backend/src/infrastructure/openpgp.rs` e `inbound_key.rs`
   a `backends/gpgme/`. `kp-backend::infrastructure` re-exporta
   `GnuPgOpenPgp` desde `kp-openpgp` para no tocar a sus usuarios en este paso.
   Su test unitario (`tests/unit/infrastructure/openpgp.rs`) se mueve con él.
4. `engine.rs` con `EngineKind` y `OpenPgpCrypto`, implementada **delegando**
   en los métodos que ya existen. Los usuarios siguen llamando a los tipos
   concretos.
5. `platform/mod.rs` y `platform/linux.rs`: `default_engine()` devuelve gpgme.
6. Imports en `kp-app`, `kp-keystate`, `kp-backend` y Desktop. Quitar
   `kp-keyring` del workspace y `gpgme` del `Cargo.toml` de Desktop.

Lo específico de Linux que hoy vive en `agent.rs` (ruta `/run/user/<uid>`,
`SO_PEERCRED`) **se mueve tal cual** y se extrae a `platform/linux.rs` en la
Fase 2.

**Commits**: pequeños y separados, para que el historial sobreviva al
movimiento y se pueda revisar cada uno. Un `git mv` puro, sin cambios de
contenido, en su propio commit; los arreglos de `mod`/`use` en el siguiente.
Orden: (2) mover `kp-keyring`, (2') rutas e imports, (3) mover la parte de
`kp-backend`, (3') rutas, (4–5) interfaz y plataforma, (6) usuarios y
limpieza. Todos `refactor(openpgp): …`.

**Verificación de la Fase 1** (se autoriza ejecutar tests en esta fase):
- `cargo check --workspace` en Core y `cargo check -p kp-desktop` en Desktop.
- `cargo fmt --all --check` y `cargo clippy -p kp-openpgp -p kp-backend -p kp-app -p kp-keystate --all-targets -- -D warnings`.
- `cargo test -p kp-openpgp -p kp-backend -p kp-app -p kp-keystate`: los
  mismos tests que antes, todos en verde. `just verify` lo corre el usuario.
- Los textos cifrados de referencia se descifran.
- En Desktop: abrir la bóveda, cifrar y descifrar un elemento, crear una clave
  y aprobar una firma desde el teléfono, sin ningún cambio visible.

### Fase 1b (propuesta, antes de Sequoia)

Mueve a `kp-openpgp` lo que la Fase 1 no pudo mover:
`kp-backend/infrastructure/openpgp.rs` e `inbound_key.rs`. Antes hay que
sacar sus dos dependencias de Desktop: el token de aprobación
(`approvals::begin_token`, que se puede pasar como parámetro) y el texto
traducido de `trf` (que pasa a ser una variante de error tipada).

Además, hay **dos implementaciones de cifrado con gpgme**:
`kp-openpgp/src/backends/gpgme/crypto.rs` (265 líneas, usada por
`KeyringCipher` y la bóveda) y `kp-backend/infrastructure/openpgp.rs` (1080
líneas, `GnuPgOpenPgp`, usada por las copias de seguridad y para olvidar la
contraseña en caché). Unificarlas antes de la Fase 2 deja un único motor
gpgme para las pruebas cruzadas. Es una reescritura pequeña: va con su propio
plan.

## 4. Fase 2: Sequoia y custodia nativa

1. `backends/sequoia/` implementa `OpenPgpCrypto`, y se diseñan
   `KeyManagement`, `EngineCapabilities` y `KeyCustody` (§2).
2. Cada `platform/*` se crea con su `KeyCustody` y su `default_engine()`
   cuando llega su turno:

| Target | Motor por defecto | Alternativa | Custodia |
|---|---|---|---|
| Linux | gpgme + gpg-agent | — (Sequoia solo en tests de interop) | gpg-agent |
| Android | Sequoia (OpenSSL vendored) | — | Keystore + BiometricPrompt |
| Windows | Sequoia (CNG) | GnuPG si hay Gpg4win (§7) | DPAPI + Windows Hello |
| macOS | Sequoia (OpenSSL) | GnuPG si hay GPG Suite (§7) | Keychain |
| iOS | Sequoia (OpenSSL vendored) | — | Keychain + Secure Enclave + LocalAuthentication |

3. En Android, Keystore y BiometricPrompt solo existen en la JVM:
   `platform/android.rs` declara `KeyCustody` como interfaz de callback de
   UniFFI y Kotlin la implementa. En iOS, Keychain se puede llamar desde Rust
   (`security-framework`), pero LocalAuthentication necesita la UI: también
   callback desde Swift. Windows Hello, igual.
4. La transferencia de claves (Desktop → teléfono) exporta con gpgme una clave
   secreta transferible OpenPGP y la importa Sequoia con la custodia del
   teléfono. El formato es el estándar; las pruebas cruzadas lo cubren.

### Desbloqueo y Sync en segundo plano (Android)

- **Sync no necesita la clave OpenPGP.** Sync en segundo plano mueve sobres
  cifrados y se autentica solo con la identidad del dispositivo (Noise XX).
  Nunca desenvuelve la clave OpenPGP de la bóveda, así que la biometría no se
  debilita por Sync. Lo que necesite texto en claro (fusionar un conflicto,
  indexar) espera a que la persona desbloquee en primer plano.
- **Correspondencia con `Unlock`**: `Unlock::Ask` pide biometría ahora;
  `Unlock::Cached` usa la ventana de autenticación vigente o falla sin
  preguntar.
- **API**: `setUserAuthenticationParameters(timeout, AUTH_BIOMETRIC_STRONG | AUTH_DEVICE_CREDENTIAL)`,
  no el obsoleto `setUserAuthenticationValidityDurationSeconds`. `minSdk` es
  30 desde el 2026-12-12.

### Features por target (`kp-openpgp/Cargo.toml`, Fase 2)

```toml
[features]
default = []
gpgme   = ["dep:gpgme"]
sequoia = ["dep:sequoia-openpgp", "dep:openssl"]
vault   = ["dep:kryptopass-core"]

[dependencies]
gpgme = { version = "0.11", features = ["v1_15"], optional = true }

# Los cfg son disjuntos: target_os = "linux" no incluye Android.
[target.'cfg(any(target_os = "android", target_os = "ios"))'.dependencies]
sequoia-openpgp = { version = "2", default-features = false, features = ["crypto-openssl", "compression"], optional = true }
openssl = { version = "0.10", features = ["vendored"], optional = true }

[target.'cfg(any(target_os = "macos", target_os = "linux"))'.dependencies]
sequoia-openpgp = { version = "2", default-features = false, features = ["crypto-openssl", "compression"], optional = true }
openssl = { version = "0.10", optional = true }            # OpenSSL del sistema

[target.'cfg(windows)'.dependencies]
sequoia-openpgp = { version = "2", default-features = false, features = ["crypto-cng", "compression"], optional = true }
```

Quién activa qué: Desktop Linux `gpgme` (+ `sequoia` solo en tests de
interop); `kp-ffi` en Android/iOS `sequoia`. Las versiones exactas se fijan al
empezar la Fase 2.

### Pruebas cruzadas (Fase 2, obligatorias)

En `kp-openpgp/tests/interop/`, con las dos features activas en Linux. Cada
test genera sus claves en tiempo de ejecución (gpgme en un `GNUPGHOME`
temporal, Sequoia en memoria) y las borra al terminar:

- gpgme cifra → Sequoia descifra, y al revés.
- Claves Ed25519/Cv25519 (las que crea la app) y RSA-3072 (importadas).
- Varios destinatarios (dispositivos y personas) en un solo mensaje.
- Exportar clave secreta con gpgme → importar con Sequoia → descifrar, y al
  revés (es el camino de la transferencia de claves).

CI: **Core no tiene CI hoy** (solo Desktop tiene `release.yml`). Se crea con
receta `just interop` y job en `bacon.toml`, como pide el `AGENTS.md` de Core,
más un workflow que instala GnuPG y OpenSSL y corre esa receta. En ese mismo
CI: `cargo-deny` (avisos de seguridad y licencias), porque con OpenSSL
vendored sus actualizaciones en móvil pasan a ser responsabilidad del
proyecto.

## 5. Migración de Android a `kp-ffi`

### Paso 0: base

**Hecho el 2026-12-12**: Core `b2e818e`, Android `e8ed1d6`. Validado en el
teléfono (SM-S918U): Logcat muestra `Core self test passed` desde Rust y
`Shared core 0.1.0 loaded; self test passed` desde Kotlin, tras una llamada
`suspend` que corrió en tokio. UniFFI 0.33, JNA 5.19.1, coroutines 1.11.0,
`cargo-ndk` 4.1.2. Las interfaces de callback (`PeerTransport`, `TrustStore`,
`LocalApproval`) se añaden en el paso 1, cuando se usan. `:app:lintDebug` ya
fallaba antes por `KryptoAutofillService.kt` (API 30 con `minSdk` 28 y una API
restringida de `androidx.autofill`).

- Crate `kp-ffi` con `uniffi` (proc-macros, sin UDL). Runtime de tokio propio
  dentro de `kp-ffi`; las funciones `async` se ven como `suspend` en Kotlin.
- **Un solo build.** El `.so` y las interfaces de Kotlin se generan en el
  mismo paso de Gradle (`cargo-ndk`) dentro del módulo `core-ffi`, para que
  nunca se desincronicen. Core se usa por ruta hermana
  (`../kryptopass-core`), igual que Desktop. Receta en el `justfile` de
  Android.
- **ABIs**: en desarrollo solo `arm64-v8a`, para que OpenSSL vendored no
  alargue el ciclo diario. Multi-ABI (`arm64-v8a`, `x86_64`) solo en release.
  Cuenta con varios MB más por ABI en el APK.
- **Interfaces de callback de grano grueso**, que implementa Kotlin:
  `PeerTransport` (SDK de WebRTC) cruza tramas completas, nunca bytes sueltos;
  `TrustStore` (el `TrustRepository` actual); `LocalApproval`; y, en el
  paso 2, `KeyCustody`.
- **Logs**: `tracing` → Logcat con el mismo filtro que Desktop: nunca
  secretos, claves ni tramas.
- **Pánicos**: UniFFI los convierte en excepciones de Kotlin; Kotlin los
  trata como fallo de la operación, nunca como éxito parcial.

### Paso 1: emparejamiento y sesión

**Hecho el 2026-12-13**, a falta de un emparejamiento nuevo con SAS en el
teléfono. Validado en el teléfono: la reconexión con Desktop corre en Rust
(`Pairing: authenticated session ready mode=Reconnect`) y una ronda de Sync
completa pasa por la sesión de Rust.

- `kp-ffi/src/pairing/`: `FfiDeviceIdentity` (registro KPID, el mismo
  formato), `FfiInvitation` (registro de invitaciones de un solo uso en
  memoria del proceso), `run_pairing` y `FfiSession`. Callbacks de Kotlin:
  `FfiTransport`, `FfiTrustStore`, `FfiApproval`, `FfiPairingListener`.
- Los mensajes cruzan como `(tipo, bytes protobuf)`: Kotlin conserva sus
  clases de Wire y el códec de Rust valida los bytes igual que un mensaje
  tipado (`SessionCodec::encode_bytes`, `MessagePayload::encode_to_vec`,
  `EstablishedSession::send_payload_bytes`).
- La recepción de la sesión espera la trama sin bloquear la sesión, así que
  los envíos no esperan a las lecturas. Una lectura de Kotlin en curso se
  conserva si se cancela su espera, así que no se pierde ninguna trama.
- `tests/pairing_bridge.rs` empareja dos extremos a través de la superficie
  FFI.
- Android: `peers` pasa a librería Android sobre `core-ffi` y conserva su API
  pública. Se borran `PairingRunner.kt`, `IdentityCrypto.kt`,
  `PairingCrypto.kt`, `SessionCodec.kt`, `NoiseHandshakeOrder.kt`,
  `MatrixSasCatalog.kt`, sus tests y torann. `core-protocol` se queda con el
  `.proto`, los límites y `SasEmoji`. `sync-core` deriva el id del
  dispositivo con `DeviceIdDigest` hasta el paso 3.

### Pasos

Orden fijo. Sin migraciones ni compatibilidad: cada paso borra los módulos de
Kotlin sustituidos, se reinstala la app limpia y se vuelve a vincular.

| Paso | Rust | Se borra en Android |
|---|---|---|
| 1 | `kp-protocol`, `kp-identity`, `kp-pairing` | `core-protocol` (`PairingCrypto.kt`…), `peers/PairingRunner.kt`, `peers/IdentityCrypto.kt` |
| 2 | `kp-openpgp` (Sequoia + custodia Android) | `openpgp-core`, `keyring-core` |
| 3 | `kp-sync`, `kp-template` | `sync-core`, `template-core` (y cierra el P3 de plantillas sin control de divergencia) |
| 4 | `kp-core`, `kp-store` | `vault-core`, `vault-store` |

BouncyCastle desaparece al terminar los pasos 1–3 (hoy también lo usan
`IdentityCrypto.kt`, `PairingCrypto.kt` y `sync-core/Model.kt`).

Fuera de este orden, a decidir después: `device-core` ↔ `kp-devices` y el
resto de `peers` ↔ `kp-peers`. `kp-lan` no se lleva a Android: allí el
transporte es el SDK nativo detrás de `PeerTransport`.

## 6. Cambios en los `AGENTS.md`

`kryptopass-android/AGENTS.md`, sección «Backend». Sustituir:

> Backend 100% Kotlin, sin Rust ni JNI propios. Se reutilizan el contrato de
> bytes y los vectores de Desktop, no su runtime. Única excepción: el SDK
> WebRTC estándar.

por:

> Núcleo compartido en Rust vía UniFFI (`kp-ffi`, en `kryptopass-core`):
> protocolo, identidad, pairing, OpenPGP, Sync, plantillas y bóveda, en el
> orden de `../kryptopass-desktop/docs/plan-openpgp-y-nucleo-compartido.md`.
> Kotlin implementa lo propio de Android detrás de las interfaces de callback:
> UI, custodia (Keystore + biometría), transporte (SDK de WebRTC), red y VPN,
> servicios. Sin JNI escrito a mano: solo el que genera UniFFI. Sin
> migraciones: al sustituir un módulo se borra el de Kotlin y se reinstala.

Además, en el mismo archivo:
- Rutas viejas: `../kryptopass-desktop/docs/sync/contrato.md` →
  `docs/sin-revisar/sync/contrato.md`; `docs/pendientes.md` →
  `docs/hoja-de-ruta.md`.
- Añadir: `kp-ffi` se compila con la receta del `justfile` de Android (solo
  `arm64-v8a` en desarrollo), nunca con comandos sueltos.

`kryptopass-core/AGENTS.md`: «Lo usan las apps por ruta; hoy, Desktop» →
«Desktop por ruta y Android (luego iOS) vía `kp-ffi`». Añadir: el código
OpenPGP vive solo en `kp-openpgp`; ninguna otra crate depende de `gpgme`.

## 7. Abierto, a comprobar

- **GnuPG en Windows y macOS: ¿gpgme o `sequoia-gpg-agent`?** Que `gpgme-sys`
  enlace con el gpgme de Gpg4win suele dar guerra. Si en esos sistemas lo que
  se quiere de GnuPG es usar las claves de gpg-agent (incluidas tarjetas),
  Sequoia puede hablar con gpg-agent directamente: un solo motor allí y la
  integración con GnuPG intacta. Linux sigue con gpgme.
- **Política de desbloqueo en Android**: plazo de la ventana de
  autenticación, si `Unlock::Ask` acepta credencial del dispositivo además de
  biometría fuerte, y qué operaciones son `Ask` y cuáles `Cached`.
  `minSdk` ya es 30 (Android `a1651c8`): la clave de Keystore usa siempre
  `setUserAuthenticationParameters`.
- **`crypto-cng` y Curve25519.** Hasta donde recuerdo, CNG no implementa
  Ed25519/X25519 y Sequoia recurre a las crates `*-dalek` (RustCrypto) para
  esas curvas, que son las que crea la app. Si se confirma, en Windows hay que
  elegir: aceptar dalek solo para Curve25519 o usar `crypto-openssl` también.
- **Licencias**: Sequoia es LGPL-2.0-or-later y OpenSSL 3 es Apache-2.0; las
  dos son compatibles con la GPL-3.0-or-later del proyecto. Confirmar la de
  las versiones que se fijen.
- **Fase 1b**: aprobar o no la unificación de los dos caminos gpgme.
