//! Fingerprinting shared by the launcher build and runtime checks.
//! Only an explicit packaging input may replace the published release fingerprint.
use sha2::{Digest, Sha256};
use std::{fs, io::Read, path::Path};

pub const OFFICIAL_SHA256: &str =
    "0fa6e8f72eff21e413135767c7817a0e5c7a4218c5299b8c17e45dd4eca0fbd5";
pub const SHADOW_OD: &str = "nvidia-od/191ecaed66eea3b1.compute.dxil";

pub fn fingerprint(dir: &Path, names: &[&str]) -> Result<String, String> {
    fingerprint_with(dir, names, |_| None)
}

/// Preserve the release hash framing while allowing verified migration bytes for absent files.
pub fn fingerprint_with<'a>(
    dir: &Path,
    names: &[&str],
    supplied: impl Fn(&str) -> Option<&'a [u8]>,
) -> Result<String, String> {
    use std::io::ErrorKind;
    let mut pack = Sha256::new();
    for &name in names {
        let path = dir.join(name);
        let mut digest = Sha256::new();
        match fs::File::open(&path) {
            Ok(mut file) => {
                let len = file.metadata().map_err(|e| e.to_string())?.len();
                if !(1..=16 * 1024 * 1024).contains(&len) {
                    return Err(format!("Invalid size for {name}"));
                }
                let read = std::io::copy(&mut file.by_ref().take(len + 1), &mut digest)
                    .map_err(|e| e.to_string())?;
                if read != len {
                    return Err(format!("Incomplete read of {name}"));
                }
            }
            Err(error)
                if error.kind() == ErrorKind::NotFound
                    && fs::symlink_metadata(&path)
                        .is_err_and(|e| e.kind() == ErrorKind::NotFound)
                    && let Some(bytes) = supplied(name) =>
            {
                if !(1..=16 * 1024 * 1024).contains(&bytes.len()) {
                    return Err(format!("Invalid size for {name}"));
                }
                digest.update(bytes);
            }
            Err(error) => return Err(format!("Missing {name}: {error}")),
        }
        pack.update(name.as_bytes());
        pack.update([0]);
        pack.update(digest.finalize());
    }
    Ok(format!("{:x}", pack.finalize()))
}

pub fn expected(dir: Option<&Path>, names: &[&str]) -> Result<String, String> {
    match dir {
        Some(dir) => fingerprint(dir, names),
        None => Ok(OFFICIAL_SHA256.to_owned()),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn migration_bytes_share_the_source_build_fingerprint_and_never_replace_present_files() {
        let tmp = tempfile::tempdir().unwrap();
        let names = ["existing.dxil", "missing.dxil"];
        fs::write(tmp.path().join(names[0]), b"original").unwrap();
        let supplied = |_: &str| Some(&b"migration"[..]);
        let missing = fingerprint_with(tmp.path(), &names, supplied).unwrap();
        fs::write(tmp.path().join(names[1]), b"migration").unwrap();
        assert_eq!(fingerprint(tmp.path(), &names).unwrap(), missing);
        assert_eq!(
            fingerprint_with(tmp.path(), &names, supplied).unwrap(),
            missing
        );
        fs::write(tmp.path().join(names[1]), b"").unwrap();
        assert!(fingerprint_with(tmp.path(), &names, supplied).is_err());
    }

    #[test]
    fn standalone_launcher_keeps_official_pin_without_reading_local_outputs() {
        assert_eq!(
            expected(None, &["does-not-exist"]).unwrap(),
            OFFICIAL_SHA256
        );
    }

    #[test]
    fn explicit_source_pack_is_pinned_and_missing_or_modified_members_are_detected() {
        let tmp = tempfile::tempdir().unwrap();
        let names = ["custom.compute.dxil", "nvidia-od/custom.compute.dxil"];
        fs::create_dir(tmp.path().join("nvidia-od")).unwrap();
        fs::write(tmp.path().join(names[0]), b"locally compiled").unwrap();
        assert!(expected(Some(tmp.path()), &names).is_err());
        fs::write(tmp.path().join(names[1]), b"guarded variant").unwrap();
        let pinned = expected(Some(tmp.path()), &names).unwrap();
        assert_ne!(pinned, OFFICIAL_SHA256);
        assert_eq!(fingerprint(tmp.path(), &names).unwrap(), pinned);
        fs::write(tmp.path().join(names[1]), b"damaged variant").unwrap();
        assert_ne!(fingerprint(tmp.path(), &names).unwrap(), pinned);
        assert_ne!(
            fingerprint(tmp.path(), &[names[1], names[0]]).unwrap(),
            pinned
        );
    }
}
