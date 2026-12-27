//! Where the fields of a page are on the desktop, for the windows that open
//! beside them.

use kryptopass_bus::FieldPlace;
use kryptopass_kwin::{Rect, WindowPlace, window_of};

/// The page's fields on the desktop, and the screen they are on.
#[derive(serde::Serialize)]
pub struct Fields {
    x: f64,
    y: f64,
    width: f64,
    height: f64,
    screen: Screen,
}

#[derive(serde::Serialize)]
struct Screen {
    x: f64,
    y: f64,
    width: f64,
    height: f64,
}

/// `None` if the browser's window or its place in it is unknown.
pub fn fields_of(place: Option<FieldPlace>, browser_pid: u32) -> Option<Fields> {
    on_screen(place?, window_of(browser_pid)?)
}

/// Adds where the fields are inside the browser's view to where its window is.
/// The view ends at the bottom right of the window: the toolbar is above it
/// and vertical tabs, if any, on its left.
fn on_screen(place: FieldPlace, window: WindowPlace) -> Option<Fields> {
    let Rect {
        x,
        y,
        width,
        height,
    } = window.content;
    let (left, top) = (width - place.view_width, height - place.view_height);
    // Another window, or one drawn at another scale.
    if left < -2.0 || top < -2.0 {
        return None;
    }
    Some(Fields {
        x: x + left + place.x,
        y: y + top + place.y,
        width: place.width,
        height: place.height,
        screen: Screen {
            x: window.screen.x,
            y: window.screen.y,
            width: window.screen.width,
            height: window.screen.height,
        },
    })
}
