//! MusicTag Studio core engine.
//!
//! - `api` is the only module exposed over flutter_rust_bridge.
//! - Domain modules stay free of Flutter concerns and are unit-testable with
//!   plain `cargo test`.
//!
//! See `docs/architecture.md` for the module layout and design rules.

mod frb_generated; /* AUTO INJECTED BY flutter_rust_bridge. */

pub mod api;
pub mod error;
pub mod formats;
pub mod library;
pub mod metadata;
pub mod transaction;

pub const CORE_VERSION: &str = env!("CARGO_PKG_VERSION");
