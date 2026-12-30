use thiserror::Error;
use tracing_subscriber::filter::ParseError;
use tracing_subscriber::util::TryInitError;

#[derive(Debug, Error)]
pub enum LoggerError {
    /// Almost always, what the person wrote in `RUST_LOG`.
    #[error("the rules of the log are not valid: {0}")]
    Rules(#[from] ParseError),

    #[error("the log did not start: {0}")]
    Start(#[from] TryInitError),
}
