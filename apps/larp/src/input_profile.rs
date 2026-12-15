//! Opt-in TrueKeys wall-time capture. The input hooks only try_send into a bounded queue.
//! CSV writes run on a separate thread. Nested zones must never be added together.
use anyhow::{Context, Result, ensure};
use std::{
    fs::{self, OpenOptions},
    io::{BufWriter, Write},
    path::{Path, PathBuf},
    sync::{
        OnceLock,
        atomic::{AtomicU64, Ordering},
        mpsc::{self, Receiver, RecvTimeoutError, SyncSender},
    },
    thread::{self, JoinHandle},
    time::{Duration, Instant, SystemTime, UNIX_EPOCH},
};

const CAPACITY: usize = 4096;
#[derive(Clone, Copy)]
struct Sample {
    name: &'static str,
    start: u64,
    end: u64,
}
enum Event {
    Sample(Sample),
    Stop,
}
static SENDER: OnceLock<SyncSender<Event>> = OnceLock::new();
static ANCHOR: OnceLock<(u64, u64)> = OnceLock::new();
static DROPPED: AtomicU64 = AtomicU64::new(0);

fn observe(name: &'static str, start: u64, end: u64) {
    if let Some(sender) = SENDER.get() {
        if sender
            .try_send(Event::Sample(Sample { name, start, end }))
            .is_err()
        {
            DROPPED.fetch_add(1, Ordering::Relaxed);
        }
    }
}

/// Called after embedded Win32 initialization and before title threads start.
pub fn attach() {
    if SENDER.get().is_none() {
        return;
    }
    let unix = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap_or_default()
        .as_micros() as u64;
    let clock = truekeys_runtime::profiling::clock_us();
    if ANCHOR.set((clock, unix)).is_ok() {
        truekeys_runtime::profiling::set_observer(Some(observe));
    }
}

fn row(sample: Sample, anchor: (u64, u64)) -> Option<String> {
    let duration = sample.end.checked_sub(sample.start)?;
    let start = anchor.1.checked_add(sample.start.checked_sub(anchor.0)?)?;
    let end = start.checked_add(duration)?;
    Some(format!("{start},{end},{},{duration}\n", sample.name))
}

fn status(path: &Path, rows: u64, complete: bool) -> Result<()> {
    let path = path.with_extension("status.json");
    let tmp = path.with_extension("tmp");
    fs::write(
        &tmp,
        format!(
            "{{\"schemaVersion\":1,\"writtenSamples\":{rows},\"droppedSamples\":{},\"complete\":{complete}}}\n",
            DROPPED.load(Ordering::Relaxed)
        ),
    )?;
    fs::rename(tmp, path)?;
    Ok(())
}

fn writer(receiver: Receiver<Event>, file: fs::File, path: PathBuf) -> Result<()> {
    let mut file = BufWriter::with_capacity(64 * 1024, file);
    writeln!(file, "StartUnixUs,EndUnixUs,Zone,DurationUs")?;
    file.flush()?;
    let mut written = 0;
    let mut flushed = Instant::now();
    loop {
        match receiver.recv_timeout(Duration::from_millis(250)) {
            Ok(Event::Sample(sample)) => {
                if let Some(anchor) = ANCHOR.get() {
                    if let Some(line) = row(sample, *anchor) {
                        file.write_all(line.as_bytes())?;
                        written += 1;
                    } else {
                        DROPPED.fetch_add(1, Ordering::Relaxed);
                    }
                } else {
                    DROPPED.fetch_add(1, Ordering::Relaxed);
                }
            }
            Ok(Event::Stop) | Err(RecvTimeoutError::Disconnected) => break,
            Err(RecvTimeoutError::Timeout) => {}
        }
        if flushed.elapsed() >= Duration::from_secs(1) {
            file.flush()?;
            status(&path, written, false)?;
            flushed = Instant::now();
        }
    }
    file.flush()?;
    status(&path, written, true)
}

pub struct Session {
    worker: Option<JoinHandle<Result<()>>>,
}
impl Session {
    pub fn start(path: &Path) -> Result<Self> {
        ensure!(SENDER.get().is_none(), "Input capture already started");
        let file = OpenOptions::new()
            .write(true)
            .create_new(true)
            .open(path)
            .with_context(|| format!("Creating input capture {}", path.display()))?;
        let (sender, receiver) = mpsc::sync_channel(CAPACITY);
        let out = path.to_owned();
        let worker = thread::Builder::new()
            .name("truekeys-profile-writer".into())
            .spawn(move || writer(receiver, file, out))?;
        SENDER
            .set(sender)
            .map_err(|_| anyhow::anyhow!("Input capture already started"))?;
        Ok(Self {
            worker: Some(worker),
        })
    }
}
impl Drop for Session {
    fn drop(&mut self) {
        truekeys_runtime::profiling::set_observer(None);
        // Waiting is permitted at shutdown, never from an input callback.
        if let Some(sender) = SENDER.get() {
            let _ = sender.send(Event::Stop);
        }
        if let Some(worker) = self.worker.take() {
            match worker.join() {
                Ok(Ok(())) => {}
                Ok(Err(error)) => tracing::warn!(%error, "input timing writer failed"),
                Err(_) => tracing::warn!("input timing writer panicked"),
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn wall_time_rows_keep_nested_samples_separate_and_reject_invalid_clocks() {
        assert_eq!(
            row(
                Sample {
                    name: "tick",
                    start: 110,
                    end: 140
                },
                (100, 1000)
            )
            .unwrap(),
            "1010,1040,tick,30\n"
        );
        assert!(
            row(
                Sample {
                    name: "tick",
                    start: 140,
                    end: 110
                },
                (100, 1000)
            )
            .is_none()
        );
        assert!(
            row(
                Sample {
                    name: "tick",
                    start: 90,
                    end: 110
                },
                (100, 1000)
            )
            .is_none()
        );
    }
    #[test]
    fn saturated_queue_refuses_samples_without_waiting() {
        let (tx, _rx) = mpsc::sync_channel(1);
        tx.try_send(Event::Stop).unwrap();
        assert!(matches!(
            tx.try_send(Event::Stop),
            Err(mpsc::TrySendError::Full(_))
        ));
    }
    #[test]
    fn capture_preserves_existing_files_and_drains_on_shutdown() {
        let dir = std::env::temp_dir().join(format!(
            "vodka-input-capture-{}-{}",
            std::process::id(),
            SystemTime::now()
                .duration_since(UNIX_EPOCH)
                .unwrap()
                .as_nanos()
        ));
        fs::create_dir(&dir).unwrap();
        let path = dir.join("capture.csv");
        fs::write(&path, b"existing capture").unwrap();
        assert!(Session::start(&path).is_err());
        assert_eq!(fs::read(&path).unwrap(), b"existing capture");
        fs::remove_file(&path).unwrap();
        ANCHOR.set((100, 1000)).unwrap();
        let session = Session::start(&path).unwrap();
        observe("disk_flush", 105, 115);
        drop(session);
        assert!(
            fs::read_to_string(&path)
                .unwrap()
                .contains("1005,1015,disk_flush,10")
        );
        let state = path.with_extension("status.json");
        assert!(
            fs::read_to_string(&state)
                .unwrap()
                .contains("\"complete\":true")
        );
        fs::remove_file(path).unwrap();
        fs::remove_file(state).unwrap();
        fs::remove_dir(dir).unwrap();
    }
}
