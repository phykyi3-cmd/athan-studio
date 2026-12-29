#!/usr/bin/env python3
"""
Persistent Warm Nara Mini v1 ONNX Worker for Athan Studio Backend.
Powered by Nara Mini v1 (https://naraaudio.app, Apache 2.0).
Caches ONNX encoder/decoder sessions per voice in memory for ultra-fast Burmese + English synthesis!
"""

from __future__ import annotations

import json
import os
import re
import subprocess
import sys
import tempfile
import traceback
import wave
from pathlib import Path

import numpy as np
import onnxruntime as ort

MODEL_ROOT = Path(
    os.environ.get(
        "NARA_MODEL_DIR",
        str(Path(__file__).resolve().parent.parent / "models" / "nara-mini-v1"),
    )
)
if str(MODEL_ROOT) not in sys.path:
    sys.path.insert(0, str(MODEL_ROOT))

from frontend.english import to_tokens
from frontend.my_numbers import verbalize
from frontend.nara_frontend import phonemize, prepare_names

from collections import OrderedDict

VALID_VOICES = {"shoon", "thazin", "ko-banyar", "htet-myat"}
MAX_CACHED_VOICES = max(1, int(os.environ.get("NARA_MAX_CACHED_VOICES", "2")))
VOICE_CACHE: OrderedDict[str, tuple[dict, ort.InferenceSession, ort.InferenceSession]] = OrderedDict()


def split_speech(text: str, limit: int = 190) -> list[str]:
    units: list[str] = []
    for sentence in re.split(r"(?<=[။!?…\n])\s*", text):
        for clause in re.split(r"(?<=၊)\s*", sentence):
            while len(clause) > limit:
                cut = clause.rfind(" ", 0, limit)
                if cut <= 0:
                    cut = limit
                units.append(clause[:cut])
                clause = clause[cut:].strip()
            if clause.strip():
                units.append(clause.strip())
    pieces: list[str] = []
    current = ""
    for unit in units:
        if current and len(current) + 1 + len(unit) > limit:
            pieces.append(current)
            current = unit
        else:
            current = f"{current} {unit}".strip()
    if current:
        pieces.append(current)
    return pieces


def get_voice_session(voice: str, threads: int = 4):
    if voice not in VALID_VOICES:
        voice = "shoon"
    if voice in VOICE_CACHE:
        VOICE_CACHE.move_to_end(voice)
        return VOICE_CACHE[voice]

    model_folder = MODEL_ROOT / "onnx" / voice
    if not (model_folder / "encoder.onnx").exists():
        raise FileNotFoundError(f"Nara voice model missing: {model_folder}")

    while len(VOICE_CACHE) >= MAX_CACHED_VOICES:
        VOICE_CACHE.popitem(last=False)

    metadata = json.loads((model_folder / "voice.json").read_text(encoding="utf-8"))
    options = ort.SessionOptions()
    options.intra_op_num_threads = threads
    options.inter_op_num_threads = 1
    encoder = ort.InferenceSession(
        str(model_folder / "encoder.onnx"), options, providers=["CPUExecutionProvider"]
    )
    decoder = ort.InferenceSession(
        str(model_folder / "decoder.onnx"), options, providers=["CPUExecutionProvider"]
    )
    VOICE_CACHE[voice] = (metadata, encoder, decoder)
    return VOICE_CACHE[voice]


def synthesize_voice(voice: str, text: str, speed: float = 1.0, threads: int = 4) -> np.ndarray:
    if not text.strip():
        raise ValueError("Text must contain speech")
    metadata, encoder, decoder = get_voice_session(voice, threads=threads)
    normalized = verbalize(text)
    audio: list[np.ndarray] = []
    safe_speed = max(0.75, min(1.35, float(speed or 1.0)))

    for piece in split_speech(normalized):
        chars = phonemize(to_tokens(prepare_names(piece)))
        tokens = [metadata["vocab"][c] for c in chars if c in metadata["vocab"]]
        if not tokens:
            continue
        if len(tokens) > 508:
            tokens = tokens[:508]
        index = int(np.argmin(np.abs(np.asarray(metadata["centers"]) - len(tokens))))
        style = np.asarray([metadata["styles"][index]], dtype=np.float32)
        durations, prosody, encoded_text = encoder.run(
            ["durations", "prosody", "text"],
            {"tokens": np.asarray([[0, *tokens, 0]], dtype=np.int64), "style": style},
        )
        dur_vals = durations[0].astype(np.float32)
        if abs(safe_speed - 1.0) > 0.02:
            dur_vals = np.maximum(1, np.round(dur_vals / safe_speed)).astype(np.int64)
        else:
            dur_vals = np.maximum(1, np.round(dur_vals)).astype(np.int64)

        if not 1 <= int(dur_vals.sum()) <= 24000:
            raise ValueError("Invalid predicted duration")

        samples = decoder.run(
            None,
            {
                "prosody": np.repeat(prosody, dur_vals, axis=2),
                "text": np.repeat(encoded_text, dur_vals, axis=2),
                "style": style,
            },
        )[0].reshape(-1)
        if samples.size < 1200 or not np.isfinite(samples).all():
            continue
        if audio:
            audio.append(np.zeros(4800, dtype=np.float32))
        audio.append(samples)

    if not audio:
        raise ValueError("Nara Mini v1 produced empty audio")
    return np.clip(np.concatenate(audio), -1.0, 1.0)


def main() -> int:
    real_stdout = sys.stdout
    sys.stdout = sys.stderr

    ffmpeg_bin = os.environ.get("FFMPEG_PATH") or "/Users/sithu/bin/ffmpeg"
    if not Path(ffmpeg_bin).exists():
        ffmpeg_bin = "ffmpeg"

    # Pre-warm default voice if available
    available = [v for v in sorted(VALID_VOICES) if (MODEL_ROOT / "onnx" / v / "encoder.onnx").exists()]
    real_stdout.write(json.dumps({"ready": True, "voices": available}) + "\n")
    real_stdout.flush()

    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue
        req_id = None
        try:
            req = json.loads(line)
            req_id = req.get("id")
            voice = str(req.get("voice") or "shoon").strip().lower()
            text = str(req.get("text") or "").strip()
            speed = float(req.get("speed") or 1.0)
            out_path = str(req["outPath"])

            samples = synthesize_voice(voice, text, speed=speed)
            with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tf:
                tmp_wav = tf.name
            try:
                with wave.open(tmp_wav, "wb") as wf:
                    wf.setparams((1, 2, 24000, 0, "NONE", "not compressed"))
                    wf.writeframes((samples * 32767).astype("<i2").tobytes())

                subprocess.run(
                    [
                        ffmpeg_bin,
                        "-y",
                        "-i",
                        tmp_wav,
                        "-af",
                        "highpass=f=65,loudnorm=I=-15:TP=-1.5:LRA=9,alimiter=limit=0.95",
                        "-ar",
                        "44100",
                        "-ac",
                        "1",
                        "-b:a",
                        "160k",
                        out_path,
                    ],
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    check=True,
                )
            finally:
                if os.path.exists(tmp_wav):
                    os.unlink(tmp_wav)

            real_stdout.write(
                json.dumps(
                    {
                        "id": req_id,
                        "ok": True,
                        "outPath": out_path,
                        "durationSec": round(float(samples.size) / 24000.0, 2),
                    }
                )
                + "\n"
            )
            real_stdout.flush()
        except Exception as exc:
            real_stdout.write(
                json.dumps(
                    {
                        "id": req_id,
                        "ok": False,
                        "error": str(exc),
                        "trace": traceback.format_exc()[-400:],
                    }
                )
                + "\n"
            )
            real_stdout.flush()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
