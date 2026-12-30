//! Pure pieces of vault mutations: results and signals, typed error wording,
//! revision bookkeeping and store snapshots.

use anyhow::Result;
use kryptopass_app::VaultSession;
use kryptopass_core::vault::{ItemMeta, VaultError};
use kryptopass_core::{FolderId, SecretId, SecretLinkError};
use kryptopass_i18n::i18n;
use uuid::Uuid;

use super::super::item_issues;
use super::super::secrets_projection::{
    ItemTimes, RowDetails, StoreSnapshot, snapshot_revision, store_snapshot,
};
use crate::vault_access::open_session;

pub(super) struct MutationResult {
    pub(super) snapshot: Result<StoreSnapshot, ()>,
    pub(super) signal: MutationSignal,
    pub(super) editor_operation: Option<u64>,
}

pub(super) enum MutationSignal {
    None,
    EntrySaved(String),
    FolderSaved(String),
    EntryRemoved(SecretId),
    MetadataChanged(SecretId, u64),
}

/// How a failed mutation is worded for the person and which editor field, if
/// any, it points at.
pub(super) enum MutationFailure {
    /// A template field was refused; its message is already translated.
    Field {
        field: String,
        message: String,
    },
    Message(String),
}

/// Maps a mutation error to the message the UI shows, using the fallback
/// wording when the error is not one of the known vault failures.
pub(super) fn classify_failure(error: &anyhow::Error, failure_message: &str) -> MutationFailure {
    if let Some(invalid) = error.downcast_ref::<item_issues::InvalidItem>() {
        return MutationFailure::Field {
            field: invalid.field.clone().unwrap_or_default(),
            message: invalid.message.clone(),
        };
    }
    let message = match error.downcast_ref::<VaultError>() {
        Some(VaultError::Link(SecretLinkError::Occupied)) => {
            i18n!("That item is already linked to another. Choose a different one.")
        }
        Some(VaultError::Link(SecretLinkError::InvalidTarget)) => {
            i18n!("The linked item is no longer available. Choose another one or remove the link.")
        }
        Some(VaultError::Invalid(_)) => i18n!("Could not save. Check the fields."),
        Some(VaultError::StaleRevision) => i18n!(
            "This item changed while you were editing it. Copy your changes and open it again."
        ),
        _ => failure_message.to_owned(),
    };
    MutationFailure::Message(message)
}

/// The new selected revision after a metadata change, when the list snapshot
/// confirms exactly the next revision of the selected item.
pub(super) fn metadata_revision(
    signal: &MutationSignal,
    selected: Option<(SecretId, u64)>,
    snapshot: &Result<StoreSnapshot, ()>,
) -> Option<u64> {
    let MutationSignal::MetadataChanged(id, before_revision) = signal else {
        return None;
    };
    let next_revision = before_revision.checked_add(1)?;
    let stored_revision = snapshot
        .as_ref()
        .ok()
        .and_then(|snapshot| snapshot_revision(snapshot, *id));
    (selected == Some((*id, *before_revision)) && stored_revision == Some(next_revision))
        .then_some(next_revision)
}

pub(super) fn item_meta(session: &VaultSession, id: SecretId) -> Result<ItemMeta> {
    Ok(session.vault().item_meta(id)?)
}

pub(super) fn snapshot_of(session: &VaultSession) -> Result<StoreSnapshot> {
    let vault = session.vault();
    // Unknown keys never make an item look foreign: it then shows as pending.
    let secret_keys = vault
        .secret_keys()
        .inspect_err(|error| tracing::warn!(error = %error, "secret keys unavailable for the list"))
        .ok();
    let items = vault.list_items()?;
    // The text under each title comes from the index. Nothing is opened here:
    // it could ask for a passphrase; `complete_summaries` does it apart.
    let mut details = std::collections::HashMap::new();
    let mut incomplete = false;
    for meta in items.iter().filter(|meta| has_identifier(meta)) {
        let Some(summary) = vault.summary(meta.head) else {
            incomplete = true;
            continue;
        };
        let template = meta.state.template.as_str();
        details.insert(meta.id, RowDetails::new(template, &summary));
    }
    let mut snapshot = store_snapshot(
        vault.list_folders()?,
        items,
        vault.list_links()?,
        vault.opaque_items()?,
        secret_keys.as_ref(),
        &details,
        &ItemTimes {
            added: vault.items_added()?,
            modified: vault.items_modified()?,
        },
    );
    snapshot.incomplete = incomplete;
    Ok(snapshot)
}

fn has_identifier(meta: &ItemMeta) -> bool {
    matches!(meta.state.template.as_str(), "login" | "server")
}

/// Opens the items whose text under the title is not in the index yet, only
/// with keys gpg-agent has open. Returns the list again if that found any.
pub(super) fn complete_summaries() -> Result<Option<StoreSnapshot>> {
    let vault = crate::vault_access::open_background()?;
    let items = vault.list_items()?;
    let found = kryptopass_backend::summaries::complete(
        &vault,
        items.iter().filter(|meta| has_identifier(meta)),
    );
    drop(vault);
    (found && crate::search::is_unlocked())
        .then(read_store_snapshot)
        .transpose()
}

pub(super) fn read_store_snapshot() -> Result<StoreSnapshot> {
    snapshot_of(&open_session()?)
}

pub(super) fn snapshot_after_mutation() -> Result<StoreSnapshot, ()> {
    read_store_snapshot().map_err(|_| ())
}

pub(super) fn parse_secret_id(value: &str) -> Option<SecretId> {
    Uuid::parse_str(value).ok().map(SecretId)
}

pub(super) fn parse_folder_id(value: &str) -> Option<FolderId> {
    Uuid::parse_str(value).ok().map(FolderId)
}
