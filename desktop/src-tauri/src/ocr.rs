//! "Grab text": the Windows snipping overlay plus the built-in, offline OCR engine.

use std::time::{Duration, Instant};
use windows::Graphics::Imaging::{BitmapPixelFormat, SoftwareBitmap};
use windows::Media::Ocr::OcrEngine;
use windows::Storage::Streams::DataWriter;
use windows::Win32::System::DataExchange::GetClipboardSequenceNumber;

/// Opens the region selector. True once a new item lands on the clipboard, false if the user gives up.
pub fn snip() -> Result<bool, String> {
    let before = unsafe { GetClipboardSequenceNumber() };
    std::process::Command::new("explorer.exe").arg("ms-screenclip:").spawn().map_err(|e| e.to_string())?;
    let start = Instant::now();
    while start.elapsed() < Duration::from_secs(45) {
        std::thread::sleep(Duration::from_millis(200));
        if unsafe { GetClipboardSequenceNumber() } != before {
            std::thread::sleep(Duration::from_millis(250)); // let every format arrive
            return Ok(true);
        }
    }
    Ok(false)
}

pub fn recognize(rgba: &[u8], width: u32, height: u32) -> windows::core::Result<String> {
    let mut bgra = rgba.to_vec();
    for px in bgra.chunks_exact_mut(4) {
        px.swap(0, 2);
    }
    let writer = DataWriter::new()?;
    writer.WriteBytes(&bgra)?;
    let bitmap =
        SoftwareBitmap::CreateCopyFromBuffer(&writer.DetachBuffer()?, BitmapPixelFormat::Bgra8, width as i32, height as i32)?;
    let result = OcrEngine::TryCreateFromUserProfileLanguages()?.RecognizeAsync(&bitmap)?.get()?;
    let mut lines = Vec::new();
    for line in result.Lines()? {
        lines.push(line.Text()?.to_string());
    }
    Ok(lines.join("\n"))
}
