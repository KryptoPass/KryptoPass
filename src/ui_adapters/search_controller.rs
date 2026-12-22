//! Qt presentation adapter for the independent session-search service.

use crate::search;
use cxx_qt::CxxQtType;
use cxx_qt_lib::{QString, QStringList};
use kryptopass_search::SearchError;
use std::pin::Pin;

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        include!("cxx-qt-lib/qstringlist.h");
        type QString = cxx_qt_lib::QString;
        type QStringList = cxx_qt_lib::QStringList;
    }

    extern "RustQt" {
        /// Exposes matching IDs and coverage, never the indexed private fields.
        #[qobject]
        #[qml_element]
        #[qproperty(i32, generation, READ, NOTIFY)]
        #[qproperty(bool, building, READ, NOTIFY)]
        #[qproperty(bool, incomplete, READ, NOTIFY)]
        #[qproperty(bool, query_rejected, cxx_name = "queryRejected", READ, NOTIFY)]
        type SearchController = super::SearchControllerRust;

        #[qinvokable]
        fn poll(self: Pin<&mut Self>);
        #[qinvokable]
        #[cxx_name = "matchingIds"]
        fn matching_ids(self: Pin<&mut Self>, query: &QString) -> QStringList;
    }
}

#[derive(Default)]
pub struct SearchControllerRust {
    observed_version: Option<u64>,
    generation: i32,
    building: bool,
    incomplete: bool,
    query_rejected: bool,
}

impl qobject::SearchController {
    /// Publishes what changed in the shared index since the last call.
    pub fn poll(mut self: Pin<&mut Self>) {
        let search = search::vault_search();
        // Read before the status, so a change in between is seen next time.
        let version = search.version();
        let status = search.status();
        if *self.building() != status.building {
            self.as_mut().rust_mut().building = status.building;
            self.as_mut().building_changed();
        }
        if *self.incomplete() != status.incomplete {
            self.as_mut().rust_mut().incomplete = status.incomplete;
            self.as_mut().incomplete_changed();
        }
        if self.rust().observed_version != Some(version) {
            {
                let mut state = self.as_mut().rust_mut();
                state.observed_version = Some(version);
                state.generation = state.generation.wrapping_add(1);
            }
            self.generation_changed();
        }
    }

    pub fn matching_ids(mut self: Pin<&mut Self>, query: &QString) -> QStringList {
        let result = String::from_utf16(query.as_slice())
            .map_err(|_| SearchError::InvalidInput)
            .and_then(|query| search::vault_search().matching(&query, search::SearchScope::ALL));
        let rejected = result.is_err();
        if *self.query_rejected() != rejected {
            self.as_mut().rust_mut().query_rejected = rejected;
            self.as_mut().query_rejected_changed();
        }
        result
            .unwrap_or_default()
            .into_keys()
            .map(|id| QString::from(id.0.to_string()))
            .collect()
    }
}
