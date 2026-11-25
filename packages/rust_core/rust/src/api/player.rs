use std::path::Path;
use std::sync::{mpsc, Mutex, OnceLock};
use std::thread;
use std::time::{Duration, Instant};

use flutter_rust_bridge::frb;
use lofty::file::AudioFile;
use lofty::probe::Probe;

#[derive(Debug, Clone, serde::Serialize, serde::Deserialize, PartialEq)]
pub struct NativePlaybackSnapshot {
    pub current_path: Option<String>,
    pub is_playing: bool,
    pub is_completed: bool,
    pub position_ms: u64,
    pub duration_ms: u64,
    pub volume: f32,
    pub speed: f32,
    pub backend_name: String,
    pub last_error: Option<String>,
}

impl Default for NativePlaybackSnapshot {
    fn default() -> Self {
        Self {
            current_path: None,
            is_playing: false,
            is_completed: false,
            position_ms: 0,
            duration_ms: 0,
            volume: 1.0,
            speed: 1.0,
            backend_name: "Rust Symphonia/WASAPI".to_string(),
            last_error: None,
        }
    }
}

enum AudioCommand {
    LoadAndPlay {
        file_path: String,
        duration_ms: u64,
        reply: mpsc::Sender<Result<(), String>>,
    },
    Play,
    Pause,
    Stop,
    Seek(u64),
    SetVolume(f32),
    SetSpeed(f32),
    SyncState(mpsc::Sender<()>),
}

struct SharedClockState {
    snapshot: NativePlaybackSnapshot,
    anchor_position_ms: u64,
    anchor_instant: Option<Instant>,
}

impl SharedClockState {
    fn current_position_ms(&self) -> u64 {
        let base = if self.snapshot.is_playing {
            if let Some(instant) = self.anchor_instant {
                let elapsed = instant.elapsed().as_millis() as f64 * (self.snapshot.speed as f64);
                self.anchor_position_ms.saturating_add(elapsed as u64)
            } else {
                self.anchor_position_ms
            }
        } else {
            self.anchor_position_ms
        };
        if self.snapshot.duration_ms > 0 {
            base.min(self.snapshot.duration_ms)
        } else {
            base
        }
    }

    fn refresh(&mut self, sink_empty: Option<bool>) {
        let pos = self.current_position_ms();
        self.snapshot.position_ms = pos;
        let reached_end = self.snapshot.duration_ms > 0 && pos >= self.snapshot.duration_ms;
        let finished_by_sink = sink_empty.unwrap_or(false) && pos > 100;
        if self.snapshot.is_playing && (reached_end || finished_by_sink) {
            self.snapshot.is_playing = false;
            self.snapshot.is_completed = true;
            if self.snapshot.duration_ms > 0 {
                self.snapshot.position_ms = self.snapshot.duration_ms;
                self.anchor_position_ms = self.snapshot.duration_ms;
            }
            self.anchor_instant = None;
        }
    }
}

static AUDIO_STATE: OnceLock<Mutex<SharedClockState>> = OnceLock::new();
static AUDIO_TX: OnceLock<Mutex<mpsc::Sender<AudioCommand>>> = OnceLock::new();

fn shared_state() -> &'static Mutex<SharedClockState> {
    AUDIO_STATE.get_or_init(|| {
        Mutex::new(SharedClockState {
            snapshot: NativePlaybackSnapshot::default(),
            anchor_position_ms: 0,
            anchor_instant: None,
        })
    })
}

fn lock_state() -> std::sync::MutexGuard<'static, SharedClockState> {
    shared_state()
        .lock()
        .unwrap_or_else(|poisoned| poisoned.into_inner())
}

fn ensure_audio_thread() -> mpsc::Sender<AudioCommand> {
    let tx_mutex = AUDIO_TX.get_or_init(|| {
        let (tx, rx) = mpsc::channel::<AudioCommand>();
        thread::Builder::new()
            .name("liquid-rust-audio".to_string())
            .spawn(move || run_audio_worker(rx))
            .expect("spawn audio worker thread");
        Mutex::new(tx)
    });
    tx_mutex
        .lock()
        .unwrap_or_else(|p| p.into_inner())
        .clone()
}

#[cfg(not(target_os = "android"))]
fn run_audio_worker(rx: mpsc::Receiver<AudioCommand>) {
    use rodio::{Decoder, OutputStream, Sink, Source};
    use std::fs::File;
    use std::io::BufReader;

    let stream_pair = OutputStream::try_default().ok();
    let mut active_sink: Option<Sink> = None;

    {
        let mut st = lock_state();
        st.snapshot.backend_name = if stream_pair.is_some() {
            "Rust Symphonia / WASAPI".to_string()
        } else {
            "Rust Symphonia (Clock Fallback)".to_string()
        };
    }

    while let Ok(cmd) = rx.recv() {
        match cmd {
            AudioCommand::LoadAndPlay {
                file_path,
                duration_ms,
                reply,
            } => {
                if let Some(old_sink) = active_sink.take() {
                    old_sink.stop();
                }

                let mut st = lock_state();
                let volume = st.snapshot.volume;
                let speed = st.snapshot.speed;

                if let Some((_, ref handle)) = stream_pair {
                    let file_res = File::open(&file_path);
                    match file_res {
                        Ok(file) => {
                            let reader = BufReader::new(file);
                            match Decoder::new(reader) {
                                Ok(decoder) => {
                                    let detected_dur = decoder
                                        .total_duration()
                                        .map(|d| d.as_millis() as u64)
                                        .unwrap_or(duration_ms);
                                    let final_dur = if duration_ms > 0 {
                                        duration_ms
                                    } else {
                                        detected_dur
                                    };
                                    match Sink::try_new(handle) {
                                        Ok(sink) => {
                                            sink.set_volume(volume);
                                            sink.set_speed(speed);
                                            sink.append(decoder);
                                            sink.play();
                                            active_sink = Some(sink);

                                            st.snapshot.current_path = Some(file_path);
                                            st.snapshot.duration_ms = final_dur;
                                            st.snapshot.position_ms = 0;
                                            st.snapshot.is_playing = true;
                                            st.snapshot.is_completed = false;
                                            st.snapshot.last_error = None;
                                            st.anchor_position_ms = 0;
                                            st.anchor_instant = Some(Instant::now());
                                            let _ = reply.send(Ok(()));
                                        }
                                        Err(e) => {
                                            let msg = format!("Failed to create audio sink: {e}");
                                            st.snapshot.last_error = Some(msg.clone());
                                            let _ = reply.send(Err(msg));
                                        }
                                    }
                                }
                                Err(e) => {
                                    let msg = format!("Symphonia decode error: {e}");
                                    st.snapshot.last_error = Some(msg.clone());
                                    let _ = reply.send(Err(msg));
                                }
                            }
                        }
                        Err(e) => {
                            let msg = format!("Cannot open audio file: {e}");
                            st.snapshot.last_error = Some(msg.clone());
                            let _ = reply.send(Err(msg));
                        }
                    }
                } else {
                    // Clock fallback when no hardware audio output device is present
                    st.snapshot.current_path = Some(file_path);
                    st.snapshot.duration_ms = duration_ms.max(1000);
                    st.snapshot.position_ms = 0;
                    st.snapshot.is_playing = true;
                    st.snapshot.is_completed = false;
                    st.snapshot.last_error = None;
                    st.anchor_position_ms = 0;
                    st.anchor_instant = Some(Instant::now());
                    let _ = reply.send(Ok(()));
                }
            }
            AudioCommand::Play => {
                let mut reload_path: Option<(String, u64)> = None;
                {
                    let mut st = lock_state();
                    if st.snapshot.current_path.is_some() && !st.snapshot.is_playing {
                        let sink_exhausted = active_sink
                            .as_ref()
                            .map(|s| s.empty())
                            .unwrap_or(false);
                        if st.snapshot.is_completed || sink_exhausted {
                            if let Some(ref path) = st.snapshot.current_path {
                                reload_path = Some((path.clone(), st.snapshot.duration_ms));
                            }
                        } else {
                            if let Some(ref sink) = active_sink {
                                sink.play();
                            }
                            st.snapshot.is_playing = true;
                            st.snapshot.is_completed = false;
                            st.anchor_instant = Some(Instant::now());
                        }
                    }
                }
                if let Some((path, dur)) = reload_path {
                    if let Some(old_sink) = active_sink.take() {
                        old_sink.stop();
                    }
                    let mut st = lock_state();
                    let volume = st.snapshot.volume;
                    let speed = st.snapshot.speed;
                    if let Some((_, ref handle)) = stream_pair {
                        if let Ok(file) = File::open(&path) {
                            if let Ok(decoder) = Decoder::new(BufReader::new(file)) {
                                if let Ok(sink) = Sink::try_new(handle) {
                                    sink.set_volume(volume);
                                    sink.set_speed(speed);
                                    sink.append(decoder);
                                    sink.play();
                                    active_sink = Some(sink);
                                    st.anchor_position_ms = 0;
                                    st.snapshot.position_ms = 0;
                                    st.snapshot.duration_ms = dur;
                                    st.snapshot.is_playing = true;
                                    st.snapshot.is_completed = false;
                                    st.anchor_instant = Some(Instant::now());
                                }
                            }
                        }
                    } else {
                        st.anchor_position_ms = 0;
                        st.snapshot.position_ms = 0;
                        st.snapshot.duration_ms = dur;
                        st.snapshot.is_playing = true;
                        st.snapshot.is_completed = false;
                        st.anchor_instant = Some(Instant::now());
                    }
                }
            }
            AudioCommand::Pause => {
                let mut st = lock_state();
                if st.snapshot.is_playing {
                    let pos = st.current_position_ms();
                    if let Some(ref sink) = active_sink {
                        sink.pause();
                    }
                    st.anchor_position_ms = pos;
                    st.snapshot.position_ms = pos;
                    st.snapshot.is_playing = false;
                    st.anchor_instant = None;
                }
            }
            AudioCommand::Stop => {
                if let Some(old_sink) = active_sink.take() {
                    old_sink.stop();
                }
                let mut st = lock_state();
                st.snapshot.is_playing = false;
                st.snapshot.is_completed = false;
                st.snapshot.position_ms = 0;
                st.anchor_position_ms = 0;
                st.anchor_instant = None;
            }
            AudioCommand::Seek(target_ms) => {
                let mut st = lock_state();
                let clamped = if st.snapshot.duration_ms > 0 {
                    target_ms.min(st.snapshot.duration_ms)
                } else {
                    target_ms
                };
                if let Some(ref sink) = active_sink {
                    let _ = sink.try_seek(Duration::from_millis(clamped));
                }
                st.anchor_position_ms = clamped;
                st.snapshot.position_ms = clamped;
                st.snapshot.is_completed = false;
                if st.snapshot.is_playing {
                    st.anchor_instant = Some(Instant::now());
                }
            }
            AudioCommand::SetVolume(vol) => {
                let clamped = vol.clamp(0.0, 1.5);
                if let Some(ref sink) = active_sink {
                    sink.set_volume(clamped);
                }
                let mut st = lock_state();
                st.snapshot.volume = clamped;
            }
            AudioCommand::SetSpeed(spd) => {
                let clamped = spd.clamp(0.25, 3.0);
                let mut st = lock_state();
                let pos = st.current_position_ms();
                if let Some(ref sink) = active_sink {
                    sink.set_speed(clamped);
                }
                st.anchor_position_ms = pos;
                if st.snapshot.is_playing {
                    st.anchor_instant = Some(Instant::now());
                }
                st.snapshot.speed = clamped;
            }
            AudioCommand::SyncState(done) => {
                let sink_empty = active_sink.as_ref().map(|s| s.empty());
                let mut st = lock_state();
                st.refresh(sink_empty);
                let _ = done.send(());
            }
        }
    }
}

#[cfg(target_os = "android")]
fn run_audio_worker(rx: mpsc::Receiver<AudioCommand>) {
    while let Ok(cmd) = rx.recv() {
        match cmd {
            AudioCommand::LoadAndPlay {
                file_path,
                duration_ms,
                reply,
            } => {
                let mut st = lock_state();
                st.snapshot.current_path = Some(file_path);
                st.snapshot.duration_ms = duration_ms;
                st.snapshot.position_ms = 0;
                st.snapshot.is_playing = true;
                st.snapshot.is_completed = false;
                st.anchor_position_ms = 0;
                st.anchor_instant = Some(Instant::now());
                let _ = reply.send(Ok(()));
            }
            AudioCommand::Play => {
                let mut st = lock_state();
                st.snapshot.is_playing = true;
                st.anchor_instant = Some(Instant::now());
            }
            AudioCommand::Pause => {
                let mut st = lock_state();
                let pos = st.current_position_ms();
                st.anchor_position_ms = pos;
                st.snapshot.position_ms = pos;
                st.snapshot.is_playing = false;
                st.anchor_instant = None;
            }
            AudioCommand::Stop => {
                let mut st = lock_state();
                st.snapshot.is_playing = false;
                st.snapshot.position_ms = 0;
                st.anchor_position_ms = 0;
                st.anchor_instant = None;
            }
            AudioCommand::Seek(target_ms) => {
                let mut st = lock_state();
                st.anchor_position_ms = target_ms;
                st.snapshot.position_ms = target_ms;
                if st.snapshot.is_playing {
                    st.anchor_instant = Some(Instant::now());
                }
            }
            AudioCommand::SetVolume(vol) => {
                let mut st = lock_state();
                st.snapshot.volume = vol.clamp(0.0, 1.5);
            }
            AudioCommand::SetSpeed(spd) => {
                let mut st = lock_state();
                st.snapshot.speed = spd.clamp(0.25, 3.0);
            }
            AudioCommand::SyncState(done) => {
                let mut st = lock_state();
                st.refresh(None);
                let _ = done.send(());
            }
        }
    }
}

#[frb(sync)]
pub fn native_player_load_and_play(
    file_path: String,
    duration_ms_hint: u64,
) -> Result<NativePlaybackSnapshot, String> {
    let path = Path::new(&file_path);
    if !path.is_file() {
        return Err(format!("Audio file does not exist: {file_path}"));
    }

    let duration_ms = if duration_ms_hint > 0 {
        duration_ms_hint
    } else {
        Probe::open(path)
            .ok()
            .and_then(|p| p.read().ok())
            .map(|t| t.properties().duration().as_millis() as u64)
            .unwrap_or(0)
    };

    let tx = ensure_audio_thread();
    let (reply_tx, reply_rx) = mpsc::channel();
    tx.send(AudioCommand::LoadAndPlay {
        file_path,
        duration_ms,
        reply: reply_tx,
    })
    .map_err(|e| format!("Audio worker disconnected: {e}"))?;

    reply_rx
        .recv_timeout(Duration::from_secs(5))
        .map_err(|e| format!("Audio load timed out: {e}"))??;

    Ok(native_player_get_snapshot())
}

#[frb(sync)]
pub fn native_player_play() -> NativePlaybackSnapshot {
    let tx = ensure_audio_thread();
    let _ = tx.send(AudioCommand::Play);
    native_player_get_snapshot()
}

#[frb(sync)]
pub fn native_player_pause() -> NativePlaybackSnapshot {
    let tx = ensure_audio_thread();
    let _ = tx.send(AudioCommand::Pause);
    native_player_get_snapshot()
}

#[frb(sync)]
pub fn native_player_stop() -> NativePlaybackSnapshot {
    let tx = ensure_audio_thread();
    let _ = tx.send(AudioCommand::Stop);
    native_player_get_snapshot()
}

#[frb(sync)]
pub fn native_player_seek(position_ms: u64) -> NativePlaybackSnapshot {
    let tx = ensure_audio_thread();
    let _ = tx.send(AudioCommand::Seek(position_ms));
    native_player_get_snapshot()
}

#[frb(sync)]
pub fn native_player_set_volume(volume: f32) -> NativePlaybackSnapshot {
    let tx = ensure_audio_thread();
    let _ = tx.send(AudioCommand::SetVolume(volume));
    native_player_get_snapshot()
}

#[frb(sync)]
pub fn native_player_set_speed(speed: f32) -> NativePlaybackSnapshot {
    let tx = ensure_audio_thread();
    let _ = tx.send(AudioCommand::SetSpeed(speed));
    native_player_get_snapshot()
}

#[frb(sync)]
pub fn native_player_get_snapshot() -> NativePlaybackSnapshot {
    let tx = ensure_audio_thread();
    let (done_tx, done_rx) = mpsc::channel();
    if tx.send(AudioCommand::SyncState(done_tx)).is_ok() {
        let _ = done_rx.recv_timeout(Duration::from_millis(250));
    }
    lock_state().snapshot.clone()
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::api::scanner::generate_test_wav_file;
    use tempfile::tempdir;

    #[test]
    fn test_native_player_lifecycle() {
        let dir = tempdir().expect("tempdir");
        let wav = dir.path().join("test_tone.wav");
        let wav_str = wav.to_string_lossy().to_string();
        assert!(generate_test_wav_file(wav_str.clone(), 1200));

        let snap = native_player_load_and_play(wav_str.clone(), 1200).expect("load and play");
        assert_eq!(snap.current_path.as_deref(), Some(wav_str.as_str()));
        assert!(snap.is_playing);
        assert_eq!(snap.duration_ms, 1200);

        let sought = native_player_seek(600);
        assert!(sought.position_ms >= 590 && sought.position_ms <= 750);

        let paused = native_player_pause();
        assert!(!paused.is_playing);

        let stopped = native_player_stop();
        assert!(!stopped.is_playing);
        assert_eq!(stopped.position_ms, 0);
    }
}
