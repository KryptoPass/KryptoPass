//! The log of the program.

mod error;

pub use error::LoggerError;

use kryptopass_backend::transport_diagnostics::PacketWarningFilter;
use tracing_subscriber::prelude::*;
use tracing_subscriber::{EnvFilter, fmt};

pub struct LoggerConfig {
    /// For who did not set `RUST_LOG`.
    pub rules: String,
    /// Below `warn` they write the sites of the vault, so they stay there whatever
    /// `RUST_LOG` says.
    pub quiet: Vec<String>,
}

impl Default for LoggerConfig {
    fn default() -> Self {
        Self {
            rules: "info".to_owned(),
            quiet: ["reqwest", "hyper", "hyper_util", "h2", "rustls"]
                .map(str::to_owned)
                .to_vec(),
        }
    }
}

pub fn start(config: &LoggerConfig) -> Result<(), LoggerError> {
    let asked = std::env::var_os("RUST_LOG");
    let mut rules = asked.map_or_else(
        || config.rules.clone(),
        |asked| asked.to_string_lossy().into_owned(),
    );
    for library in &config.quiet {
        rules.push_str(&format!(",{library}=warn"));
    }

    tracing_subscriber::registry()
        .with(EnvFilter::builder().parse(rules)?)
        .with(fmt::layer().with_filter(PacketWarningFilter::new()))
        .try_init()?;
    Ok(())
}
