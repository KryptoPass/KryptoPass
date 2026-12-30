//! Why the program ended, and the code it leaves to whoever started it.

use kryptopass_backend::CoreError;
use thiserror::Error;

use crate::interface::InterfaceError;
use crate::launch::LaunchError;
use crate::logger::LoggerError;

/// The error of each module, the one of the core, and what fails in `main` itself.
#[derive(Debug, Error)]
pub enum AppError {
    #[error(transparent)]
    Core(#[from] CoreError),

    #[error(transparent)]
    Logger(#[from] LoggerError),

    #[error(transparent)]
    Launch(#[from] LaunchError),

    #[error("Qt did not start")]
    Qt,

    #[error(transparent)]
    Interface(#[from] InterfaceError),

    #[error("the screenshot was not saved")]
    Screenshot,

    /// Nobody gave it a code yet.
    #[error(transparent)]
    Other(#[from] anyhow::Error),
}

impl AppError {
    /// Whether the program cannot be trusted after this, so it has to stop.
    pub fn is_critical(&self) -> bool {
        match self {
            Self::Core(error) => error.is_critical(),
            // It would leave no trace of what it does.
            Self::Logger(_) => true,
            Self::Launch(_) | Self::Qt | Self::Interface(_) | Self::Screenshot | Self::Other(_) => {
                false
            }
        }
    }

    /// Each layer has its ten: 10 the system, 20 the interface, 30 the files. The
    /// core gives its own, from 40.
    ///
    /// Scripts read them: one that is in use never changes, and the table of the
    /// manual (`exit-codes` in `doc/index.docbook`) says the same.
    pub fn code(&self) -> u8 {
        match self {
            Self::Other(_) => 1,
            Self::Launch(LaunchError::Arguments(_)) => 2,
            Self::Qt => 10,
            Self::Interface(InterfaceError::Engine) => 20,
            Self::Interface(InterfaceError::MainWindow) => 21,
            Self::Screenshot => 30,
            Self::Core(error) => error.code(),
            // `main` panics with it, and this is how Rust ends then.
            Self::Logger(_) => 101,
        }
    }
}
