//! The trusted-device list: loading, selecting, naming, disconnecting and forgetting.

use super::*;
use kryptopass_i18n::i18n;

/// Whose pairing is being removed, and on which side the person did it.
#[derive(Clone, Copy, Debug)]
enum Removal {
    All,
    /// Here; the device is told if it is connected.
    Here(DeviceId),
    /// On the device, which told this computer.
    There(DeviceId),
}

impl qobject::PeersController {
    pub fn load_devices(mut self: Pin<&mut Self>) {
        if self
            .rust()
            .draining_worker
            .as_ref()
            .is_some_and(|done| !done.load(Ordering::Acquire))
        {
            return;
        }
        if *self.busy() || self.rust().alias_busy {
            return;
        }
        self.as_mut().start_resume_owner();
        if self.rust().active.is_some() {
            if let Some(devices) = self.rust().devices.clone() {
                self.as_mut().apply_devices_snapshot(&devices.snapshot());
            }
            return;
        }
        let preferred = self.rust().selected_peer().map(|peer| peer.device_id);
        self.as_mut().replace_trusted_devices(Vec::new(), None);
        self.as_mut().rust_mut().devices = None;
        self.as_mut()
            .set_devices_snapshot(QString::from("{\"revision\":0,\"devices\":[]}"));
        let directory = match peers_directory() {
            Ok(path) => path,
            Err(()) => {
                tracing::warn!("Devices not loaded: profile directory unavailable");
                self.as_mut()
                    .set_status_code(QString::from("profile_error"));
                self.as_mut()
                    .set_status(QString::from(i18n!("Could not load your devices.")));
                return;
            }
        };
        let Some(owner) = self.rust().resume_owner.clone() else {
            tracing::warn!("Devices not loaded: recovery listener not started");
            self.as_mut()
                .set_status_code(QString::from("profile_error"));
            self.as_mut()
                .set_status(QString::from(i18n!("Could not prepare reconnection.")));
            return;
        };
        let (cancel, cancelled) = watch::channel(false);
        let completed = Arc::new(AtomicBool::new(false));
        let worker_completed = completed.clone();
        self.as_mut().rust_mut().generation = self.rust().generation.wrapping_add(1);
        let generation = self.rust().generation;
        self.as_mut().rust_mut().pending = Some(PendingOperation {
            cancel,
            renegotiate: Arc::default(),
            decision: None,
            completed,
        });
        self.as_mut().set_busy(true);
        self.as_mut().set_status_code(QString::from("loading"));
        self.as_mut().set_status(QString::default());
        let thread = self.qt_thread();
        std::thread::spawn(move || {
            let _completed = WorkerCompletion(worker_completed);
            let transfer_fingerprint = crate::ui_adapters::synthetic_key_transfer::fingerprint();
            let result = (|| {
                if *cancelled.borrow() {
                    return Err(kryptopass_peers::PeerError::Cancelled);
                }
                if PeerHost::system_profile_needs_pairing(&directory)? {
                    return Ok(None);
                }
                let runtime = tokio::runtime::Builder::new_current_thread()
                    .enable_all()
                    .build()
                    .map_err(|_| kryptopass_peers::PeerError::Link)?;
                let ready = runtime.block_on(owner.ensure_ready())?;
                let host = PeerHost::open_existing_system_profile(&directory)?;
                let aliases = host.device_aliases();
                if *cancelled.borrow() {
                    return Err(kryptopass_peers::PeerError::Cancelled);
                }
                Ok(Some((ready, aliases)))
            })();
            let _ = thread.queue(move |mut object| {
                if object.rust().generation != generation { return; }
                object.as_mut().rust_mut().pending = None;
                object.as_mut().set_busy(false);
                object.as_mut().set_synthetic_transfer_fingerprint(
                    QString::from(transfer_fingerprint),
                );
                match result {
                    Ok(loaded) => {
                        let (ready, aliases) = loaded.map_or_else(|| (None, Ok(BTreeMap::new())), |(ready, aliases)| (Some(ready), aliases));
                        match aliases {
                            Ok(aliases) => { object.as_mut().rust_mut().aliases = aliases; object.as_mut().set_alias_error(QString::default()); },
                            Err(error) => { tracing::warn!(error = ?error, "Device names not loaded"); object.as_mut().rust_mut().aliases.clear(); object.as_mut().set_alias_error(QString::from(i18n!("Could not load your device names. The devices are still paired."))); },
                        }
                        if let Some(ready) = ready {
                            object.as_mut().replace_trusted_devices(ready.trusted_peers, preferred);
                            object.as_mut().rust_mut().devices = Some(ready.devices.clone());
                        } else {
                            object.as_mut().replace_trusted_devices(Vec::new(), preferred);
                            object.as_mut().rust_mut().devices = None;
                        }
                        // The peers must be known first: the selection is read per peer.
                        object.as_mut().refresh_vault_sync_peers();
                        object.as_mut().set_status_code(QString::from("idle"));
                        if let Some(devices) = object.rust().devices.clone() {
                            object.as_mut().apply_devices_snapshot(&devices.snapshot());
                        }
                        object.as_mut().set_status(QString::default());
                    }
                    Err(error) => {
                        object.as_mut().set_status_code(QString::from(error_code(&error)));
                        object.as_mut().set_status(QString::from(error_status(&error)));
                    },
                }
            });
        });
    }

    pub fn select_device(mut self: Pin<&mut Self>, index: i32) {
        if *self.busy() || self.rust().sync_busy {
            return;
        }
        let selected = usize::try_from(index)
            .ok()
            .and_then(|index| self.rust().known_peers.get(index))
            .copied();
        let selection_moved_during_transfer = self
            .rust()
            .synthetic_transfer_target
            .is_some_and(|(peer, _, _)| selected.is_none_or(|selected| selected.device_id != peer))
            || self
                .rust()
                .synthetic_transfer_preparing_peer
                .is_some_and(|(peer, _)| {
                    selected.is_none_or(|selected| selected.device_id != peer)
                });
        if selection_moved_during_transfer {
            self.as_mut().cancel_synthetic_key_transfer_operation();
        }
        self.as_mut().rust_mut().selected_index = if selected.is_some() { index } else { -1 };
    }

    pub(super) fn replace_trusted_devices(
        mut self: Pin<&mut Self>,
        peers: Vec<PublicIdentity>,
        preferred: Option<DeviceId>,
    ) {
        let index = preferred
            .and_then(|id| peers.iter().position(|peer| peer.device_id == id))
            .or_else(|| (peers.len() == 1).then_some(0));
        self.as_mut().rust_mut().known_peers = peers;
        self.as_mut().rust_mut().selected_index = index
            .and_then(|index| i32::try_from(index).ok())
            .unwrap_or(-1);
        // The vault mirror only runs for phones listed here, so read the Sync selection as
        // soon as the peers are known instead of waiting for the devices window to open.
        self.as_mut().refresh_vault_sync_peers();
    }

    /// Requests an authenticated session close without deleting persisted trust.
    pub fn disconnect_device(mut self: Pin<&mut Self>) {
        self.as_mut().cancel_synthetic_key_transfer_operation();
        if let Some(peer) = parse_device_id(&self.rust().active_device_id.to_string()) {
            if let Some(owner) = self.rust().resume_owner.as_ref() {
                owner.suppress_peer(peer);
            }
        }
        if let Some(owner) = self.as_mut().rust_mut().active.take() {
            let _ = owner.cancel.send(true);
            self.as_mut().rust_mut().draining_worker = Some(owner.completed.clone());
            self.as_mut().set_status_code(QString::from("closing"));
            self.as_mut()
                .set_status(QString::from(i18n!("Disconnecting…")));
        }
    }

    pub fn disconnect_peer(mut self: Pin<&mut Self>, device_id: QString) {
        let Some(peer) = parse_device_id(&device_id.to_string()) else {
            return;
        };
        if self
            .rust()
            .synthetic_transfer_target
            .is_some_and(|(target_peer, _, _)| target_peer == peer)
            || self
                .rust()
                .synthetic_transfer_preparing_peer
                .is_some_and(|(target_peer, _)| target_peer == peer)
        {
            self.as_mut().cancel_synthetic_key_transfer_operation();
        }
        if let Some(owner) = self.rust().resume_owner.as_ref() {
            owner.suppress_peer(peer);
        }
        if device_id == self.rust().active_device_id {
            self.as_mut().disconnect_device();
        }
    }

    /// Detaches the view while keeping an established connection owned by the app.
    pub fn release_ui(mut self: Pin<&mut Self>) {
        self.as_mut().cancel_synthetic_key_transfer_operation();
        if self.rust().pending.is_some() {
            self.as_mut().cancel();
        }
        self.as_mut().set_bootstrap(QString::default());
        self.as_mut().set_sas_emojis(QString::from("[]"));
    }

    pub fn save_device_alias(mut self: Pin<&mut Self>, device_id: QString, alias: QString) {
        if self.rust().alias_busy {
            return;
        }
        self.as_mut().set_alias_error(QString::default());
        if self.rust().busy {
            self.as_mut().set_alias_error(QString::from(i18n!(
                "Wait for the connection to finish, then rename."
            )));
            return;
        }
        let Some(id) = parse_device_id(&device_id.to_string()) else {
            self.as_mut()
                .set_alias_error(QString::from(i18n!("Choose a paired device.")));
            return;
        };
        if !self
            .rust()
            .known_peers
            .iter()
            .any(|peer| peer.device_id == id)
        {
            self.as_mut()
                .set_alias_error(QString::from(i18n!("This device is no longer paired.")));
            return;
        }
        let Ok(directory) = peers_directory() else {
            tracing::warn!("Device name not saved: profile directory unavailable");
            self.as_mut()
                .set_alias_error(QString::from(i18n!("Could not save the name. Try again.")));
            return;
        };
        let value = alias.to_string();
        self.as_mut().set_alias_busy(true);
        let thread = self.qt_thread();
        std::thread::spawn(move || {
            let result = (|| {
                let host = PeerHost::open_existing_system_profile(&directory)
                    .map_err(|_| kryptopass_peers::AliasError::Storage)?;
                host.set_device_alias(id, &value)?;
                host.device_aliases()
            })();
            let _ = thread.queue(move |mut object| {
                object.as_mut().set_alias_busy(false);
                match result {
                    Ok(aliases) => {
                        object.as_mut().rust_mut().aliases = aliases;
                        if let Some(devices) = object.rust().devices.clone() {
                            object.as_mut().apply_devices_snapshot(&devices.snapshot());
                        }
                        object.as_mut().alias_saved(&QString::from(id.to_string()));
                    }
                    Err(error) => {
                        tracing::warn!(error = ?error, "Device name not saved");
                        let message = match error {
                            kryptopass_peers::AliasError::InvalidName => {
                                i18n!("Enter a shorter name on a single line.")
                            }
                            kryptopass_peers::AliasError::UnknownDevice => {
                                i18n!("This device is no longer paired.")
                            }
                            _ => i18n!("Could not save the name. Try again."),
                        };
                        object.as_mut().set_alias_error(QString::from(message));
                    }
                }
            });
        });
    }

    /// Explicit local authorization removal; the active peer session is drained first.
    ///
    /// With `revoke`, its Sync certificates are taken back first: that is final, and the other
    /// devices learn it. If that fails nothing is forgotten.
    pub fn forget_device(mut self: Pin<&mut Self>, device_id: QString, revoke: bool) {
        let Some(id) = parse_device_id(&device_id.to_string()) else {
            return;
        };
        if !self
            .rust()
            .known_peers
            .iter()
            .any(|peer| peer.device_id == id)
        {
            tracing::warn!(reason = "unknown_peer", "Forget device ignored");
            return;
        }
        if !revoke {
            self.as_mut().maintain_profile(Removal::Here(id));
            return;
        }
        if *self.vault_sync_busy()
            || self.rust().maintenance_busy
            || self.rust().alias_busy
            || self.rust().sync_busy
            || self.rust().busy
        {
            return;
        }
        self.as_mut().set_vault_sync_busy(true);
        self.as_mut().set_vault_sync_message(QString::default());
        let thread = self.qt_thread();
        std::thread::spawn(move || {
            let result = crate::vault_access::revoke_device(id);
            let _ = thread.queue(move |mut object| {
                object.as_mut().set_vault_sync_busy(false);
                match result {
                    Ok(revoked) => {
                        tracing::info!(revoked, "Sync access of a device revoked");
                        object.as_mut().maintain_profile(Removal::Here(id));
                    }
                    Err(error) => {
                        tracing::warn!(error = %format!("{error:#}"), "Sync access of a device not revoked");
                        object.as_mut().refresh_vault_sync_peers();
                        object.as_mut().set_vault_sync_failed(true);
                        object.as_mut().set_vault_sync_message(QString::from(i18n!(
                            "The access could not be revoked, so the device is still paired. Try again."
                        )));
                    }
                }
            });
        });
    }

    /// Resets the isolated pairing identity and trust, never the password vault.
    pub fn reset_pairing_profile(self: Pin<&mut Self>) {
        self.maintain_profile(Removal::All);
    }

    fn maintain_profile(mut self: Pin<&mut Self>, removal: Removal) {
        tracing::info!(
            ?removal,
            maintenance_busy = self.rust().maintenance_busy,
            alias_busy = self.rust().alias_busy,
            sync_busy = self.rust().sync_busy,
            busy = self.rust().busy,
            "Pairing profile maintenance requested"
        );
        if self.rust().maintenance_busy || self.rust().alias_busy {
            return;
        }
        if self.rust().sync_busy {
            return;
        }
        if self.rust().busy {
            self.as_mut()
                .set_status(QString::from(i18n!("Cancel the current pairing first.")));
            return;
        }
        let Ok(directory) = peers_directory() else {
            return;
        };
        // Before anything closes: the devices connected now are told, and forget this computer.
        if let Some(owner) = self.rust().resume_owner.as_ref() {
            match removal {
                Removal::All => owner.unpair_on_shutdown(Unpairing::All),
                Removal::Here(peer) => owner.unpair_on_shutdown(Unpairing::One(peer)),
                Removal::There(_) => {}
            }
        }
        let known: Vec<DeviceId> = self
            .rust()
            .known_peers
            .iter()
            .map(|peer| peer.device_id)
            .collect();
        let name = match removal {
            Removal::There(peer) => self.device_name(peer),
            _ => String::new(),
        };
        let completed = self
            .as_mut()
            .rust_mut()
            .active
            .take()
            .map(|owner| {
                let _ = owner.cancel.send(true);
                owner.completed.clone()
            })
            .or_else(|| self.rust().draining_worker.clone());
        self.as_mut().rust_mut().draining_worker = completed.clone();
        let resume_owner = self.as_mut().stop_resume_owner();
        self.as_mut().rust_mut().generation = self.rust().generation.wrapping_add(1);
        let generation = self.rust().generation;
        self.as_mut().set_maintenance_busy(true);
        self.as_mut().set_busy(true);
        self.as_mut().set_status_code(QString::from("closing"));
        self.as_mut().set_status(QString::from(i18n!("Unpairing…")));
        self.as_mut().set_bootstrap(QString::default());
        self.as_mut().set_sas_emojis(QString::from("[]"));
        let thread = self.qt_thread();
        std::thread::spawn(move || {
            let mut told = std::collections::HashSet::new();
            let result = (|| {
                let deadline = std::time::Instant::now() + Duration::from_secs(8);
                if let Some(done) = completed {
                    while !done.load(Ordering::Acquire) {
                        if std::time::Instant::now() >= deadline {
                            return Err(kryptopass_peers::PeerError::Session);
                        }
                        std::thread::sleep(Duration::from_millis(25));
                    }
                }
                if let Some(owner) = resume_owner {
                    let remaining = deadline.saturating_duration_since(std::time::Instant::now());
                    if !owner.shutdown_and_wait(remaining) {
                        return Err(kryptopass_peers::PeerError::Session);
                    }
                    told = owner.told_unpaired();
                }
                let (Removal::Here(peer) | Removal::There(peer)) = removal else {
                    PeerHost::reset_system_profile(&directory)?;
                    if let Err(error) = SyncSelection::in_profile(&directory).clear() {
                        tracing::warn!(error = %format!("{error:#}"), "Sync selection kept after unpairing all");
                    }
                    // The reset may have replaced the identity this process cached.
                    crate::vault_access::forget_identity();
                    return Ok(None);
                };
                let host = PeerHost::open_existing_system_profile(&directory)?;
                host.forget_peer(peer)?;
                if let Err(error) = SyncSelection::in_profile(&directory).forget(&peer.to_string())
                {
                    tracing::warn!(error = %format!("{error:#}"), "Sync selection of a forgotten device kept");
                }
                let peers = host.trusted_peers()?;
                let aliases = host
                    .device_aliases()
                    .map_err(|_| kryptopass_peers::PeerError::Profile)?;
                let devices = DeviceDirectory::new(host.public_identity().device_id);
                devices
                    .replace_trusted(peers.clone())
                    .map_err(|_| kryptopass_peers::PeerError::Profile)?;
                Ok(Some((peers, aliases, devices)))
            })();
            let _ = thread.queue(move |mut object| {
                if object.rust().generation != generation {
                    return;
                }
                object.as_mut().set_maintenance_busy(false);
                object.as_mut().set_busy(false);
                let drained = object
                    .rust()
                    .draining_worker
                    .as_ref()
                    .is_none_or(|done| done.load(Ordering::Acquire));
                if drained {
                    object.as_mut().rust_mut().draining_worker = None;
                }
                object.as_mut().set_session_active(!drained);
                object.as_mut().set_active_device_id(QString::default());
                object.as_mut().rust_mut().devices = None;
                object.as_mut().rust_mut().aliases.clear();
                object.as_mut().replace_trusted_devices(Vec::new(), None);
                object
                    .as_mut()
                    .set_devices_snapshot(QString::from("{\"revision\":0,\"devices\":[]}"));
                match result {
                    Ok(Some((peers, aliases, devices))) => {
                        object.as_mut().rust_mut().aliases = aliases;
                        object.as_mut().replace_trusted_devices(peers, None);
                        object.as_mut().apply_devices_snapshot(&devices.snapshot());
                        object.as_mut().rust_mut().devices = Some(devices);
                        object
                            .as_mut()
                            .set_status_code(QString::from("disconnected"));
                        object.as_mut().set_status(QString::from(match removal {
                            Removal::There(_) => {
                                i18n!("%1 removed this computer, so it is no longer paired.", name)
                            }
                            Removal::Here(peer) if !told.contains(&peer) => {
                                i18n!("Now forget this computer on the phone too.")
                            }
                            _ => String::new(),
                        }));
                    }
                    Ok(None) => {
                        let untold = known.iter().any(|peer| !told.contains(peer));
                        object.as_mut().set_status_code(QString::from(if untold {
                            "disconnected"
                        } else {
                            "idle"
                        }));
                        object.as_mut().set_status(QString::from(if untold {
                            i18n!(
                                "Now forget this computer on the devices that were not connected."
                            )
                        } else {
                            String::new()
                        }));
                    }
                    Err(error) => {
                        tracing::warn!(
                            reason = error_code(&error),
                            "Pairing profile maintenance failed"
                        );
                        object
                            .as_mut()
                            .set_status_code(QString::from("profile_error"));
                        object
                            .as_mut()
                            .set_status(QString::from(i18n!("Could not finish unpairing.")));
                    }
                }
                object.as_mut().start_resume_owner();
                object.as_mut().forget_departed();
            });
        });
    }

    /// Forgets the devices that removed this computer on their side, one at a
    /// time, once nothing else is changing the profile.
    pub(super) fn forget_departed(mut self: Pin<&mut Self>) {
        let known: Vec<DeviceId> = self
            .rust()
            .known_peers
            .iter()
            .map(|peer| peer.device_id)
            .collect();
        self.as_mut()
            .rust_mut()
            .departed
            .retain(|peer| known.contains(peer));
        let Some(peer) = self.rust().departed.first().copied() else {
            return;
        };
        let occupied = self.rust().maintenance_busy
            || self.rust().alias_busy
            || self.rust().sync_busy
            || self.rust().busy;
        if !occupied {
            self.as_mut().rust_mut().departed.remove(&peer);
            self.maintain_profile(Removal::There(peer));
            return;
        }
        if self.rust().departed_waiting {
            return;
        }
        self.as_mut().rust_mut().departed_waiting = true;
        let thread = self.qt_thread();
        std::thread::spawn(move || {
            std::thread::sleep(Duration::from_secs(1));
            let _ = thread.queue(|mut object| {
                object.as_mut().rust_mut().departed_waiting = false;
                object.forget_departed();
            });
        });
    }

    /// The person's name for a device, or a short form of its id.
    fn device_name(&self, peer: DeviceId) -> String {
        let alias = self.rust().aliases.get(&peer).cloned().unwrap_or_default();
        let snapshot = self.rust().devices.as_ref().map(DeviceDirectory::snapshot);
        let own = snapshot
            .as_ref()
            .and_then(|snapshot| snapshot.peer_names.get(&peer));
        device_label(&alias, own, &peer.to_string())
    }

    pub(super) fn apply_devices_snapshot(
        mut self: Pin<&mut Self>,
        snapshot: &DeviceDirectorySnapshot,
    ) {
        if snapshot.revision < self.rust().devices_revision {
            return;
        }
        self.as_mut().rust_mut().devices_revision = snapshot.revision;
        let devices = snapshot
            .devices
            .iter()
            .map(|device| {
                let alias = self.rust().aliases.get(&device.identity.device_id).cloned().unwrap_or_default();
                let id = device.identity.device_id.to_string();
                let name = device_label(&alias, snapshot.peer_names.get(&device.identity.device_id), &id);
                let info = device.connection_info;
                let route = match info.route {
                    kryptopass_devices::ConnectionRoute::Unknown => "unknown",
                    kryptopass_devices::ConnectionRoute::Local => "local",
                    kryptopass_devices::ConnectionRoute::Direct => "direct",
                    kryptopass_devices::ConnectionRoute::Turn => "turn",
                };
                let route_label = if device.connection != ConnectionState::Connected {
                    String::new()
                } else {
                    match info.route {
                        kryptopass_devices::ConnectionRoute::Unknown => i18n!("Checking the connection…"),
                        kryptopass_devices::ConnectionRoute::Local => i18n!("Local network"),
                        kryptopass_devices::ConnectionRoute::Direct => i18n!("Direct over the Internet"),
                        kryptopass_devices::ConnectionRoute::Turn => i18n!("Over the Internet, through the server"),
                    }
                };
                let synthetic_progress = self
                    .rust()
                    .synthetic_transfer_progress
                    .get(&device.identity.device_id)
                    .filter(|(generation, _)| *generation == device.connection_generation)
                    .map(|(_, progress)| *progress);
                // Keys the phone declared for this connection; null while unknown.
                let vault_keys = self
                    .rust()
                    .devices
                    .as_ref()
                    .and_then(|devices| devices.peer_vault_keys(&device.identity.device_id))
                    .map(|keys| {
                        keys.iter()
                            .map(|bytes| bytes.iter().map(|byte| format!("{byte:02X}")).collect())
                            .collect::<Vec<String>>()
                    });
                serde_json::json!({
                    "route": route,
                    "routeLabel": route_label,
                    "addressFamily": match info.family {
                        kryptopass_devices::ConnectionFamily::Unknown => "unknown",
                        kryptopass_devices::ConnectionFamily::Ipv4 => "ipv4",
                        kryptopass_devices::ConnectionFamily::Ipv6 => "ipv6",
                        kryptopass_devices::ConnectionFamily::Mixed => "mixed",
                    },
                    "deviceId": id,
                    "connectionGeneration": device.connection_generation.to_string(),
                    "syntheticTransferPhase": synthetic_progress.map_or("unsupported", |progress| key_transfer::synthetic_transfer_phase_code(progress.phase)),
                    "keyTransferVersion": synthetic_progress.map_or(0, |progress| progress.version),
                    "keyTransferUnavailableReason": synthetic_progress.map_or(0, |progress| progress.peer_unavailable_reason),
                    "alias": alias,
                    "vaultKeys": vault_keys,
                    "displayName": name,
                    "isActive": self.rust().session_active && id == self.rust().active_device_id.to_string(),
                    "trust": "trusted",
                    "connection": match device.connection {
                        ConnectionState::Disconnected => "disconnected",
                        ConnectionState::Connecting => "connecting",
                        ConnectionState::Reconnecting => "reconnecting",
                        ConnectionState::Connected => "connected",
                        ConnectionState::Failed => "failed",
                    }
                })
            })
            .collect::<Vec<_>>();
        let value = serde_json::json!({"revision": snapshot.revision, "devices": devices});
        crate::vault_bus::set_devices(self.as_ref().bus_devices(snapshot));
        self.as_mut()
            .set_devices_snapshot(QString::from(value.to_string()));
        let active_routes: Vec<_> = snapshot
            .devices
            .iter()
            .filter(|device| device.connection == ConnectionState::Connected)
            .map(|device| device.connection_info)
            .collect();
        tracing::info!(
            connected_devices = active_routes.len(),
            active_routes = ?active_routes,
            "Device session state updated"
        );
    }
}

impl qobject::PeersController {
    /// The same list for `org.kryptopass.Vault.Devices` (level 1: no vault data).
    fn bus_devices(&self, snapshot: &DeviceDirectorySnapshot) -> Vec<kryptopass_bus::Device> {
        snapshot
            .devices
            .iter()
            .map(|device| {
                let id = device.identity.device_id.to_string();
                let alias = self
                    .rust()
                    .aliases
                    .get(&device.identity.device_id)
                    .cloned()
                    .unwrap_or_default();
                let connected = device.connection == ConnectionState::Connected;
                let route = match (connected, device.connection_info.route) {
                    (false, _) | (true, kryptopass_devices::ConnectionRoute::Unknown) => "none",
                    (true, kryptopass_devices::ConnectionRoute::Local) => "lan",
                    (
                        true,
                        kryptopass_devices::ConnectionRoute::Direct
                        | kryptopass_devices::ConnectionRoute::Turn,
                    ) => "internet",
                };
                kryptopass_bus::Device {
                    name: device_label(
                        &alias,
                        snapshot.peer_names.get(&device.identity.device_id),
                        &id,
                    ),
                    id,
                    route: route.to_owned(),
                    connected,
                    sync: if device.connection == ConnectionState::Failed {
                        "error"
                    } else {
                        "idle"
                    }
                    .to_owned(),
                    ..Default::default()
                }
            })
            .collect()
    }
}

/// The user's alias wins; the peer's own name comes next; the ID is the last resort.
pub(super) fn device_label(alias: &str, advertised: Option<&String>, id: &str) -> String {
    if !alias.is_empty() {
        return alias.to_owned();
    }
    advertised
        .filter(|name| !name.is_empty())
        .cloned()
        .unwrap_or_else(|| i18n!("Device %1", id[..12.min(id.len())].to_owned()))
}
