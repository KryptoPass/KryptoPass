//! Application identity generated from the workspace Cargo manifest.

pub struct AppInfo {
    pub display_name: &'static str,
    // Only the native side reads these (KAboutData and the Qt organization name).
    #[allow(dead_code)]
    pub version: &'static str,
    #[allow(dead_code)]
    pub organization: &'static str,
    #[allow(dead_code)]
    pub organization_domain: &'static str,
    pub desktop_file_id: &'static str,
    pub description: &'static str,
    // Only the native side reads these (KAboutData); both mirrors share one generator.
    #[allow(dead_code)]
    pub license: &'static str,
    #[allow(dead_code)]
    pub authors: &'static str,
    #[allow(dead_code)]
    pub copyright: &'static str,
    #[allow(dead_code)]
    pub homepage: &'static str,
    #[allow(dead_code)]
    pub repository: &'static str,
}

include!(concat!(env!("OUT_DIR"), "/app_identity.rs"));
