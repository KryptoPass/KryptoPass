//! What a website asks of a password, for the generator's choices. Its own text
//! is never shown, only what was understood from it.

use kryptopass_generator::SitePolicy;
use kryptopass_i18n::{i18n, i18nc, i18np};
use serde_json::{Value, json};

/// Punctuation the summary may show: more of it says little. A page chooses what it refuses, and could
/// otherwise write with letters.
const SHOWN: usize = 12;

type IsOfClass = fn(char) -> bool;

const CLASSES: [(&str, IsOfClass); 3] = [
    ("uppercase", |character| character.is_ascii_uppercase()),
    ("digits", |character| character.is_ascii_digit()),
    ("symbols", |character| character.is_ascii_punctuation()),
];

#[derive(Clone, Copy, PartialEq, Eq)]
enum Demand {
    /// Accepted, nothing more.
    Free,
    Required,
    Refused,
}

impl Demand {
    fn of(policy: &SitePolicy, is_of_class: IsOfClass) -> Self {
        let required = policy.quotas.iter().any(|quota| {
            quota.min > 0
                && !quota.characters.is_empty()
                && quota.characters.chars().all(is_of_class)
        });
        if required {
            return Self::Required;
        }
        let accepted = (' '..='~')
            .filter(|character| is_of_class(*character))
            .any(|character| {
                policy
                    .allowed
                    .as_ref()
                    .is_none_or(|allowed| allowed.contains(character))
                    && !policy.forbidden.contains(character)
            });
        if accepted { Self::Free } else { Self::Refused }
    }

    fn name(self) -> &'static str {
        match self {
            Self::Free => "",
            Self::Required => "required",
            Self::Refused => "refused",
        }
    }
}

/// The only ones it accepts, if they are few enough to show.
fn few_symbols(policy: &SitePolicy) -> Option<String> {
    let accepted: Vec<String> = (' '..='~')
        .filter(|character| {
            character.is_ascii_punctuation()
                && !policy.forbidden.contains(*character)
                && policy
                    .allowed
                    .as_ref()
                    .is_none_or(|allowed| allowed.contains(*character))
        })
        .map(String::from)
        .collect();
    (1..=SHOWN)
        .contains(&accepted.len())
        .then(|| accepted.join(" "))
}

/// `{text, min, max, uppercase, digits, symbols}`: each class is `required`,
/// `refused` or empty. `text` is empty if there is nothing to say.
pub fn to_json(policy: &SitePolicy) -> Value {
    let demands = CLASSES.map(|(name, is_of_class)| (name, Demand::of(policy, is_of_class)));
    let mut parts = Vec::new();
    match (policy.min_length, policy.max_length) {
        (Some(min), Some(max)) if min == max => {
            parts.push(i18np!("%1 character", "%1 characters", max));
        }
        (Some(min), Some(max)) => parts.push(i18n!("%1 to %2 characters", min, max)),
        (Some(min), None) => parts.push(i18np!(
            "at least %1 character",
            "at least %1 characters",
            min
        )),
        (None, Some(max)) => {
            parts.push(i18np!("at most %1 character", "at most %1 characters", max))
        }
        (None, None) => {}
    }
    let symbols = few_symbols(policy);
    for (name, demand) in demands {
        let part = match (name, demand) {
            ("symbols", Demand::Free) => match &symbols {
                Some(symbols) => i18nc!(
                    "@info the website asks for; %1 are characters",
                    "only the symbols %1",
                    symbols
                ),
                None => continue,
            },
            (_, Demand::Free) => continue,
            ("uppercase", Demand::Required) => i18nc!("@info the website asks for", "uppercase"),
            ("digits", Demand::Required) => i18nc!("@info the website asks for", "digits"),
            (_, Demand::Required) => match &symbols {
                Some(symbols) => i18nc!(
                    "@info the website asks for; %1 are characters",
                    "symbols %1",
                    symbols
                ),
                None => i18nc!("@info the website asks for", "symbols"),
            },
            ("uppercase", Demand::Refused) => i18nc!("@info the website asks for", "no uppercase"),
            ("digits", Demand::Refused) => i18nc!("@info the website asks for", "no digits"),
            (_, Demand::Refused) => i18nc!("@info the website asks for", "no symbols"),
        };
        parts.push(part);
    }
    let refused: Vec<char> = policy
        .forbidden
        .chars()
        .filter(char::is_ascii_punctuation)
        .collect();
    if (1..=SHOWN).contains(&refused.len()) && demands[2].1 != Demand::Refused {
        let refused: Vec<String> = refused.iter().map(char::to_string).collect();
        parts.push(i18nc!(
            "@info the website asks for; %1 are characters",
            "without %1",
            refused.join(" ")
        ));
    }
    let mut json = json!({
        "text": parts.join(", "), "min": policy.min_length, "max": policy.max_length,
    });
    for (name, demand) in demands {
        json[name] = demand.name().into();
    }
    json
}

#[cfg(test)]
mod tests {
    use super::to_json;
    use kryptopass_generator::apple::parse_rules;

    fn demands(rules: &str) -> Option<[String; 3]> {
        let json = to_json(&parse_rules(rules).ok()?);
        Some(
            ["uppercase", "digits", "symbols"]
                .map(|name| json[name].as_str().unwrap_or_default().to_owned()),
        )
    }

    #[test]
    fn a_class_is_refused_only_if_nothing_of_it_is_accepted() {
        for (rules, expected) in [
            ("minlength: 8;", ["", "", ""]),
            ("allowed: lower, digit;", ["refused", "", "refused"]),
            (
                "allowed: ascii-printable; required: upper; required: digit;",
                ["required", "required", ""],
            ),
            (
                "allowed: lower, upper, digit; required: [-_];",
                ["", "", "required"],
            ),
            ("allowed: lower, upper, digit, [-];", ["", "", ""]),
        ] {
            assert_eq!(demands(rules), Some(expected.map(str::to_owned)), "{rules}");
        }
    }

    #[test]
    fn says_which_symbols_if_they_are_few() {
        for (rules, shown) in [
            ("allowed: lower, upper, digit; required: [!#$];", true),
            ("allowed: lower, upper, digit, [!#$];", true),
            ("allowed: ascii-printable; required: special;", false),
        ] {
            let json = parse_rules(rules).ok().map(|policy| to_json(&policy));
            let text = json.as_ref().and_then(|json| json["text"].as_str());
            assert_eq!(
                text.map(|text| text.contains("! # $")),
                Some(shown),
                "{rules}"
            );
        }
    }

    #[test]
    fn what_a_page_refuses_cannot_be_read_as_a_text() {
        let policy = kryptopass_generator::SitePolicy {
            forbidden: "call 555 now<>".into(),
            ..Default::default()
        };
        let text = to_json(&policy)["text"]
            .as_str()
            .unwrap_or_default()
            .to_owned();
        assert!(!text.contains("555") && !text.contains("call"), "{text}");
        assert!(text.contains("< >"), "{text}");
    }
}
