//! Why the program ended, and the code it leaves to whoever started it.

use thiserror::Error;

#[derive(Debug, Error)]
pub enum AppError {
    /// What the person typed, as Qt explains it.
    #[error("{0}")]
    CommandLine(String),

    #[error("Qt did not start")]
    Qt,

    #[error("the engine of the interface did not start")]
    InterfaceEngine,

    #[error("the main window did not load")]
    MainWindow,

    #[error("the screenshot was not saved")]
    Screenshot,

    /// Nobody gave it a code yet.
    #[error(transparent)]
    Other(#[from] anyhow::Error),
}

impl AppError {
    /// Each layer has its ten: 10 the system, 20 the interface, 30 the files.
    ///
    /// Scripts read them: one that is in use never changes, and the table of the
    /// manual (`exit-codes` in `doc/index.docbook`) says the same.
    pub fn code(&self) -> u8 {
        match self {
            Self::Other(_) => 1,
            Self::CommandLine(_) => 2,
            Self::Qt => 10,
            Self::InterfaceEngine => 20,
            Self::MainWindow => 21,
            Self::Screenshot => 30,
        }
    }
}
