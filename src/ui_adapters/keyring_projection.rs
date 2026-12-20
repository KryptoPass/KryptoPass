use cxx_qt_lib::{QString, QStringList};
use kryptopass_i18n::i18n;
use kryptopass_openpgp::{
    CertificationInfo, Fingerprint, KeyInfo, SubkeyInfo, UserIdInfo, Validity,
};
use serde_json::{Value, json};
use std::time::UNIX_EPOCH;

pub(super) fn key_summaries(keys: Vec<KeyInfo>) -> (QStringList, i32) {
    let key_count = i32::try_from(keys.len()).unwrap_or(i32::MAX);
    let summaries = keys
        .into_iter()
        .map(|key| {
            let identity = key
                .user_ids
                .first()
                .map(|user_id| user_id.id.clone())
                .unwrap_or_else(|| i18n!("No identity"));

            QString::from(format!("{identity}\n{}", key.fingerprint))
        })
        .collect();

    (summaries, key_count)
}

// Serialize only public display metadata across the QML boundary.
pub(super) fn key_records(keys: &[KeyInfo]) -> QStringList {
    keys.iter()
        .map(key_record)
        .map(|record| QString::from(record.to_string()))
        .collect()
}

fn key_record(key: &KeyInfo) -> Value {
    let identity = preferred_identity(key);
    let (validity_code, validity_label) = validity_presentation(identity);
    let status = status_presentation(key.revoked, key.expired, key.disabled, key.invalid);
    let can_encrypt = has_usable_subkey(key, |subkey| subkey.can_encrypt);
    let can_sign = has_usable_subkey(key, |subkey| subkey.can_sign);
    let can_certify = primary_can_certify(key);
    let can_authenticate = has_usable_subkey(key, |subkey| subkey.can_authenticate);

    json!({
        "id": key.fingerprint.as_str(),
        "title": identity_title(identity),
        "email": identity.and_then(|uid| uid.email.as_deref()).unwrap_or(""),
        "hasSecret": key.has_secret,
        "ownerTrust": owner_trust_code(key.owner_trust),
        // A key that is here with its private part but that GnuPG does not trust as the
        // user's own cannot be an encryption recipient until the user marks it.
        "needsOwnTrust": key.has_secret && key.owner_trust != Validity::Ultimate,
        "canEncrypt": can_encrypt,
        "canCertify": can_certify,
        "capabilities": capabilities(can_encrypt, can_sign, can_certify, can_authenticate),
        "validity": validity_label,
        "validityCode": validity_code,
        "status": status.label,
        "statusCode": status.code,
        "identities": identity_records(key),
        "subkeys": subkey_records(key),
        "signatures": signature_records(key),
    })
}

fn has_usable_subkey(key: &KeyInfo, capability: impl Fn(&SubkeyInfo) -> bool) -> bool {
    key_is_usable(key)
        && key
            .subkeys
            .iter()
            .any(|subkey| subkey_is_usable(subkey) && capability(subkey))
}

fn primary_can_certify(key: &KeyInfo) -> bool {
    key_is_usable(key)
        && key
            .subkeys
            .first()
            .is_some_and(|subkey| subkey_is_usable(subkey) && subkey.can_certify)
}

fn key_is_usable(key: &KeyInfo) -> bool {
    !key.revoked && !key.expired && !key.disabled && !key.invalid
}

fn subkey_is_usable(subkey: &SubkeyInfo) -> bool {
    !subkey.revoked && !subkey.expired && !subkey.disabled && !subkey.invalid
}

fn preferred_identity(key: &KeyInfo) -> Option<&UserIdInfo> {
    key.user_ids
        .iter()
        .find(|user_id| !user_id.revoked && !user_id.invalid)
        .or_else(|| key.user_ids.first())
}

fn identity_title(identity: Option<&UserIdInfo>) -> String {
    identity
        .and_then(|user_id| user_id.name.as_deref())
        .filter(|name| !name.is_empty())
        .map(str::to_owned)
        .unwrap_or_else(|| i18n!("No name"))
}

fn validity_presentation(identity: Option<&UserIdInfo>) -> (&'static str, String) {
    match identity {
        Some(user_id) if user_id.revoked => ("revoked", i18n!("Revoked identity")),
        Some(user_id) if user_id.invalid => ("invalid", i18n!("Invalid identity")),
        Some(user_id) => match user_id.validity {
            Validity::Unknown => ("unknown", i18n!("Not verified")),
            Validity::Undefined => ("undefined", i18n!("Not verified")),
            Validity::Never => ("never", i18n!("Not valid according to GnuPG")),
            Validity::Marginal => ("marginal", i18n!("Marginal validity according to GnuPG")),
            Validity::Full => ("full", i18n!("Full validity according to GnuPG")),
            Validity::Ultimate => ("ultimate", i18n!("Ultimate validity according to GnuPG")),
        },
        None => ("unknown", i18n!("Not verified")),
    }
}

fn subkey_records(key: &KeyInfo) -> Vec<Value> {
    key.subkeys
        .iter()
        .enumerate()
        .map(|(index, subkey)| subkey_record(subkey, index == 0))
        .collect()
}

fn subkey_record(subkey: &SubkeyInfo, is_primary: bool) -> Value {
    let status = status_presentation(
        subkey.revoked,
        subkey.expired,
        subkey.disabled,
        subkey.invalid,
    );

    json!({
        "fingerprint": subkey.fingerprint.as_ref().map(Fingerprint::as_str).unwrap_or_default(),
        "isPrimary": is_primary,
        "canEncrypt": subkey.can_encrypt,
        "canSign": subkey.can_sign,
        "canAuthenticate": subkey.can_authenticate,
        "canCertify": subkey.can_certify,
        "algorithm": subkey.algorithm,
        "expiresAt": subkey.expires_at.and_then(|time| time.duration_since(UNIX_EPOCH).ok()).map(|age| age.as_secs()),
        "capabilities": capabilities(
            subkey.can_encrypt,
            subkey.can_sign,
            subkey.can_certify,
            subkey.can_authenticate,
        ),
        "status": status.label,
        "statusCode": status.code,
    })
}

fn capabilities(encrypt: bool, sign: bool, certify: bool, authenticate: bool) -> Vec<String> {
    [
        (encrypt, i18n!("Encrypt")),
        (sign, i18n!("Sign")),
        (certify, i18n!("Certify")),
        (authenticate, i18n!("Authenticate")),
    ]
    .into_iter()
    .filter(|(enabled, _)| *enabled)
    .map(|(_, name)| name)
    .collect()
}

#[derive(Clone)]
struct StatusPresentation {
    label: String,
    code: &'static str,
}

fn status_presentation(
    revoked: bool,
    expired: bool,
    disabled: bool,
    invalid: bool,
) -> StatusPresentation {
    if revoked {
        StatusPresentation {
            label: i18n!("Revoked"),
            code: "revoked",
        }
    } else if expired {
        StatusPresentation {
            label: i18n!("Expired"),
            code: "expired",
        }
    } else if disabled {
        StatusPresentation {
            label: i18n!("Disabled"),
            code: "disabled",
        }
    } else if invalid {
        StatusPresentation {
            label: i18n!("Invalid"),
            code: "invalid",
        }
    } else {
        StatusPresentation {
            label: i18n!("Valid"),
            code: "valid",
        }
    }
}

fn identity_records(key: &KeyInfo) -> Vec<Value> {
    let primary_identity = key
        .user_ids
        .iter()
        .position(|identity| !identity.revoked && !identity.invalid);

    key.user_ids
        .iter()
        .enumerate()
        .map(|(index, identity)| identity_record(identity, Some(index) == primary_identity))
        .collect()
}

fn identity_record(identity: &UserIdInfo, primary: bool) -> Value {
    let (code, label) = validity_presentation(Some(identity));
    json!({
        "id": identity.id,
        "primary": primary,
        "revoked": identity.revoked,
        "invalid": identity.invalid,
        "validity": label,
        "validityCode": code,
    })
}

fn signature_records(key: &KeyInfo) -> Vec<Value> {
    key.user_ids
        .iter()
        .flat_map(|identity| {
            identity
                .certifications
                .iter()
                .filter_map(|signature| signature_record(key, identity, signature))
        })
        .collect()
}

fn signature_record(
    key: &KeyInfo,
    identity: &UserIdInfo,
    signature: &CertificationInfo,
) -> Option<Value> {
    // Self-certifications belong to the key structure, not third-party endorsements.
    if !signature.signer_key_id.is_empty()
        && key.fingerprint.as_str().ends_with(&signature.signer_key_id)
    {
        return None;
    }

    Some(json!({
        "identity": identity.id,
        "signer": signature.signer,
        "keyId": signature.signer_key_id,
        "status": signature_status_label(signature),
    }))
}

fn signature_status_label(signature: &CertificationInfo) -> String {
    if signature.revocation {
        i18n!("Revocation recorded")
    } else if signature.expired {
        i18n!("Expired")
    } else if signature.invalid {
        i18n!("Invalid")
    } else {
        i18n!("Certification recorded")
    }
}

#[cfg(test)]
#[path = "../../tests/unit/ui_adapters/keyring_projection.rs"]
mod tests;

fn owner_trust_code(trust: Validity) -> &'static str {
    match trust {
        Validity::Ultimate => "ultimate",
        Validity::Full => "full",
        Validity::Marginal => "marginal",
        Validity::Never => "never",
        Validity::Undefined => "undefined",
        Validity::Unknown => "unknown",
    }
}
