//! Receiving an OpenPGP identity from a paired device, reviewed before import.

use super::*;
use kryptopass_i18n::i18n;

/// Secret-free UI state of the phone → Desktop vault-identity transfer.
pub(super) struct InboundTransferUi {
    peer: DeviceId,
    generation: u64,
    transfer_id: [u8; 16],
    fingerprint: [u8; 20],
    device_name: String,
    assessment: Option<crate::ui_adapters::synthetic_key_transfer::InboundAssessment>,
    phase: &'static str,
    received: u64,
    total: u64,
    message: String,
    error: bool,
    decision_sent: bool,
    import_started: bool,
    /// The import thread checked the key: it is in GnuPG whatever the session says next.
    imported: bool,
    /// The import thread already reported why it failed; the session cannot be more precise.
    settled: bool,
    dismissed: bool,
}

impl InboundTransferUi {
    fn finished(&self) -> bool {
        matches!(
            self.phase,
            "complete" | "rejected" | "cancelled" | "expired" | "failed"
        )
    }

    /// Ends the operation. Once the import started, the key may stay in GnuPG
    /// even if the session ended, so the message must not claim otherwise.
    fn end(&mut self, phase: &'static str, reason: EndReason) {
        if self.phase == phase || self.settled {
            return;
        }
        self.phase = phase;
        self.error = true;
        self.message = if self.imported {
            self.error = false;
            i18n!("The key was imported into GnuPG, but the phone got no confirmation.")
        } else {
            reason.message(self.import_started)
        };
    }
}

/// Why a transfer ended before it was complete.
#[derive(Clone, Copy)]
enum EndReason {
    Cancelled,
    Expired,
    Incomplete,
    Damaged,
    Interrupted,
    Disconnected,
    Unknown,
}

impl EndReason {
    fn message(self, import_started: bool) -> String {
        match (self, import_started) {
            (Self::Cancelled, false) => i18n!("The phone canceled. Nothing was imported."),
            (Self::Cancelled, true) => {
                i18n!("The phone canceled. The key may already be in GnuPG; check it in Keys.")
            }
            (Self::Expired, false) => i18n!("Time ran out. Nothing was imported."),
            (Self::Expired, true) => {
                i18n!("Time ran out. The key may already be in GnuPG; check it in Keys.")
            }
            (Self::Incomplete, false) => i18n!(
                "The key arrived incomplete. Nothing was imported. Send it again from the phone."
            ),
            (Self::Damaged, false) => i18n!(
                "The key arrived damaged. Nothing was imported. Send it again from the phone."
            ),
            (Self::Interrupted, false) => {
                i18n!("The phone stopped the transfer. Nothing was imported.")
            }
            (Self::Interrupted, true) => i18n!(
                "The phone stopped the transfer. The key may already be in GnuPG; check it in Keys."
            ),
            (Self::Disconnected, false) => i18n!("Connection lost. Nothing was imported."),
            (Self::Disconnected, true) => {
                i18n!("Connection lost. The key may already be in GnuPG; check it in Keys.")
            }
            (Self::Unknown, false) => {
                i18n!("The key could not be received. Send it again from the phone.")
            }
            (Self::Incomplete | Self::Damaged | Self::Unknown, true) => {
                i18n!("The key could not be checked. It may already be in GnuPG; check it in Keys.")
            }
        }
    }
}

/// Resolves the scoped capability of the exact session generation and runs
/// `action` with it on the calling worker thread.
fn with_inbound_control<R>(
    owner: &ResumeProcessOwner,
    peer: DeviceId,
    generation: u64,
    action: impl FnOnce(kryptopass_devices::SyntheticTransferControl) -> R,
) -> Option<R> {
    let runtime = tokio::runtime::Builder::new_current_thread()
        .enable_all()
        .build()
        .ok()?;
    let control = runtime.block_on(owner.synthetic_transfer_control(peer, generation))?;
    Some(action(control))
}

fn grouped_fingerprint(hex: &str) -> String {
    hex.as_bytes()
        .chunks(4)
        .map(|group| std::str::from_utf8(group).unwrap_or_default())
        .collect::<Vec<_>>()
        .join(" ")
}

/// The phone did not get the answer, so nothing else will arrive for this offer.
fn fail_undelivered_decision(ui: &mut InboundTransferUi) {
    if ui.finished() {
        return;
    }
    ui.phase = "failed";
    ui.error = true;
    ui.message = i18n!("Your answer could not be sent. Send the key again from the phone.");
}

impl qobject::PeersController {
    /// Accepts the inbound vault identity after reviewing sender and fingerprint.
    pub fn accept_inbound_key_transfer(self: Pin<&mut Self>) {
        self.decide_inbound_key_transfer(true);
    }

    /// Declines the inbound offer; nothing is received or imported.
    pub fn reject_inbound_key_transfer(self: Pin<&mut Self>) {
        self.decide_inbound_key_transfer(false);
    }

    /// Hides a finished operation; an undecided offer is rejected instead.
    pub fn dismiss_inbound_key_transfer(mut self: Pin<&mut Self>) {
        let waiting = self.rust().inbound_transfer.as_ref().is_some_and(|ui| {
            matches!(ui.phase, "assessing" | "waiting_decision") && !ui.decision_sent
        });
        if waiting {
            self.as_mut().decide_inbound_key_transfer(false);
            return;
        }
        let active = self.rust().inbound_transfer.as_ref().is_some_and(|ui| {
            matches!(
                ui.phase,
                "receiving" | "importing" | "verifying" | "confirming"
            )
        });
        if active {
            return;
        }
        if let Some(ui) = self.as_mut().rust_mut().inbound_transfer.as_mut() {
            ui.dismissed = true;
        }
        self.as_mut().publish_inbound_key_transfer();
    }

    pub(super) fn track_inbound_key_transfer(
        mut self: Pin<&mut Self>,
        transfers: &BTreeMap<DeviceId, (u64, kryptopass_devices::SyntheticTransferProgress)>,
    ) {
        use kryptopass_devices::{InboundTransferFailure, InboundTransferPhase};

        let mut changed = false;
        for (peer, (generation, progress)) in transfers {
            let Some(inbound) = progress.inbound else {
                continue;
            };
            let known = self.rust().inbound_transfer.as_ref().is_some_and(|ui| {
                ui.peer == *peer
                    && ui.generation == *generation
                    && ui.transfer_id == inbound.transfer_id
            });
            if !known {
                if inbound.phase != InboundTransferPhase::AwaitingDecision {
                    continue;
                }
                let id = peer.to_string();
                let advertised = self
                    .rust()
                    .devices
                    .as_ref()
                    .and_then(|devices| devices.snapshot().peer_names.get(peer).cloned());
                let device_name = super::devices::device_label(
                    self.rust().aliases.get(peer).map_or("", String::as_str),
                    advertised.as_ref(),
                    &id,
                );
                tracing::info!(
                    total_size = inbound.total_size,
                    "Inbound key transfer: offer shown to the user, assessing"
                );
                self.as_mut().rust_mut().inbound_transfer = Some(InboundTransferUi {
                    peer: *peer,
                    generation: *generation,
                    transfer_id: inbound.transfer_id,
                    fingerprint: inbound.fingerprint,
                    device_name,
                    assessment: None,
                    phase: "assessing",
                    received: 0,
                    total: inbound.total_size,
                    message: String::new(),
                    error: false,
                    decision_sent: false,
                    import_started: false,
                    imported: false,
                    settled: false,
                    dismissed: false,
                });
                self.as_mut().spawn_inbound_assessment();
                changed = true;
            }
            let mut start_import = false;
            if let Some(ui) = self.as_mut().rust_mut().inbound_transfer.as_mut() {
                if ui.peer != *peer {
                    continue;
                }
                if ui.generation != *generation {
                    // The session of this offer is gone and will report nothing else.
                    if !ui.finished() {
                        tracing::warn!(
                            phase = ui.phase,
                            "Inbound key transfer: ended by a new session"
                        );
                        ui.end("failed", EndReason::Disconnected);
                        changed = true;
                    }
                    continue;
                }
                let previous = ui.phase;
                ui.received = inbound.received;
                ui.total = inbound.total_size;
                match inbound.phase {
                    InboundTransferPhase::AwaitingDecision => {}
                    InboundTransferPhase::Receiving => {
                        ui.phase = "receiving";
                        ui.message = String::new();
                    }
                    InboundTransferPhase::Importing => {
                        if !ui.import_started {
                            ui.import_started = true;
                            ui.phase = "importing";
                            ui.message = String::new();
                            start_import = true;
                        }
                    }
                    InboundTransferPhase::Complete => {
                        ui.phase = "complete";
                        ui.error = false;
                        ui.message = i18n!("Key imported");
                    }
                    InboundTransferPhase::Rejected => {
                        ui.phase = "rejected";
                        // An automatic rejection already shows its reason.
                        if ui.assessment.is_none_or(|value| value.allows_import()) {
                            ui.message = i18n!("Key rejected. Nothing was received.");
                        }
                    }
                    InboundTransferPhase::Cancelled => ui.end("cancelled", EndReason::Cancelled),
                    InboundTransferPhase::Expired => ui.end("expired", EndReason::Expired),
                    InboundTransferPhase::Failed => ui.end(
                        "failed",
                        match inbound.failure {
                            Some(InboundTransferFailure::Protocol) => EndReason::Incomplete,
                            Some(InboundTransferFailure::Digest) => EndReason::Damaged,
                            Some(InboundTransferFailure::Remote(_)) => EndReason::Interrupted,
                            Some(InboundTransferFailure::Disconnected) => EndReason::Disconnected,
                            Some(InboundTransferFailure::Local) | None => EndReason::Unknown,
                        },
                    ),
                }
                if ui.phase != previous {
                    tracing::info!(
                        from = previous,
                        to = ui.phase,
                        received = ui.received,
                        total = ui.total,
                        failure = ?inbound.failure,
                        "Inbound key transfer: UI phase changed"
                    );
                }
                changed = true;
            }
            if start_import {
                self.as_mut().spawn_inbound_import();
            }
        }
        if changed {
            self.as_mut().publish_inbound_key_transfer();
        }
    }

    fn spawn_inbound_assessment(self: Pin<&mut Self>) {
        let Some(ui) = self.rust().inbound_transfer.as_ref() else {
            return;
        };
        let (peer, generation, transfer_id, fingerprint) =
            (ui.peer, ui.generation, ui.transfer_id, ui.fingerprint);
        let owner = self.rust().resume_owner.clone();
        let thread = self.qt_thread();
        std::thread::spawn(move || {
            let assessment =
                crate::ui_adapters::synthetic_key_transfer::assess_inbound(&fingerprint);
            tracing::info!(
                assessment = assessment.code(),
                "Inbound key transfer: offer assessed"
            );
            if !assessment.allows_import() {
                let sent = owner.as_ref().and_then(|owner| {
                    with_inbound_control(owner, peer, generation, |control| {
                        control.decide_inbound_key_transfer(generation, transfer_id, false)
                    })
                });
                match sent {
                    Some(Ok(())) => tracing::warn!(
                        assessment = assessment.code(),
                        "Inbound key transfer: rejected automatically"
                    ),
                    other => tracing::warn!(
                        assessment = assessment.code(),
                        result = ?other.map(|result| result.err()),
                        "Inbound key transfer: automatic rejection could not be sent"
                    ),
                }
            }
            let _ = thread.queue(move |mut object| {
                object.as_mut().update_inbound(transfer_id, |ui| {
                    if ui.generation != generation {
                        return;
                    }
                    ui.assessment = Some(assessment);
                    if assessment.allows_import() {
                        if ui.phase == "assessing" {
                            ui.phase = "waiting_decision";
                            ui.message = String::new();
                        }
                    } else {
                        // Rejected here even if the phone could not be told; the
                        // assessment text carries the reason.
                        ui.decision_sent = true;
                        ui.phase = "rejected";
                        ui.message = String::new();
                    }
                });
            });
        });
    }

    fn decide_inbound_key_transfer(mut self: Pin<&mut Self>, accepted: bool) {
        let Some(ui) = self.rust().inbound_transfer.as_ref() else {
            return;
        };
        let allowed = ui.assessment.is_some_and(|value| value.allows_import());
        if ui.decision_sent
            || !matches!(ui.phase, "assessing" | "waiting_decision")
            || (accepted && (ui.phase != "waiting_decision" || !allowed))
        {
            tracing::info!(
                accepted,
                phase = ui.phase,
                "Inbound key transfer: decision ignored in this state"
            );
            return;
        }
        let (peer, generation, transfer_id) = (ui.peer, ui.generation, ui.transfer_id);
        let Some(owner) = self.rust().resume_owner.clone() else {
            tracing::warn!("Inbound key transfer: no session owner to send the decision");
            self.update_inbound(transfer_id, fail_undelivered_decision);
            return;
        };
        if let Some(ui) = self.as_mut().rust_mut().inbound_transfer.as_mut() {
            ui.decision_sent = true;
            ui.error = false;
            ui.message = if accepted {
                i18n!("Waiting for the key from the phone…")
            } else {
                i18n!("Key rejected. Nothing was received.")
            };
        }
        tracing::info!(accepted, "Inbound key transfer: local decision");
        self.as_mut().publish_inbound_key_transfer();
        let thread = self.qt_thread();
        std::thread::spawn(move || {
            let result = with_inbound_control(&owner, peer, generation, |control| {
                control.decide_inbound_key_transfer(generation, transfer_id, accepted)
            });
            if matches!(result, Some(Ok(()))) {
                return;
            }
            tracing::warn!(
                accepted,
                result = ?result.map(|result| result.err()),
                "Inbound key transfer: decision could not be sent"
            );
            let _ = thread.queue(move |mut object| {
                object
                    .as_mut()
                    .update_inbound(transfer_id, fail_undelivered_decision);
            });
        });
    }

    fn spawn_inbound_import(self: Pin<&mut Self>) {
        let Some(ui) = self.rust().inbound_transfer.as_ref() else {
            return;
        };
        let (peer, generation, transfer_id) = (ui.peer, ui.generation, ui.transfer_id);
        let Some(owner) = self.rust().resume_owner.clone() else {
            tracing::warn!("Inbound key transfer: no session owner to take the received key from");
            // Nothing was handed to GnuPG yet.
            self.update_inbound(transfer_id, |ui| {
                ui.import_started = false;
                ui.end("failed", EndReason::Disconnected);
            });
            return;
        };
        let thread = self.qt_thread();
        std::thread::spawn(move || {
            let stage_thread = thread.clone();
            let outcome = with_inbound_control(&owner, peer, generation, |control| {
                let material = match control.take_inbound_key_material(generation, transfer_id) {
                    Ok(material) => material,
                    Err(error) => {
                        tracing::warn!(error = ?error, "Inbound key transfer: received key not available for import");
                        return Err(None);
                    }
                };
                tracing::info!(
                    size = material.protected_key().len(),
                    challenge_bytes = material.encrypted_challenge().len(),
                    "Inbound key transfer: validating received block"
                );
                let result = crate::ui_adapters::synthetic_key_transfer::import_inbound(
                    &material,
                    |stage| {
                        let _ = stage_thread.queue(move |mut object| {
                            object.as_mut().update_inbound(transfer_id, |ui| {
                                if ui.finished() {
                                    return;
                                }
                                ui.phase = stage;
                                ui.message = String::new();
                            });
                        });
                    },
                );
                // Wipes the received block before reporting the result.
                drop(material);
                let challenge_sha256 = result.as_ref().ok().copied();
                let finished =
                    control.finish_inbound_key_transfer(generation, transfer_id, challenge_sha256);
                if let Err(error) = &finished {
                    tracing::warn!(error = ?error, "Inbound key transfer: result could not reach the session");
                }
                result.map(|_| finished.is_ok()).map_err(Some)
            });
            match &outcome {
                Some(Ok(reported)) => {
                    tracing::info!(
                        reported,
                        "Inbound key transfer: import and challenge verified"
                    )
                }
                Some(Err(Some(failure))) => tracing::warn!(
                    stage = failure.stage,
                    reason = failure.reason,
                    "Inbound key transfer: import failed"
                ),
                Some(Err(None)) | None => {
                    tracing::warn!("Inbound key transfer: import did not start, session changed")
                }
            }
            let _ = thread.queue(move |mut object| {
                object.as_mut().update_inbound(transfer_id, |ui| match outcome {
                    Some(Ok(reported)) => {
                        ui.imported = true;
                        if ui.phase == "complete" {
                            return;
                        }
                        if reported && !ui.finished() {
                            ui.phase = "confirming";
                            ui.message = String::new();
                            return;
                        }
                        // The session ended first: say that the key did arrive.
                        ui.phase = "failed";
                        ui.settled = true;
                        ui.error = false;
                        ui.message = i18n!("The key was imported into GnuPG, but the phone got no confirmation.");
                    }
                    Some(Err(Some(failure))) => {
                        ui.phase = "failed";
                        ui.settled = true;
                        ui.error = true;
                        ui.message = failure.message().to_owned();
                    }
                    Some(Err(None)) | None => {
                        ui.phase = "failed";
                        ui.settled = true;
                        ui.error = true;
                        ui.message = i18n!("The connection changed. Nothing was imported. Send the key again from the phone.");
                    }
                });
            });
        });
    }

    /// Applies `update` to the UI state of `transfer_id`, if it is still shown.
    fn update_inbound(
        mut self: Pin<&mut Self>,
        transfer_id: [u8; 16],
        update: impl FnOnce(&mut InboundTransferUi),
    ) {
        let applied = if let Some(ui) = self.as_mut().rust_mut().inbound_transfer.as_mut() {
            if ui.transfer_id == transfer_id {
                update(ui);
                true
            } else {
                false
            }
        } else {
            false
        };
        if applied {
            self.publish_inbound_key_transfer();
        }
    }

    fn publish_inbound_key_transfer(mut self: Pin<&mut Self>) {
        let value = match self.rust().inbound_transfer.as_ref() {
            Some(ui) => {
                let fingerprint =
                    crate::ui_adapters::synthetic_key_transfer::fingerprint_hex(&ui.fingerprint);
                let assessment = ui.assessment;
                serde_json::json!({
                    "visible": !ui.dismissed,
                    "deviceId": ui.peer.to_string(),
                    "deviceName": ui.device_name,
                    "transferId": hex_transfer_id(&ui.transfer_id),
                    "fingerprint": grouped_fingerprint(&fingerprint),
                    "assessment": assessment.map_or("pending", |value| value.code()),
                    "assessmentMessage": assessment.map_or_else(String::new, |value| value.message()),
                    "phase": ui.phase,
                    "received": ui.received,
                    "total": ui.total,
                    "message": ui.message,
                    "error": ui.error,
                    "canDecide": ui.phase == "waiting_decision"
                        && !ui.decision_sent
                        && assessment.is_some_and(|value| value.allows_import()),
                    "finished": ui.finished(),
                })
            }
            None => serde_json::json!({ "visible": false }),
        };
        self.as_mut()
            .set_inbound_key_transfer(QString::from(value.to_string()));
    }
}
