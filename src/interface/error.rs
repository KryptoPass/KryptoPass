use thiserror::Error;

#[derive(Debug, Error)]
pub enum InterfaceError {
    #[error("the engine of the interface did not start")]
    Engine,

    /// With what QML says, one problem per line.
    #[error("the main window did not load: {0}")]
    MainWindow(String),
}
