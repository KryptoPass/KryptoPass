//! The signaling server: one host for the relay and the TURN broker, saved with
//! the network settings and checked on request.

use super::*;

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
            self.as_mut()
                .set_server_status(QString::from(crate::i18n::tr_noop(
                    "Enter a server name such as signal.kryptopass.org, without a path.",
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
            self.as_mut()
                .set_server_status(QString::from(crate::i18n::tr_noop(
                    "The server could not be saved. Nothing changed.",
                )));
            return;
        }
        tracing::info!(
            default = parsed == kryptopass_lan::SignalingServer::default(),
            "Signaling server saved"
        );
        self.as_mut()
            .set_signaling_server(QString::from(parsed.host()));
        self.as_mut()
            .set_relay_origin(QString::from(parsed.relay_origin().as_str()));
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
            .set_server_status(QString::from(crate::i18n::tr_noop("Checking the server…")));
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

fn server_check_text(result: Option<kryptopass_lan::ServerCheck>) -> &'static str {
    use kryptopass_lan::TurnCheck;
    let Some(check) = result else {
        return crate::i18n::tr_noop(
            "Pair a device first: the check signs with this computer's identity.",
        );
    };
    match (check.relay, check.turn) {
        (true, TurnCheck::Available) => crate::i18n::tr_noop("Server OK · TURN available"),
        (true, TurnCheck::NotAuthorized) => crate::i18n::tr_noop(
            "Server OK · TURN: this computer is not on the server's access list",
        ),
        (true, TurnCheck::Unavailable) => crate::i18n::tr_noop("Server OK · TURN unavailable"),
        (false, _) => crate::i18n::tr_noop("The server does not answer"),
    }
}
