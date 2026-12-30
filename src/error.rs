//! Why the program ended, and the code it leaves to whoever started it.

use kryptopass_backend::{CoreError, Exit};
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
    /// Each layer has its ten: 10 the system, 20 the interface, 30 the files. The
    /// core gives its own, from 40.
    ///
    /// Scripts read them: one that is in use never changes, and the table of the
    /// manual (`exit-codes` in `doc/index.docbook`) says the same.
    pub fn exit(&self) -> Exit {
        match self {
            Self::Core(error) => error.exit(),
            // Without the log, it would leave no trace of what it does.
            Self::Logger(_) => Exit::Critical,
            Self::Other(_) => Exit::Code(1),
            Self::Launch(LaunchError::Arguments(_)) => Exit::Code(2),
            Self::Qt => Exit::Code(10),
            Self::Interface(InterfaceError::Engine) => Exit::Code(20),
            Self::Interface(InterfaceError::MainWindow(_)) => Exit::Code(21),
            Self::Screenshot => Exit::Code(30),
        }
    }
}
