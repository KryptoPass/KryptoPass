//! Pairing and reconnecting: what the UI thread checks and prepares before a
//! session worker starts, and the local decisions on a running one.

use super::*;
use kryptopass_i18n::i18n;

mod worker;

use worker::PairingJob;

impl qobject::PeersController {
    pub fn start_pairing(self: Pin<&mut Self>) {
        self.start(false);
    }

    pub fn start_reconnect(mut self: Pin<&mut Self>) {
        if !*self.emulator_mode() {
            self.as_mut().start_durable_reconnect();
        } else {
            // The emulator's TCP harness has no recovery listener; the reconnection starts here.
            self.start(true);
        }
    }

    /// Makes the recovery listener ready for the selected device; the phone
    /// then reconnects on its own.
    fn start_durable_reconnect(mut self: Pin<&mut Self>) {
        if self.worker_draining()
            || *self.busy()
            || self.rust().active.is_some()
            || *self.session_active()
            || self.rust().maintenance_busy
        {
            return;
        }
        let Some(expected) = self.rust().selected_peer() else {
            return;
        };
        let Some(owner) = self.as_mut().require_resume_owner() else {
            return;
        };

        self.as_mut().rust_mut().generation = self.rust().generation.wrapping_add(1);
        let generation = self.rust().generation;
        self.as_mut().set_busy(true);
        self.as_mut().clear_pairing_display();
        self.as_mut()
            .show("preparing_reconnect", i18n!("Preparing to reconnect…"));

        let thread = self.qt_thread();
        std::thread::spawn(move || {
            let result = allow_reconnect(&owner, expected);
            if let Err(error) = &result {
                tracing::warn!(reason = error_code(error), "Reconnection not prepared");
            }
            let _ = thread.queue(move |mut object| {
                if object.rust().generation != generation {
                    return;
                }
                object.as_mut().set_busy(false);
                let (code, text) = match result {
                    Ok(()) => (
                        "resume_ready",
                        i18n!("Open KryptoPass on your phone. If it does not connect, select “Reconnect”."),
                    ),
                    Err(kryptopass_peers::PeerError::Authentication) => (
                        "peer_not_authorized",
                        i18n!("This device is no longer paired. Pair it again."),
                    ),
                    Err(kryptopass_peers::PeerError::Link) => (
                        "lan_error",
                        i18n!("Could not prepare reconnection. Check the network and try again."),
                    ),
                    Err(_) => (
                        "profile_error",
                        i18n!("Could not load your devices."),
                    ),
                };
                object.show(code, text);
            });
        });
    }

    /// Pairs a new device, or reconnects the selected one over the explicit flow.
    fn start(mut self: Pin<&mut Self>, reconnect: bool) {
        if self.worker_draining() || *self.busy() || self.rust().active.is_some() {
            return;
        }
        let Some((directory, guard)) = self.as_mut().network_policy_guard() else {
            return;
        };
        self.as_mut().rust_mut().active_network_guard = Some(guard.clone());
        let Some(owner) = self.as_mut().require_resume_owner() else {
            return;
        };
        owner.refresh_network_policy();
        let expected = if reconnect {
            self.rust().selected_peer()
        } else {
            None
        };
        if reconnect && expected.is_none() {
            return;
        }
        if let Some(peer) = expected {
            // A local reconnect action explicitly clears a prior local-disconnect block.
            owner.allow_peer(peer.device_id);
        }
        let Some(network) = self.as_mut().select_network() else {
            return;
        };

        let (cancel, cancelled) = watch::channel(false);
        let completed = Arc::new(AtomicBool::new(false));
        let worker_completed = completed.clone();
        let (decision, decisions) = oneshot::channel();
        let renegotiate = Arc::new(tokio::sync::Notify::new());
        self.as_mut().rust_mut().active = None;
        self.as_mut().rust_mut().generation = self.rust().generation.wrapping_add(1);
        self.as_mut().rust_mut().pending = Some(PendingOperation {
            cancel,
            renegotiate: renegotiate.clone(),
            decision: Some(decision),
            completed,
        });
        self.as_mut().set_busy(true);
        self.as_mut().set_awaiting(false);
        self.as_mut().clear_pairing_display();
        self.as_mut()
            .show("connecting", i18n!("Preparing to pair…"));

        let job = PairingJob {
            reconnect,
            directory,
            expected,
            network,
            guard,
            owner,
            cancelled,
            renegotiate,
            generation: self.rust().generation,
            thread: self.qt_thread(),
        };
        std::thread::spawn(move || {
            let _completed = WorkerCompletion(worker_completed);
            job.run(decisions);
        });
    }

    /// A cancelled worker that has not finished yet still owns the profile.
    fn worker_draining(&self) -> bool {
        self.rust()
            .draining_worker
            .as_ref()
            .is_some_and(|done| !done.load(Ordering::Acquire))
    }

    /// The profile directory and a guard for its stored network policy, or
    /// `None` after telling the user why no connection was started.
    fn network_policy_guard(mut self: Pin<&mut Self>) -> Option<(PathBuf, NetworkPolicyGuard)> {
        let Ok(directory) = peers_directory() else {
            tracing::warn!("Not connected: profile directory unavailable");
            self.show(
                "network_policy_blocked",
                i18n!("Could not read the network settings, so nothing was connected."),
            );
            return None;
        };
        let Ok(stored) = load_network_privacy_settings(&directory) else {
            tracing::warn!("Not connected: network settings unreadable");
            self.show(
                "network_policy_blocked",
                i18n!("Could not read the network settings, so nothing was connected."),
            );
            return None;
        };
        if save_network_privacy_settings(&directory, &stored).is_err() {
            tracing::warn!("Not connected: network settings not saved");
            self.as_mut().show(
                "network_policy_blocked",
                i18n!("Could not save the network settings, so nothing was connected."),
            );
            return None;
        }
        Some((directory, NetworkPolicyGuard::new(stored.policy)))
    }

    fn require_resume_owner(mut self: Pin<&mut Self>) -> Option<ResumeProcessOwner> {
        self.as_mut().start_resume_owner();
        let owner = self.rust().resume_owner.clone();
        if owner.is_none() {
            tracing::warn!("Recovery listener not started");
            self.show("profile_error", i18n!("Could not prepare reconnection."));
        }
        owner
    }

    /// The routes the invitation offers: the LAN (every interface, or the
    /// one chosen in Advanced) and the Internet, each when the switches allow
    /// it now. `None` after telling the user why neither can be used.
    fn select_network(self: Pin<&mut Self>) -> Option<PeerNetwork> {
        if self.rust().emulator_mode && cfg!(debug_assertions) {
            tracing::info!("Pairing carrier selected: emulator");
            return Some(PeerNetwork::EmulatorLoopback);
        }
        let stored = peers_directory()
            .ok()
            .and_then(|directory| load_network_privacy_settings(&directory).ok())
            .unwrap_or_default();
        // Fresh guards only ask what the switches allow now; the operation
        // pins its own route generation later.
        let lan = NetworkPolicyGuard::new(stored.policy).preflight(NetworkUse::Lan);
        let internet = NetworkPolicyGuard::new(stored.policy).preflight(NetworkUse::Internet);
        let lan_bind_ips = if lan.is_ok() {
            kryptopass_net::listen_addresses(stored.lan_interface.as_deref())
        } else {
            Vec::new()
        };
        tracing::info!(
            lan_allowed = lan.is_ok(),
            lan_addresses = lan_bind_ips.len(),
            chosen_interface = stored.lan_interface.is_some(),
            internet_allowed = internet.is_ok(),
            "Pairing carrier selected"
        );
        let relay = self.rust().relay_origin.to_string();
        let network = match (lan_bind_ips.is_empty(), internet) {
            // One invitation with both routes: the phone tries LAN, then the relay.
            (false, Ok(())) => PeerNetwork::auto(lan_bind_ips, relay.trim()).ok(),
            (true, Ok(())) => PeerNetwork::internet(relay.trim()).ok(),
            (false, Err(_)) => Some(PeerNetwork::Lan {
                bind_ips: lan_bind_ips,
            }),
            (true, Err(error)) => {
                let message =
                    error_status(&kryptopass_peers::PeerError::NetworkPrivacyBlocked(error));
                self.show("network_policy_blocked", message);
                return None;
            }
        };
        if network.is_none() {
            tracing::warn!("Pairing route not prepared: connection server not usable");
            self.show(
                "network_error",
                i18n!("Could not use the connection server. Check it in Connection Options."),
            );
        }
        network
    }

    pub(super) fn show(mut self: Pin<&mut Self>, code: impl Into<String>, text: impl Into<String>) {
        let code = code.into();
        let text = text.into();
        self.as_mut().set_status_code(QString::from(code.as_str()));
        self.as_mut().set_status(QString::from(text.as_str()));
    }

    fn clear_pairing_display(mut self: Pin<&mut Self>) {
        self.as_mut().set_bootstrap(QString::default());
        self.as_mut().set_sas_emojis(QString::from("[]"));
    }

    pub fn decide(mut self: Pin<&mut Self>, accepted: bool) {
        if !*self.awaiting() {
            return;
        }
        self.as_mut().set_awaiting(false);
        if let Some(operation) = self.as_mut().rust_mut().pending.as_mut() {
            if let Some(decision) = operation.decision.take() {
                let _ = decision.send(if accepted {
                    LocalDecision::Approve
                } else {
                    LocalDecision::Reject
                });
            }
        }
        self.as_mut().set_status(QString::from(if accepted {
            // The window says where to confirm.
            String::new()
        } else {
            i18n!("Pairing rejected.")
        }));
        self.as_mut().set_status_code(QString::from(if accepted {
            "confirming"
        } else {
            "rejected"
        }));
    }

    pub fn cancel(mut self: Pin<&mut Self>) {
        if self.rust().maintenance_busy {
            return;
        }
        self.as_mut().cancel_synthetic_key_transfer_operation();
        self.as_mut().disconnect_device();
        if let Some(operation) = self.as_mut().rust_mut().pending.take() {
            let _ = operation.cancel.send(true);
            self.as_mut().rust_mut().draining_worker = Some(operation.completed.clone());
            let generation = self.rust().generation.wrapping_add(1);
            self.as_mut().rust_mut().generation = generation;
            self.as_mut().set_busy(false);
            self.as_mut().set_status_code(QString::from("cancelled"));
            self.as_mut().set_status(QString::from(i18n!("Canceled")));
        }
        self.as_mut().set_awaiting(false);
        self.as_mut().set_bootstrap(QString::default());
        self.as_mut().set_sas_emojis(QString::from("[]"));
    }

    pub(super) fn set_bootstrap(mut self: Pin<&mut Self>, value: QString) {
        if self.rust().bootstrap == value {
            return;
        }
        let source = if value.is_empty() {
            QString::default()
        } else {
            crate::ui_adapters::secret_qr::source(&value.to_string())
                .map(|source| QString::from(source.as_str()))
                .unwrap_or_default()
        };
        self.as_mut().set_bootstrap_qr(source);
        self.as_mut().rust_mut().bootstrap = value;
        self.as_mut().bootstrap_changed();
    }
}

/// Checks, off the UI thread, that `expected` is still trusted and the LAN
/// listener is up, then lifts this Desktop's own block on it.
fn allow_reconnect(
    owner: &ResumeProcessOwner,
    expected: PublicIdentity,
) -> Result<(), kryptopass_peers::PeerError> {
    let runtime = tokio::runtime::Builder::new_current_thread()
        .enable_all()
        .build()
        .map_err(|_| kryptopass_peers::PeerError::Link)?;
    let ready = runtime.block_on(owner.refresh_trust())?;
    if !ready.trusted_peers.contains(&expected) {
        return Err(kryptopass_peers::PeerError::Authentication);
    }
    if ready.reconnect_port == 0 {
        return Err(kryptopass_peers::PeerError::Link);
    }
    // This is an explicit local reconnect action. It only clears
    // Desktop's disconnect suppression; Android still decides
    // whether its own disabled intent permits reconnecting.
    owner.allow_peer(expected.device_id);
    Ok(())
}
