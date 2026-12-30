use thiserror::Error;

#[derive(Debug, Error)]
pub enum LaunchError {
    /// What Qt says of an argument that it does not understand.
    #[error("{0}")]
    Arguments(String),
}
