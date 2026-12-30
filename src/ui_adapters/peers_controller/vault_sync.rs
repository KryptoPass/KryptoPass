//! Vault Sync per device: which keys it syncs, its rounds and the key it waits for.

use super::*;
use kryptopass_i18n::i18n;

fn sync_profile_message() -> String {
    i18n!("The sync settings could not be saved. Try again.")
}

fn certification_message(error: &anyhow::Error) -> String {
    match error.downcast_ref::<kryptopass_openpgp::Error>() {
        Some(kryptopass_openpgp::Error::Canceled) => {
            i18n!("Sync needs the key's passphrase to authorize this computer.")
        }
        _ => i18n!("This computer could not be authorized with that key. Try again."),
    }
}

fn sync_fingerprint(key: &str) -> Option<kryptopass_sync::Fingerprint> {
    KeyFingerprint::parse(key)
        .ok()
        .and_then(|key| hex_bytes(key.as_str()))
        .and_then(|bytes| kryptopass_sync::Fingerprint::new(bytes).ok())
}

/// Authorizes this computer with each key, then saves the choice: a key that
/// did not certify it would sync nothing.
fn select_keys(directory: &std::path::Path, peer: &str, keys: Vec<String>) -> Result<(), String> {
    let certifying: Vec<_> = keys
        .iter()
        .filter_map(|key| sync_fingerprint(key))
        .collect();
    // Turning Sync off needs neither the vault nor a passphrase.
    if !certifying.is_empty() {
        crate::vault_access::certify_this_device(&certifying).map_err(|error| {
            tracing::warn!(error = %format!("{error:#}"), "This computer was not certified for Sync");
            certification_message(&error)
        })?;
    }
    SyncSelection::in_profile(directory)
        .set(peer, keys)
        .map_err(|error| {
            tracing::warn!(error = %format!("{error:#}"), "Vault sync selection not saved");
            sync_profile_message()
        })
}

fn indexing_failed_message() -> String {
    i18n!("Received changes could not be shown. KryptoPass will try again.")
}

/// The Sync binding of `peer`: the vault's store and the keys chosen for it.
/// `None` runs the session without Sync, as it does for a peer without keys.
pub(super) fn sync_binding(
    directory: &std::path::Path,
    peer: DeviceId,
) -> Option<kryptopass_devices::SyncSessionBinding> {
    let keys = match SyncSelection::in_profile(directory).keys(&peer.to_string()) {
        Ok(keys) => keys,
        Err(error) => {
            tracing::warn!(error = %format!("{error:#}"), "Sync selection unreadable; session runs without Sync");
            return None;
        }
    };
    if keys.is_empty() {
        return None;
    }
    let keys: Vec<kryptopass_sync::Fingerprint> = keys
        .iter()
        .filter_map(|key| sync_fingerprint(key))
        .collect();
    let binding = (|| -> anyhow::Result<_> {
        let identity = crate::vault_access::identity()?;
        let trust = kryptopass_peers::ProfileTrust::new(
            identity.public_identity(),
            directory.to_path_buf(),
        );
        Ok(kryptopass_devices::SyncSessionBinding::new(
            Box::new(crate::vault_access::open_sync_store()?),
            Box::new(trust),
            Box::new(crate::vault_access::key_trust()),
            keys,
        )
        .with_automatic_rounds()
        .with_icons(kryptopass_backend::icons::exchange()))
    })();
    match binding {
        Ok(binding) => Some(binding),
        Err(error) => {
            tracing::warn!(error = %format!("{error:#}"), "Sync store unavailable; session runs without Sync");
            None
        }
    }
}

/// Which keys certify this computer and each peer, as JSON for QML:
/// `{"local": {...}, "devices": {"<id>": {"certified", "revoked", "setAside"}}, "recoverable"}`.
fn sync_standing_json(peers: &[DeviceId]) -> Option<String> {
    let standing = crate::vault_access::sync_standing(peers)
        .inspect_err(|error| {
            tracing::warn!(error = %format!("{error:#}"), "Sync certificates unreadable");
        })
        .ok()?;
    let hex = |keys: &[kryptopass_sync::Fingerprint]| -> Vec<String> {
        keys.iter()
            .map(|key| kryptopass_peers::hex(key.as_bytes()).to_uppercase())
            .collect()
    };
    let entry = |device: &crate::vault_access::DeviceStanding| {
        serde_json::json!({
            "certified": hex(&device.certified),
            "revoked": hex(&device.revoked),
            "setAside": device.set_aside,
        })
    };
    let devices: serde_json::Map<String, serde_json::Value> = peers
        .iter()
        .map(DeviceId::to_string)
        .zip(standing.devices.iter().map(entry))
        .collect();
    Some(
        serde_json::json!({
            "local": entry(&standing.local),
            "devices": devices,
            "recoverable": standing.recoverable,
        })
        .to_string(),
    )
}

pub(super) fn sync_binder(directory: PathBuf) -> kryptopass_peers::SyncBinder {
    Arc::new(move |peer| sync_binding(&directory, peer))
}

impl qobject::PeersController {
    /// Makes `device_id` sync the active vault. The phone renegotiates the
    /// session when the user enables it there too.
    pub fn enable_vault_sync(self: Pin<&mut Self>, device_id: QString, fingerprints: QString) {
        let keys: Vec<KeyFingerprint> = fingerprints
            .to_string()
            .split(',')
            .filter(|text| !text.is_empty())
            .filter_map(|text| KeyFingerprint::parse(text).ok())
            .collect();
        self.change_vault_sync(device_id, Some(keys));
    }

    /// Stops syncing with `device_id`; the vault and the ledger history stay.
    pub fn disable_vault_sync(self: Pin<&mut Self>, device_id: QString) {
        self.change_vault_sync(device_id, None);
    }

    /// `keys` enables Sync for those vault keys; `None` disables it.
    fn change_vault_sync(
        mut self: Pin<&mut Self>,
        device_id: QString,
        keys: Option<Vec<KeyFingerprint>>,
    ) {
        let enabled = keys.is_some();
        if *self.vault_sync_busy() {
            return;
        }
        let Some(peer) = parse_device_id(&device_id.to_string()) else {
            return;
        };
        let Ok(directory) = peers_directory() else {
            self.as_mut().set_vault_sync_failed(true);
            self.as_mut()
                .set_vault_sync_message(QString::from(sync_profile_message()));
            return;
        };
        self.as_mut().set_vault_sync_failed(false);
        self.as_mut().set_vault_sync_message(QString::default());
        self.as_mut().set_vault_sync_busy(true);
        let thread = self.qt_thread();
        std::thread::spawn(move || {
            let keys = keys
                .unwrap_or_default()
                .iter()
                .map(|key| key.as_str().to_owned())
                .collect();
            let result = select_keys(&directory, &peer.to_string(), keys);
            tracing::info!(
                enabled,
                failed = result.is_err(),
                "Vault sync selection changed"
            );
            let failed = result.is_err();
            let _ = thread.queue(move |mut object| {
                object.as_mut().set_vault_sync_busy(false);
                object.as_mut().set_vault_sync_failed(failed);
                object.as_mut().set_vault_sync_message(match result {
                    Ok(()) if enabled => QString::from(i18n!(
                        "Turn it on on the phone too, in Linked devices > this computer."
                    )),
                    Ok(()) => QString::from(i18n!("The phone keeps what it already received.")),
                    Err(message) => QString::from(message),
                });
                object.as_mut().refresh_vault_sync_peers();
                // A live session only reads its Sync binding when it starts.
                if !failed {
                    object.renegotiate_session(peer);
                }
            });
        });
    }

    /// Makes what Sync sessions received listable. The exchange itself runs in
    /// each session; QML calls this periodically and overlapping calls are ignored.
    pub fn run_vault_mirror(mut self: Pin<&mut Self>) {
        if self.rust().vault_mirror_running || self.rust().vault_sync_peers.is_empty() {
            return;
        }
        self.as_mut().rust_mut().vault_mirror_running = true;
        self.as_mut().set_vault_mirror_active(true);
        let thread = self.qt_thread();
        std::thread::spawn(move || {
            let result = crate::vault_access::open_background()
                .and_then(|mut vault| Ok(kryptopass_app::index_received_report(&mut vault)?));
            let _ = thread.queue(move |mut object| {
                object.as_mut().rust_mut().vault_mirror_running = false;
                object.as_mut().set_vault_mirror_active(false);
                match result {
                    Ok(report) => {
                        // Certificates and set-aside changes arrive in the sessions too.
                        object.as_mut().refresh_vault_sync_peers();
                        let indexed = report.indexed;
                        object.as_mut().set_vault_sync_failed(false);
                        if object.vault_sync_message().to_string() == indexing_failed_message() {
                            object.as_mut().set_vault_sync_message(QString::default());
                        }
                        // A locked key does not stop Sync; it leaves what arrived for it unlisted.
                        // Say which key once when that starts, and once when it ends.
                        let waiting = report
                            .waiting_for
                            .as_ref()
                            .map(|key| key.as_str().to_uppercase())
                            .unwrap_or_default();
                        if waiting != object.rust().vault_sync_locked_key.to_string() {
                            if waiting.is_empty() {
                                tracing::info!("Vault sync: received items no longer wait for a passphrase");
                            } else {
                                tracing::warn!(
                                    key = %&waiting[waiting.len().saturating_sub(16)..],
                                    indexed,
                                    "Vault sync: received items wait for a key passphrase; Sync continues"
                                );
                            }
                            object
                                .as_mut()
                                .set_vault_sync_locked_key(QString::from(waiting));
                        }
                        if indexed > 0 {
                            tracing::info!(indexed, "Vault sync: received versions indexed");
                            object.as_mut().vault_mirror_pulled();
                            let activity = object.rust().vault_sync_activity.wrapping_add(1);
                            object.as_mut().set_vault_sync_activity(activity);
                        }
                    }
                    Err(error) => {
                        tracing::warn!(error = %format!("{error:#}"), "Vault sync: indexing failed");
                        object.as_mut().set_vault_sync_failed(true);
                        object
                            .as_mut()
                            .set_vault_sync_message(QString::from(indexing_failed_message()));
                    }
                }
            });
        });
    }

    /// Ends the live session with `peer` so the phone reconnects and both sides read their
    /// current settings. The first session after pairing belongs to the pairing worker, not
    /// to the process listener.
    pub(super) fn renegotiate_session(&self, peer: DeviceId) {
        let first_session = self.rust().active_device_id.to_string() == peer.to_string();
        match self.rust().active.as_ref().filter(|_| first_session) {
            Some(active) => active.renegotiate.notify_one(),
            None => {
                if let Some(owner) = self.rust().resume_owner.as_ref() {
                    owner.renegotiate_peer(peer);
                }
            }
        }
    }

    /// A session carries one key transfer: this gets a new session to send another.
    pub fn renew_session(self: Pin<&mut Self>, device_id: QString) {
        let Some(peer) = parse_device_id(&device_id.to_string()) else {
            return;
        };
        tracing::info!("Key transfer: new session requested to send again");
        self.renegotiate_session(peer);
    }

    /// A vault key reached the phone: if Sync is on for it, or was asked for when sending,
    /// the items of that key now sync too, with no second step. Sending the private key is the
    /// user's explicit consent.
    pub(super) fn sync_key_after_send(mut self: Pin<&mut Self>, peer: DeviceId) {
        let Some(sent) = self.rust().vault_key_send.clone() else {
            return;
        };
        if sent.peer != peer {
            return;
        }
        self.as_mut().rust_mut().vault_key_send = None;
        let (Ok(key), Ok(directory)) =
            (KeyFingerprint::parse(&sent.fingerprint), peers_directory())
        else {
            return;
        };
        self.as_mut().set_vault_sync_busy(true);
        let thread = self.qt_thread();
        std::thread::spawn(move || {
            let selection = SyncSelection::in_profile(&directory);
            let device = peer.to_string();
            let result = selection
                .keys(&device)
                .map_err(|error| {
                    tracing::warn!(error = %format!("{error:#}"), "Sync selection unreadable");
                    sync_profile_message()
                })
                .and_then(|mut keys| {
                    // Already synced, or the person left Sync out.
                    let present = keys
                        .iter()
                        .any(|known| known.eq_ignore_ascii_case(key.as_str()));
                    if present || (keys.is_empty() && !sent.sync) {
                        return Ok(None);
                    }
                    let start = keys.is_empty();
                    keys.push(key.as_str().to_owned());
                    select_keys(&directory, &device, keys).map(|()| Some(start))
                });
            tracing::info!(added = ?result.as_ref().ok(), failed = result.is_err(), "Vault sync: key added after sending it to the phone");
            let (started, message) = match result {
                Ok(None) => (Some(false), String::new()),
                Ok(Some(start)) => (Some(start), String::new()),
                Err(message) => (
                    None,
                    i18n!("The key was sent, but sync was not turned on. %1", message),
                ),
            };
            let _ = thread.queue(move |mut object| {
                object.as_mut().set_vault_sync_busy(false);
                object.as_mut().set_vault_sync_failed(started.is_none());
                object
                    .as_mut()
                    .set_vault_sync_message(QString::from(message));
                object.as_mut().refresh_vault_sync_peers();
                if started == Some(true) {
                    object.renegotiate_session(peer);
                }
            });
        });
    }

    /// Asks the live session with `device_id` for one more Sync round. Resyncing is not
    /// reconnecting: the session stays up. A changed key binding renegotiates on its own.
    pub fn retry_vault_sync(self: Pin<&mut Self>, device_id: QString) {
        let Some(peer) = parse_device_id(&device_id.to_string()) else {
            return;
        };
        tracing::info!("Vault sync: round requested by the user");
        if let Some(owner) = self.rust().resume_owner.as_ref() {
            owner.resync_peer(peer);
        }
    }

    /// Asks gpg-agent for the passphrase of one vault key, so a Sync that stopped because
    /// that key was locked can continue. Pinentry shows the prompt.
    pub fn unlock_sync_key(mut self: Pin<&mut Self>, fingerprint: QString) {
        let fingerprint = fingerprint.to_string();
        if fingerprint.is_empty() {
            return;
        }
        tracing::info!(key = %&fingerprint[fingerprint.len().saturating_sub(16)..], "Vault sync: asking for a key passphrase");
        self.as_mut().set_vault_sync_failed(false);
        self.as_mut().set_vault_sync_message(QString::default());
        crate::qt::jobs::run_blocking(
            self.qt_thread(),
            move || crate::keyring::commands::probe_agent_for(&fingerprint),
            |controller, result| match result {
                Ok(()) => {
                    tracing::info!("Vault sync: key passphrase cached");
                    let mut controller = controller;
                    controller
                        .as_mut()
                        .set_vault_sync_locked_key(QString::default());
                }
                Err(error) => {
                    tracing::warn!(error = %error, "Vault sync: could not unlock the key");
                    let mut controller = controller;
                    controller.as_mut().set_vault_sync_failed(true);
                    controller
                        .as_mut()
                        .set_vault_sync_message(QString::from(i18n!(
                            "The key was not unlocked. Try again."
                        )));
                }
            },
        );
    }

    /// Keys (upper-case hex) that `peer` declared holding in this connection;
    /// `None` while it is offline or runs a version that does not declare them.
    pub(super) fn refresh_vault_sync_peers(self: Pin<&mut Self>) {
        let Ok(directory) = peers_directory() else {
            return;
        };
        let peers: Vec<DeviceId> = self
            .rust()
            .known_peers
            .iter()
            .map(|peer| peer.device_id)
            .collect();
        let thread = self.qt_thread();
        std::thread::spawn(move || {
            let standing = sync_standing_json(&peers);
            let selections: Vec<(DeviceId, Vec<String>)> = peers
                .into_iter()
                .map(|peer| {
                    let keys = SyncSelection::in_profile(&directory)
                        .keys(&peer.to_string())
                        .unwrap_or_default();
                    (peer, keys)
                })
                .filter(|(_, keys)| !keys.is_empty())
                .collect();
            let keys_by_device: serde_json::Map<String, serde_json::Value> = selections
                .iter()
                .map(|(peer, keys)| (peer.to_string(), serde_json::json!(keys)))
                .collect();
            let enabled: QStringList = selections
                .iter()
                .map(|(peer, _)| QString::from(peer.to_string()))
                .collect();
            let keys_json = serde_json::Value::Object(keys_by_device).to_string();
            let _ = thread.queue(move |mut object| {
                object
                    .as_mut()
                    .set_vault_sync_keys(QString::from(keys_json));
                if let Some(standing) = standing {
                    object
                        .as_mut()
                        .set_vault_sync_standing(QString::from(standing));
                }
                object.as_mut().set_vault_sync_peers(enabled);
            });
        });
    }
}
