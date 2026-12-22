//! Network settings: the two VPN switches, the LAN interface (Advanced) and,
//! in debug builds, relay-only and the emulator. LAN and Internet are chosen
//! automatically; nothing here picks a carrier.

use super::*;
use kryptopass_i18n::i18n;

/// One line for the window: what LAN and the Internet will do right now,
/// or the concrete reason one of them will not be used.
fn network_summary(policy: NetworkPrivacyPolicy, lan_addresses: usize, chosen: bool) -> String {
    // Fresh guards: the summary must not pin a route generation.
    let lan = match NetworkPolicyGuard::new(policy).preflight(NetworkUse::Lan) {
        Ok(()) if lan_addresses == 0 && chosen => i18n!("Chosen network not connected"),
        Ok(()) if lan_addresses == 0 => i18n!("No local network"),
        Ok(()) => i18n!("Local network"),
        Err(NetworkPolicyError::LanOffWithVpn) => i18n!("Local network paused by VPN"),
        Err(NetworkPolicyError::RelayRequired) => i18n!("LAN off (relay only)"),
        Err(_) => i18n!("Local network unavailable"),
    };
    let guard = NetworkPolicyGuard::new(policy);
    let internet = match guard.preflight(NetworkUse::Internet) {
        Ok(()) if guard.vpn_status() == VpnStatus::Active => i18n!("Internet through VPN"),
        Ok(()) => i18n!("Internet"),
        Err(NetworkPolicyError::VpnInactive) => i18n!("Internet paused: connect your VPN"),
        Err(NetworkPolicyError::VpnUnverifiable) => i18n!("Internet paused: cannot check the VPN"),
        Err(_) => i18n!("Internet unavailable"),
    };
    format!("{lan} · {internet}")
}

impl qobject::PeersController {
    /// Reload the saved settings, the interface list and the summary line.
    pub fn load_network_addresses(mut self: Pin<&mut Self>) {
        if *self.busy() {
            return;
        }
        let settings = match peers_directory()
            .map_err(|_| ())
            .and_then(|directory| load_network_privacy_settings(&directory).map_err(|_| ()))
        {
            Ok(settings) => settings,
            Err(()) => {
                tracing::warn!("Network settings unreadable; connections blocked");
                self.as_mut()
                    .set_status_code(QString::from("network_policy_blocked"));
                self.as_mut().set_status(QString::from(
                    i18n!("Could not read the network settings, so nothing will connect. Check “Internet only through a VPN”, then change an option to save again."),
                ));
                return;
            }
        };
        let loaded_policy_changed = settings.policy
            != (NetworkPrivacyPolicy {
                vpn_only: self.rust().vpn_only,
                lan_with_vpn: self.rust().lan_with_vpn,
                relay_only: self.rust().relay_only,
            });
        if loaded_policy_changed {
            if let Some(guard) = self.as_mut().rust_mut().active_network_guard.as_ref() {
                guard.invalidate();
            }
            if let Some(owner) = self.rust().resume_owner.as_ref() {
                owner.refresh_network_policy();
            }
        }
        self.as_mut().set_vpn_only(settings.policy.vpn_only);
        self.as_mut().set_lan_with_vpn(settings.policy.lan_with_vpn);
        self.as_mut().set_relay_only(settings.policy.relay_only);
        self.as_mut()
            .set_signaling_server(QString::from(settings.server.host()));
        self.as_mut().rust_mut().relay_origin =
            QString::from(settings.server.relay_origin().as_str());

        let interfaces = kryptopass_net::offer_interfaces().unwrap_or_default();
        let mut names: Vec<String> = interfaces
            .iter()
            .map(|interface| interface.name.clone())
            .collect();
        let mut display = QStringList::default();
        display.append(QString::from(i18n!("All")));
        for interface in &interfaces {
            use kryptopass_net::OfferInterfaceKind;
            let kind = match interface.kind {
                OfferInterfaceKind::Hardware => i18n!("network"),
                OfferInterfaceKind::Tunnel => i18n!("VPN"),
                OfferInterfaceKind::Virtual => i18n!("virtual"),
            };
            let addresses = interface
                .addresses
                .iter()
                .map(ToString::to_string)
                .collect::<Vec<_>>()
                .join(", ");
            display.append(QString::from(format!(
                "{} ({kind}) — {addresses}",
                interface.name
            )));
        }
        // Keep a saved interface that is gone now, so the choice is not lost.
        if let Some(saved) = settings.lan_interface.as_ref() {
            if !names.contains(saved) {
                display.append(QString::from(i18n!("%1 — not connected", saved.clone(),)));
                names.push(saved.clone());
            }
        }
        let index = settings
            .lan_interface
            .as_ref()
            .and_then(|saved| names.iter().position(|name| name == saved))
            .map_or(0, |position| position + 1);
        tracing::info!(
            interfaces = interfaces.len(),
            chosen = settings.lan_interface.is_some(),
            vpn_only = settings.policy.vpn_only,
            lan_with_vpn = settings.policy.lan_with_vpn,
            relay_only = settings.policy.relay_only,
            "Network settings loaded"
        );
        self.as_mut().rust_mut().lan_interface_names = names;
        self.as_mut().set_lan_interfaces(display);
        self.as_mut()
            .set_lan_interface_index(i32::try_from(index).unwrap_or(0));
        self.as_mut()
            .refresh_network_summary(settings.policy, settings.lan_interface.as_deref());
    }

    fn refresh_network_summary(
        mut self: Pin<&mut Self>,
        policy: NetworkPrivacyPolicy,
        interface: Option<&str>,
    ) {
        let addresses = kryptopass_net::listen_addresses(interface).len();
        let summary = network_summary(policy, addresses, interface.is_some());
        self.as_mut().set_network_summary(QString::from(summary));
    }

    /// Advanced: listen and offer on every interface (index 0) or one.
    pub fn configure_lan_interface(mut self: Pin<&mut Self>, index: i32) {
        self.as_mut().cancel_synthetic_key_transfer_operation();
        if *self.busy() || self.rust().maintenance_busy {
            return;
        }
        let interface = match usize::try_from(index) {
            Ok(0) => None,
            Ok(position) => {
                let Some(name) = self.rust().lan_interface_names.get(position - 1).cloned() else {
                    return;
                };
                Some(name)
            }
            Err(_) => return,
        };
        let saved = peers_directory().and_then(|directory| {
            let mut settings = load_network_privacy_settings(&directory).map_err(|_| ())?;
            settings.lan_interface.clone_from(&interface);
            save_network_privacy_settings(&directory, &settings).map_err(|_| ())?;
            Ok(settings.policy)
        });
        let Ok(policy) = saved else {
            tracing::warn!("LAN interface not saved");
            self.as_mut()
                .set_status_code(QString::from("network_policy_blocked"));
            self.as_mut().set_status(QString::from(i18n!(
                "Could not save the chosen network. Nothing changed."
            )));
            return;
        };
        tracing::info!(chosen = interface.is_some(), "LAN interface saved");
        self.as_mut().set_lan_interface_index(index);
        self.as_mut()
            .refresh_network_summary(policy, interface.as_deref());
        if let Some(owner) = self.rust().resume_owner.as_ref() {
            owner.refresh_network_policy();
        }
    }

    /// Debug builds only: pair with an Android emulator on this computer.
    pub fn configure_emulator(mut self: Pin<&mut Self>, enabled: bool) {
        if *self.busy() {
            return;
        }
        let enabled = enabled && cfg!(debug_assertions);
        tracing::info!(enabled, "Emulator mode");
        self.as_mut().set_emulator_mode(enabled);
    }

    pub fn configure_privacy(
        mut self: Pin<&mut Self>,
        vpn_only: bool,
        lan_with_vpn: bool,
        relay_only: bool,
    ) {
        self.as_mut().cancel_synthetic_key_transfer_operation();
        if self.rust().maintenance_busy {
            return;
        }
        let policy = NetworkPrivacyPolicy {
            vpn_only,
            lan_with_vpn,
            relay_only: relay_only && cfg!(debug_assertions),
        };
        let directory = match peers_directory() {
            Ok(directory) => directory,
            Err(()) => {
                tracing::warn!("Network switches not saved: profile directory unavailable");
                self.as_mut()
                    .set_status_code(QString::from("network_policy_blocked"));
                self.as_mut().set_status(QString::from(i18n!(
                    "Could not save the network settings. Nothing changed."
                )));
                return;
            }
        };
        // Keep the saved server and interface; an unreadable file starts over
        // from the defaults.
        let loaded = load_network_privacy_settings(&directory);
        let recovered = loaded.is_err();
        let stored = loaded.unwrap_or_default();
        let lan_interface = stored.lan_interface.clone();
        if save_network_privacy_settings(
            &directory,
            &NetworkPrivacySettings {
                policy,
                lan_interface: stored.lan_interface,
                server: stored.server,
            },
        )
        .is_err()
        {
            tracing::warn!("Network switches not saved: storage error");
            self.as_mut()
                .set_status_code(QString::from("network_policy_blocked"));
            self.as_mut().set_status(QString::from(i18n!(
                "Could not save the network settings. Nothing changed."
            )));
            return;
        }
        tracing::info!(
            vpn_only,
            lan_with_vpn,
            relay_only = policy.relay_only,
            recovered,
            "Network switches saved"
        );

        // Invalidate the guard shared by the pending pairing and its active
        // WebRTC transport. Its monitor closes locally without a route fallback.
        if let Some(guard) = self.as_mut().rust_mut().active_network_guard.take() {
            guard.invalidate();
        }
        self.as_mut().set_vpn_only(policy.vpn_only);
        self.as_mut().set_lan_with_vpn(policy.lan_with_vpn);
        self.as_mut().set_relay_only(policy.relay_only);
        self.as_mut()
            .refresh_network_summary(policy, lan_interface.as_deref());
        if let Some(owner) = self.rust().resume_owner.as_ref() {
            owner.refresh_network_policy();
        }
        if self.rust().busy || self.rust().session_active {
            self.as_mut()
                .set_status_code(QString::from("network_policy_changed"));
            self.as_mut().set_status(QString::from(i18n!(
                "Connection closed because the network settings changed."
            )));
        } else if recovered {
            // The settings can be read again, so the error about them is over.
            self.as_mut().set_status_code(QString::from("idle"));
            self.as_mut().set_status(QString::default());
        }
        if recovered {
            self.as_mut().load_network_addresses();
            self.as_mut().set_server_status(QString::from(i18n!(
                "The server and the chosen local network went back to their defaults. Check both."
            )));
        }
    }
}
