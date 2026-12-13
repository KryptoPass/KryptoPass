//! Network settings: the two VPN switches, the LAN interface (Advanced) and,
//! in debug builds, relay-only and the emulator. LAN and Internet are chosen
//! automatically; nothing here picks a carrier.

use super::*;

/// VPN state for QML: 0 no VPN needed, 1 unverifiable, 2 active, 3 inactive.
fn vpn_status_code(policy: NetworkPrivacyPolicy) -> i32 {
    match NetworkPolicyGuard::new(policy).vpn_status() {
        VpnStatus::NotRequired => 0,
        VpnStatus::Unverifiable => 1,
        VpnStatus::Active => 2,
        VpnStatus::Inactive => 3,
    }
}

/// One line for the window: what LAN and the Internet will do right now,
/// or the concrete reason one of them will not be used.
fn network_summary(policy: NetworkPrivacyPolicy, lan_addresses: usize, chosen: bool) -> String {
    use crate::i18n::{tr, trf};
    // Fresh guards: the summary must not pin a route generation.
    let lan = match NetworkPolicyGuard::new(policy).preflight(NetworkUse::Lan) {
        Ok(()) if lan_addresses == 0 && chosen => tr("Chosen interface without address"),
        Ok(()) if lan_addresses == 0 => tr("No local network"),
        Ok(()) => trf("LAN on %1 addresses", &[lan_addresses.to_string()]),
        Err(NetworkPolicyError::LanOffWithVpn) => tr("LAN off with VPN"),
        Err(NetworkPolicyError::RelayRequired) => tr("LAN off (relay only)"),
        Err(_) => tr("LAN unavailable"),
    };
    let guard = NetworkPolicyGuard::new(policy);
    let internet = match guard.preflight(NetworkUse::Internet) {
        Ok(()) if guard.vpn_status() == VpnStatus::Active => tr("Internet through VPN"),
        Ok(()) => tr("Internet"),
        Err(NetworkPolicyError::VpnInactive) => tr("Internet paused: no VPN"),
        Err(NetworkPolicyError::VpnUnverifiable) => tr("Internet paused: VPN not verifiable"),
        Err(_) => tr("Internet unavailable"),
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
                self.as_mut()
                    .set_status_code(QString::from("network_policy_blocked"));
                self.as_mut().set_status(QString::from(
                    crate::i18n::tr_noop("The network privacy policy could not be read. Recovery connections are blocked until the settings are repaired."),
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
        self.as_mut()
            .set_relay_origin(QString::from(settings.server.relay_origin().as_str()));
        self.as_mut()
            .set_vpn_status(vpn_status_code(settings.policy));

        let interfaces = kryptopass_net::offer_interfaces().unwrap_or_default();
        let mut names: Vec<String> = interfaces
            .iter()
            .map(|interface| interface.name.clone())
            .collect();
        let mut display = QStringList::default();
        display.append(QString::from(crate::i18n::tr("All")));
        for interface in &interfaces {
            use kryptopass_net::OfferInterfaceKind;
            let kind = match interface.kind {
                OfferInterfaceKind::Hardware => crate::i18n::tr("network"),
                OfferInterfaceKind::Tunnel => crate::i18n::tr("VPN"),
                OfferInterfaceKind::Virtual => crate::i18n::tr("virtual"),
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
                display.append(QString::from(crate::i18n::trf(
                    "%1 (not connected)",
                    std::slice::from_ref(saved),
                )));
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
            self.as_mut()
                .set_status_code(QString::from("network_policy_blocked"));
            self.as_mut().set_status(QString::from(crate::i18n::tr_noop(
                "The LAN interface could not be saved. No changes were applied.",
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
                self.as_mut()
                    .set_status_code(QString::from("network_policy_blocked"));
                self.as_mut().set_status(QString::from(crate::i18n::tr_noop(
                    "The network policy file could not be located. No changes were applied.",
                )));
                return;
            }
        };
        // Keep the saved server and interface; an unreadable file starts over
        // from the defaults.
        let stored = load_network_privacy_settings(&directory).unwrap_or_default();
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
            self.as_mut()
                .set_status_code(QString::from("network_policy_blocked"));
            self.as_mut().set_status(QString::from(crate::i18n::tr_noop(
                "The network policy could not be saved. No changes were applied.",
            )));
            return;
        }
        tracing::info!(
            vpn_only,
            lan_with_vpn,
            relay_only = policy.relay_only,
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
        self.as_mut().set_vpn_status(vpn_status_code(policy));
        self.as_mut()
            .refresh_network_summary(policy, lan_interface.as_deref());
        if let Some(owner) = self.rust().resume_owner.as_ref() {
            owner.refresh_network_policy();
        }
        if self.rust().busy || self.rust().session_active {
            self.as_mut()
                .set_status_code(QString::from("network_policy_changed"));
            self.as_mut().set_status(QString::from(
                crate::i18n::tr_noop("The network policy changed. The operation is being closed and its previous route will not be reused."),
            ));
        }
    }
}
