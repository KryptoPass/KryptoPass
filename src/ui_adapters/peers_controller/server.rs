//! The signaling server: one host for the relay and the TURN broker, saved with
//! the network settings and checked on request.

use super::*;
use kryptopass_i18n::i18n;

impl qobject::PeersController {
    /// Save `server` as the signaling server. An empty field restores the official one.
    pub fn configure_server(mut self: Pin<&mut Self>, server: QString) {
        if *self.busy() || self.rust().maintenance_busy || *self.server_checking() {
            return;
        }
        let input = server.to_string();
        let parsed = if input.trim().is_empty() {
            Ok(kryptopass_lan::SignalingServer::default())
        } else {
            kryptopass_lan::SignalingServer::parse(&input)
        };
        let Ok(parsed) = parsed else {
            self.as_mut().set_server_status(QString::from(i18n!(
                "Enter just the server name, such as signal.kryptopass.org."
            )));
            return;
        };
        let saved = peers_directory().and_then(|directory| {
            let mut settings = load_network_privacy_settings(&directory).map_err(|_| ())?;
            settings.server = parsed.clone();
            save_network_privacy_settings(&directory, &settings).map_err(|_| ())
        });
        if saved.is_err() {
            tracing::warn!("Signaling server not saved: network settings unavailable");
            self.as_mut().set_server_status(QString::from(i18n!(
                "The server could not be saved. Nothing changed."
            )));
            return;
        }
        tracing::info!(
            default = parsed == kryptopass_lan::SignalingServer::default(),
            "Signaling server saved"
        );
        self.as_mut()
            .set_signaling_server(QString::from(parsed.host()));
        self.as_mut().rust_mut().relay_origin = QString::from(parsed.relay_origin().as_str());
        self.as_mut().set_server_status(QString::default());
        if let Some(owner) = self.rust().resume_owner.as_ref() {
            owner.refresh_network_policy();
        }
        self.check_server();
    }

    /// Check the saved server's relay and whether its broker gives this device TURN.
    pub fn check_server(mut self: Pin<&mut Self>) {
        if *self.server_checking() {
            return;
        }
        let Ok(server) =
            kryptopass_lan::SignalingServer::parse(&self.signaling_server().to_string())
        else {
            return;
        };
        let Ok(directory) = peers_directory() else {
            return;
        };
        self.as_mut().set_server_checking(true);
        self.as_mut()
            .set_server_status(QString::from(i18n!("Checking the server…")));
        let thread = self.qt_thread();
        std::thread::spawn(move || {
            let result = (|| {
                if PeerHost::system_profile_needs_pairing(&directory).ok()? {
                    return None;
                }
                let runtime = tokio::runtime::Builder::new_current_thread()
                    .enable_all()
                    .build()
                    .ok()?;
                let host = PeerHost::open_existing_system_profile(&directory).ok()?;
                Some(runtime.block_on(host.check_signaling_server(&server)))
            })();
            let _ = thread.queue(move |mut object| {
                object.as_mut().set_server_checking(false);
                object
                    .as_mut()
                    .set_server_status(QString::from(server_check_text(result)));
            });
        });
    }
}

fn server_check_text(
    result: Option<Result<kryptopass_lan::ServerCheck, kryptopass_peers::PeerError>>,
) -> String {
    use kryptopass_lan::TurnCheck;
    use kryptopass_peers::PeerError;
    let check = match result {
        Some(Ok(check)) => check,
        Some(Err(PeerError::NetworkPrivacyBlocked(reason))) => {
            tracing::info!(%reason, "Signaling server not checked");
            return match reason {
                NetworkPolicyError::VpnInactive => i18n!("Connect your VPN to check the server."),
                NetworkPolicyError::VpnUnverifiable => {
                    i18n!("Could not check the server: cannot check for a VPN.")
                }
                _ => i18n!("Could not check the server. Check that you are online and try again."),
            };
        }
        Some(Err(_)) | None => {
            return i18n!(
                "Could not check the server. If you have not paired a device yet, pair one first."
            );
        }
    };
    match (check.relay, check.turn) {
        (true, TurnCheck::Available) => i18n!("Server available"),
        (true, TurnCheck::NotAuthorized) => {
            i18n!(
                "The server responds but has not authorized this computer. Internet connections may fail on some networks."
            )
        }
        (true, TurnCheck::Unavailable) => i18n!(
            "The server responds but cannot relay right now. Internet connections may fail on some networks."
        ),
        (false, _) => i18n!(
            "The server is not responding, so Internet connections will not work. Check its name and your connection."
        ),
    }
}
