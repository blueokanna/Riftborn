#![windows_subsystem = "windows"]

use std::env;
use std::fs::{self, File};
use std::io::{self, BufReader, Read, Seek, SeekFrom};
use std::path::{Component, Path, PathBuf};
use std::process::{self, Command};
use std::time::{SystemTime, UNIX_EPOCH};

const MAGIC: &[u8; 8] = b"RIFTEXE1";

struct Runtime(PathBuf);

impl Runtime {
    fn create() -> io::Result<Self> {
        let stamp = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap_or_default()
            .as_nanos();
        let path = env::temp_dir().join(format!("Riftborn-{}-{stamp}", process::id()));
        fs::create_dir(&path)?;
        Ok(Self(path))
    }
}

impl Drop for Runtime {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.0);
    }
}

fn invalid_payload() -> io::Error {
    io::Error::new(io::ErrorKind::InvalidData, "游戏资源包损坏")
}

fn read<const N: usize>(source: &mut impl Read) -> io::Result<[u8; N]> {
    let mut bytes = [0; N];
    source.read_exact(&mut bytes)?;
    Ok(bytes)
}

fn unpack(directory: &Path) -> io::Result<()> {
    let mut exe = BufReader::new(File::open(env::current_exe()?)?);
    let end = exe.seek(SeekFrom::End(-16))?;
    let start = u64::from_le_bytes(read(&mut exe)?);
    if &read(&mut exe)? != MAGIC || start >= end {
        return Err(invalid_payload());
    }
    exe.seek(SeekFrom::Start(start))?;
    let mut payload = exe.take(end - start);
    let count = u32::from_le_bytes(read(&mut payload)?);
    for _ in 0..count {
        let length = u16::from_le_bytes(read(&mut payload)?) as usize;
        let bytes = u64::from_le_bytes(read(&mut payload)?);
        let mut name = vec![0; length];
        payload.read_exact(&mut name)?;
        let name = std::str::from_utf8(&name).map_err(|_| invalid_payload())?;
        let relative = Path::new(name);
        if name.is_empty()
            || name.contains([':', '\\', '\0'])
            || relative
                .components()
                .any(|part| !matches!(part, Component::Normal(_)))
            || bytes > payload.limit()
        {
            return Err(invalid_payload());
        }
        let target = directory.join(relative);
        fs::create_dir_all(target.parent().ok_or_else(invalid_payload)?)?;
        let mut output = File::create_new(target)?;
        if io::copy(&mut (&mut payload).take(bytes), &mut output)? != bytes {
            return Err(invalid_payload());
        }
    }
    if payload.limit() != 0 {
        return Err(invalid_payload());
    }
    Ok(())
}

fn launch() -> io::Result<i32> {
    let runtime = Runtime::create()?;
    unpack(&runtime.0)?;
    let status = Command::new(runtime.0.join("riftborn.exe"))
        .current_dir(&runtime.0)
        .args(env::args_os().skip(1))
        .status()?;
    if !status.success() {
        return Err(io::Error::other(format!("游戏进程已退出（{status}）")));
    }
    Ok(0)
}

#[link(name = "user32")]
extern "system" {
    fn MessageBoxW(window: isize, text: *const u16, title: *const u16, style: u32) -> i32;
}

fn main() {
    match launch() {
        Ok(code) => process::exit(code),
        Err(error) => {
            let title: Vec<_> = "隙生 · Riftborn\0".encode_utf16().collect();
            let text: Vec<_> = format!("启动失败。\r\n{error}\0").encode_utf16().collect();
            unsafe {
                MessageBoxW(0, text.as_ptr(), title.as_ptr(), 0x10);
            }
            process::exit(1);
        }
    }
}
