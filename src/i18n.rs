//! Translation at the boundary between backend messages and Qt presentation.
//!
//! Source texts are English msgids that KI18n looks up at run time. `tr`, `trf`,
//! `trp` and `tr_noop` are the names `Messages.sh` extracts.
use cxx_kde_frameworks::ki18n::KLocalizedString;
use cxx_qt_lib::{QByteArray, QString};

/// Selects this application's gettext catalog. Call it once, before KAboutData is
/// registered, so its texts are translated too.
pub fn set_up_catalogs() {
    let domain = QByteArray::from(crate::app_info::APP.desktop_file_id);
    KLocalizedString::set_application_domain(&domain);
    // Development builds read the catalogs build.rs compiled; installed builds use the
    // standard locale directories that `ki18n_install(po)` fills.
    if cfg!(debug_assertions) {
        KLocalizedString::add_domain_locale_dir(&domain, &QString::from(env!("KP_LOCALE_DIR")));
    }
    // Core crates on kp-i18n translate through KI18n too.
    kryptopass_i18n::set_translator(std::sync::Arc::new(KdeTranslator));
}

/// `kp-i18n` messages translated by KI18n: context, plural and arguments go
/// to `KLocalizedString`, so KDE's own rules (KUIT, Transcript, the language
/// list) apply as in C++ and QML.
struct KdeTranslator;

impl kryptopass_i18n::Translator for KdeTranslator {
    fn translate(&self, message: &kryptopass_i18n::Message) -> String {
        use kryptopass_i18n::Argument;
        let text = message.text().to_owned();
        let mut string = match (message.context(), message.plural_text()) {
            (None, None) => KLocalizedString::ki18n(text),
            (Some(context), None) => KLocalizedString::ki18nc(context.to_owned(), text),
            (None, Some(plural)) => KLocalizedString::ki18np(text, plural.to_owned()),
            (Some(context), Some(plural)) => {
                KLocalizedString::ki18ncp(context.to_owned(), text, plural.to_owned())
            }
        };
        for argument in message.arguments() {
            let Some(current) = string.as_ref() else {
                return message.source();
            };
            string = match argument {
                Argument::Text(value) => current.subs_string(&QString::from(value.as_str())),
                Argument::Integer(value) => current.subs_int(*value),
                Argument::Unsigned(value) => current.subs_uint(*value),
            };
        }
        match string.as_ref() {
            Some(string) => string.to_qstring().to_string(),
            None => message.source(),
        }
    }
}

pub fn translate(source: &QString) -> QString {
    // Clearing a message passes an empty text; KI18n would turn it into
    // "(I18N_EMPTY_MESSAGE)", which is not empty and shows up as an error.
    if source.is_empty() {
        return QString::default();
    }
    crate::ui_adapters::native_ffi::ffi::translate_ui(source)
}

pub fn tr(source: &str) -> String {
    translate(&QString::from(source)).to_string()
}

/// Marks a text that is translated later, where it is shown, and returns it
/// unchanged.
pub const fn tr_noop(source: &'static str) -> &'static str {
    source
}

/// Substitutes numbered placeholders without interpreting argument contents.
pub fn trf(source: &str, arguments: &[String]) -> String {
    let translated = tr(source);
    let mut output = String::new();
    let mut remainder = translated.as_str();
    while let Some(start) = remainder.find('%') {
        output.push_str(&remainder[..start]);
        remainder = &remainder[start + 1..];
        let digits = remainder.bytes().take_while(u8::is_ascii_digit).count();
        let argument = remainder[..digits]
            .parse::<usize>()
            .ok()
            .and_then(|number| number.checked_sub(1))
            .and_then(|index| arguments.get(index));
        if let Some(argument) = argument {
            output.push_str(argument);
            remainder = &remainder[digits..];
        } else {
            output.push('%');
        }
    }
    output.push_str(remainder);
    output
}

/// The plural form for `count`; `%1` in either form is the count.
pub fn trp(singular: &str, plural: &str, count: usize) -> QString {
    crate::ui_adapters::native_ffi::ffi::translate_plural(
        &QString::from(singular),
        &QString::from(plural),
        i32::try_from(count).unwrap_or(i32::MAX),
    )
}

#[cfg(test)]
#[path = "../tests/unit/i18n.rs"]
mod tests;
