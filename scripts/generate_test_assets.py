"""Generate small, real audio samples used by Rust and Flutter tests.

Requires PyAV and Pillow (see docs/phase-2-report.md). The generated files are
checked in so CI and other developers do not need those dependencies.

Usage:
    python scripts/generate_test_assets.py
"""

from __future__ import annotations

import math
import struct
from pathlib import Path

import av
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "test_assets" / "samples"

DURATION_SECONDS = 3
SAMPLE_RATE = 44_100
CHANNELS = 2


def pcm_sine(rate: int = SAMPLE_RATE) -> bytes:
    frames = rate * DURATION_SECONDS
    data = bytearray()
    for index in range(frames):
        # Quiet 440 Hz tone so the samples stay small and pleasant.
        value = int(0.12 * 32767 * math.sin(2 * math.pi * 440 * index / rate))
        data += struct.pack("<hh", value, value)
    return bytes(data)


def encode(path: Path, codec: str, format_name: str) -> None:
    rate = 48_000 if codec == "libopus" else SAMPLE_RATE
    with av.open(str(path), "w", format=format_name) as container:
        stream = container.add_stream(codec, rate=rate)
        if codec == "vorbis":
            # The native Vorbis encoder is marked experimental.
            stream.codec_context.options = {"strict": "-2"}
        stream.layout = "stereo"
        if codec == "flac":
            stream.format = "s16"
        frame = av.AudioFrame(
            format="s16", layout="stereo", samples=rate * DURATION_SECONDS
        )
        frame.sample_rate = rate
        frame.pts = 0
        frame.planes[0].update(pcm_sine(rate))
        container.mux(stream.encode(frame))
        container.mux(stream.encode(None))
    print(f"wrote {path.name}: {path.stat().st_size} bytes")


def cover_art() -> None:
    size = 600
    image = Image.new("RGB", (size, size), "#241b3a")
    draw = ImageDraw.Draw(image)
    for y in range(size):
        ratio = y / size
        draw.line(
            [(0, y), (size, y)],
            fill=(
                int(58 + 90 * ratio),
                int(38 + 55 * ratio),
                int(96 + 100 * ratio),
            ),
        )
    draw.ellipse((190, 190, 410, 410), fill="#d9ccff")
    draw.ellipse((255, 255, 345, 345), fill="#241b3a")
    draw.rectangle((0, 520, size, size), fill="#0f0c18")
    draw.text((36, 548), "MusicTag Studio", fill="#f4f0ff")
    image.save(OUT / "cover.png", optimize=True)
    image.save(OUT / "cover.jpg", quality=88, optimize=True)
    print("wrote cover.png / cover.jpg")


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    encode(OUT / "silence.mp3", "libmp3lame", "mp3")
    encode(OUT / "silence.flac", "flac", "flac")
    encode(OUT / "silence.m4a", "aac", "ipod")
    encode(OUT / "silence.ogg", "vorbis", "ogg")
    encode(OUT / "silence.opus", "libopus", "ogg")
    encode(OUT / "silence.wav", "pcm_s16le", "wav")
    encode(OUT / "silence.aac", "aac", "adts")
    cover_art()


if __name__ == "__main__":
    main()
