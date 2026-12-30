use thiserror::Error;

#[derive(Debug, Error)]
pub enum InterfaceError {
    #[error("the engine of the interface did not start")]
    Engine,

    #[error("the main window did not load")]
    MainWindow,
}
