//! Shared by the tests: the marmot executable (`MARMOT`, else `marmot` on the PATH) and a project
//! folder that uses this package and `sqlite` (added with `marmot add <folder>@HEAD`, so commit
//! before running), with the permissions the programs need.
#![allow(dead_code)]

use std::path::{Path, PathBuf};
use std::process::Command;

pub fn marmot() -> String {
    std::env::var("MARMOT").unwrap_or_else(|_| "marmot".into())
}

/// This package's folder (`tests/rust/../..`).
pub fn repo() -> PathBuf {
    Path::new(env!("CARGO_MANIFEST_DIR")).join("../..").canonicalize().expect("repo")
}

/// A new project folder `dir` with `marmot.json` and both packages locked.
pub fn project(dir: &Path) {
    std::fs::create_dir_all(dir).expect("project folder");
    std::fs::write(
        dir.join("marmot.json"),
        r#"{ "name": "package-tests", "permissions": { "clock": true, "db": true, "rand": true } }"#,
    )
    .expect("marmot.json");
    let here = repo();
    let sqlite = here.join("../marmot-sqlite").canonicalize().expect("../marmot-sqlite next to this package");
    for (name, folder) in [("http-server", here.as_path()), ("sqlite", sqlite.as_path())] {
        let shown = folder.display().to_string();
        let spec = format!("{}@HEAD", shown.strip_prefix(r"\\?\").unwrap_or(&shown));
        let out = Command::new(marmot()).args(["add", &spec, "--as", name]).current_dir(dir).output().expect("marmot add");
        assert!(out.status.success(), "{}", String::from_utf8_lossy(&out.stderr));
    }
}
