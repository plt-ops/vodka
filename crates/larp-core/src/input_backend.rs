//! Startup-only ownership of keyboard/mouse hooks. Controller sessions retain Vodka.
use std::sync::atomic::{AtomicBool, Ordering};
static TRUEKEYS: AtomicBool = AtomicBool::new(false);
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum Backend {
    #[default]
    Vodka,
    TrueKeys,
}
impl Backend {
    pub fn parse(value: &str) -> Result<Self, String> {
        match value.trim().to_ascii_lowercase().as_str() {
            "vodka" => Ok(Self::Vodka),
            "truekeys" => Ok(Self::TrueKeys),
            _ => Err(format!(
                "Unknown input backend {value:?}; use vodka or truekeys"
            )),
        }
    }
    /// Call before any input hook or worker is initialized.
    pub fn activate(self) {
        TRUEKEYS.store(self == Self::TrueKeys, Ordering::Release);
    }
}
pub fn truekeys() -> bool {
    TRUEKEYS.load(Ordering::Acquire)
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn explicit_backend_and_safe_default() {
        assert_eq!(Backend::default(), Backend::Vodka);
        assert_eq!(Backend::parse(" TRUEKEYS ").unwrap(), Backend::TrueKeys);
        assert_eq!(Backend::parse("vodka").unwrap(), Backend::Vodka);
        assert!(Backend::parse("auto").is_err());
    }
}
