#!/usr/bin/env python3
"""
Persistent Warm F5-Myanmar-TTS Worker for Athan Studio Backend.
- Transliterates English/Latin words into spoken Myanmar phonetics BEFORE duration math
  so F5-Myanmar-TTS never miscalculates syllable duration or slurs Burmese words!
- Splits long Burmese text into crisp 32-48 character short phrases for clear articulation.
- Uses steps=36, cfg_strength=2.2, and clean <=6.2s reference audio alignment.
"""

from __future__ import annotations

import json
import os
import re
import subprocess
import sys
import tempfile
import traceback
from pathlib import Path

import soundfile as sf
import torch
import torchaudio


def _sf_load(fp, *a, **kw):
    d, sr = sf.read(str(fp), dtype="float32", always_2d=True)
    return torch.from_numpy(d.T.copy()), sr


def _sf_save(fp, src, sr, *a, **kw):
    arr = src.detach().cpu().numpy()
    if arr.ndim == 2:
        arr = arr.T
    sf.write(str(fp), arr, sr)


torchaudio.load = _sf_load
torchaudio.save = _sf_save

MM_DIGITS = str.maketrans("၀၁၂၃၄၅၆၇၈၉", "0123456789")
BURMESE_ONES = ["", "တစ်", "နှစ်", "သုံး", "လေး", "ငါး", "ခြောက်", "ခုနစ်", "ရှစ်", "ကိုး"]

# Common English tech/creator words transliterated to natural spoken Burmese phonetics
ENGLISH_TO_BURMESE = {
    "studio": "စတူဒီယို",
    "ai": "အေအိုင်",
    "app": "အက်ပ်",
    "application": "အက်ပလီကေးရှင်း",
    "youtube": "ယူကျူ့",
    "tiktok": "တစ်တော့",
    "facebook": "ဖေ့စ်ဘွတ်ခ်",
    "instagram": "အင်စတာဂရမ်",
    "telegram": "တယ်လီဂရမ်",
    "messenger": "မက်ဆင်ဂျာ",
    "voice": "ဗွိုက်စ်",
    "clone": "ကလုန်း",
    "cloning": "ကလုန်းနင်း",
    "pro": "ပရို",
    "free": "ဖရီး",
    "premium": "ပရီမီယံ",
    "api": "အေပီအိုင်",
    "key": "ကီး",
    "keys": "ကီး",
    "video": "ဗီဒီယို",
    "audio": "အော်ဒီယို",
    "podcast": "ပေါ့ဒ်ကတ်",
    "online": "အွန်လိုင်း",
    "offline": "အော့ဖ်လိုင်း",
    "phone": "ဖုန်း",
    "android": "အန်းဒရွိုက်",
    "iphone": "အိုင်ဖုန်း",
    "mobile": "မိုဘိုင်း",
    "mic": "မိုက်",
    "microphone": "မိုက်ခရိုဖုန်း",
    "filter": "ဖေလ်တာ",
    "noise": "နွိုက်စ်",
    "ok": "အိုကေ",
    "okay": "အိုကေ",
    "hello": "ဟယ်လို",
    "hi": "ဟိုင်း",
    "test": "တက်စ်",
    "testing": "တက်စတင်း",
    "demo": "ဒီမို",
    "cloud": "ကလောက်ဒ်",
    "credit": "ခရက်ဒစ်",
    "credits": "ခရက်ဒစ်",
    "gemini": "ဂျီမီနိုင်း",
    "elevenlabs": "အီလဲဗင်းလက်ဘ်",
    "fish": "ဖစ်ရှ်",
    "athan": "အသံ",
    "myanmar": "မြန်မာ",
    "burmese": "မြန်မာ",
    "english": "အင်္ဂလိပ်",
    "flow": "ဖလိုး",
    "version": "ဗားရှင်း",
    "feature": "ဖီချာ",
    "features": "ဖီချာ",
    "reel": "ရီးလ်",
    "reels": "ရီးလ်",
    "shorts": "ရှော့စ်",
    "content": "ကွန်တန့်",
    "creator": "ခရီအေတာ",
    "banter": "ဘန်တာ",
    "story": "စတိုရီ",
    "comedy": "ကော်မဒီ",
    "news": "နယူးစ်",
    "hype": "ဟိုက်ပ်",
    "download": "ဒေါင်းလုဒ်",
    "upload": "အပ်လုဒ်",
    "link": "လင့်ခ်",
    "share": "ရှဲ",
    "like": "လိုက်ခ်",
    "subscribe": "ဆပ်စခရိုက်",
    "comment": "ကွန်မန့်",
    "kbzpay": "ကေပေး",
    "wavepay": "ဝေ့ဖ်ပေး",
    "kpay": "ကေပေး",
    "wifi": "ဝိုင်ဖိုင်",
    "internet": "အင်တာနက်",
    "google": "ဂူဂယ်",
    "text": "တက်စ်",
    "speech": "စပိချ်",
    "tts": "တီတီအက်စ်",
    "srt": "အက်စ်အာတီ",
    "mp3": "အမ်ပီသရီး",
    "wav": "ဝေ့ဖ်",
}

LETTER_TO_BURMESE = {
    "a": "အေ", "b": "ဘီ", "c": "စီ", "d": "ဒီ", "e": "အီး", "f": "အက်ဖ်",
    "g": "ဂျီ", "h": "အိတ်ချ်", "i": "အိုင်", "j": "ဂျေ", "k": "ကေ", "l": "အယ်လ်",
    "m": "အမ်", "n": "အန်", "o": "အို", "p": "ပီ", "q": "ကျူ", "r": "အာ",
    "s": "အက်စ်", "t": "တီ", "u": "ယူ", "v": "ဗွီ", "w": "ဒဗလျူ", "x": "အိတ်စ်",
    "y": "ဝိုင်", "z": "ဇက်",
}

STUDIO_MIC_AF = (
    "highpass=f=82,"
    "afftdn=nf=-26:tn=1,"
    "equalizer=f=160:width_type=o:width=1.0:g=2.2,"
    "equalizer=f=360:width_type=o:width=1.0:g=-1.8,"
    "equalizer=f=3200:width_type=o:width=1.2:g=2.6,"
    "acompressor=threshold=-17dB:ratio=2.6:attack=6:release=90,"
    "alimiter=limit=0.94"
)

DEFAULT_FALLBACK_REF_TEXT = (
    "မင်္ဂလာပါ ခင်ဗျာ ဒါက ကျွန်တော့်ရဲ့ ကိုယ်ပိုင်အသံ နမူနာ ဖြစ်ပါတယ်"
)


def int_to_burmese(n: int) -> str:
    if n == 0:
        return "သုည"
    parts = []
    if n >= 1000:
        parts.append(BURMESE_ONES[n // 1000] + ("ထောင့်" if n % 1000 else "ထောင်"))
        n %= 1000
    if n >= 100:
        parts.append(BURMESE_ONES[n // 100] + ("ရာ့" if n % 100 else "ရာ"))
        n %= 100
    if n >= 10:
        parts.append(BURMESE_ONES[n // 10] + ("ဆယ့်" if n % 10 else "ဆယ်"))
        n %= 10
    if n > 0:
        parts.append(BURMESE_ONES[n])
    return "".join(parts)


def transliterate_english_word(match: re.Match[str]) -> str:
    word = match.group(0)
    low = word.lower()
    if low in ENGLISH_TO_BURMESE:
        return f" {ENGLISH_TO_BURMESE[low]} "
    # Short acronyms (<=4 chars) spelled out cleanly in Burmese letters
    if len(low) <= 4:
        return " " + "".join(LETTER_TO_BURMESE.get(ch, "") for ch in low) + " "
    # Strip unknown long Latin tokens cleanly into phonetic syllables rather than crashing duration math
    rough = (
        low.replace("tion", "ရှင်း")
        .replace("ing", "အင်း")
        .replace("ch", "ချ်")
        .replace("sh", "ရှ်")
        .replace("th", "သ")
        .replace("ph", "ဖ")
    )
    out = "".join(LETTER_TO_BURMESE.get(ch, ch) if ch.isascii() and ch.isalpha() else ch for ch in rough)
    return f" {out} "


def normalize_burmese(text: str) -> str:
    t = text.translate(MM_DIGITS)
    t = re.sub(r"[A-Za-z][A-Za-z0-9]*", transliterate_english_word, t)
    t = re.sub(r"\b\d{1,4}\b", lambda m: int_to_burmese(int(m.group(0))), t)
    t = re.sub(r"[—–\-_/*#]+", " ", t)
    t = re.sub(r"\s+", " ", t).strip()
    return t


def split_clauses(text: str, max_chars: int = 48) -> list[str]:
    """
    Split Burmese text into crisp short phrases (30-48 chars) so F5-Myanmar-TTS
    articulates every consonant and tone cleanly with zero mid-sentence slurring.
    """
    raw_parts = [p.strip() for p in re.split(r"(?<=[။?!\n])", text) if p.strip()]
    clauses: list[str] = []

    def emit_chunk(s: str) -> None:
        s = s.strip()
        if not s:
            return
        if len(s) <= max_chars:
            clauses.append(s)
            return
        words = s.split(" ")
        buf = ""
        for w in words:
            if not buf:
                buf = w
            elif len(buf) + 1 + len(w) <= max_chars:
                buf = f"{buf} {w}"
            else:
                clauses.append(buf.strip())
                buf = w
        if buf:
            clauses.append(buf.strip())

    for part in raw_parts:
        if len(part) <= max_chars:
            clauses.append(part)
        else:
            subs = [s.strip() for s in re.split(r"(?<=[၊,])", part) if s.strip()]
            for sub in subs:
                emit_chunk(sub)

    return clauses or [text.strip()]


def main() -> int:
    real_stdout = sys.stdout
    sys.stdout = sys.stderr

    from f5_myanmar_tts import MyanmarTTS

    device = "mps" if torch.backends.mps.is_available() else "cpu"
    ffmpeg_bin = os.environ.get("FFMPEG_PATH") or "/Users/sithu/bin/ffmpeg"
    if not Path(ffmpeg_bin).exists():
        ffmpeg_bin = "ffmpeg"

    tts = MyanmarTTS(device=device)
    real_stdout.write(json.dumps({"ready": True, "device": device}) + "\n")
    real_stdout.flush()

    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue
        req_id = None
        try:
            req = json.loads(line)
            req_id = req.get("id")
            text = normalize_burmese(req.get("text", ""))
            ref_audio = req.get("refAudio")
            ref_text = normalize_burmese(req.get("refText") or "") or DEFAULT_FALLBACK_REF_TEXT
            out_path = req["outPath"]
            speed = float(req.get("speed", 0.94))
            steps = int(req.get("steps", 30))
            cfg_strength = float(req.get("cfgStrength", 1.75))

            if not text:
                raise ValueError("Empty synthesis text")

            clauses = split_clauses(text, max_chars=75)
            with tempfile.TemporaryDirectory(prefix="athan_f5_") as tmp:
                tmp_dir = Path(tmp)
                seg_files = []

                clean_ref = None
                if ref_audio and Path(ref_audio).exists():
                    clean_ref = str(tmp_dir / "ref_24k.wav")
                    # Add 0.25s trailing silence pad so ref_text ALWAYS finishes cleanly inside ref_len (zero bleed!)
                    subprocess.run(
                        [
                            ffmpeg_bin, "-y", "-i", str(ref_audio),
                            "-t", "6.2",
                            "-af", (
                                "highpass=f=88,afftdn=nf=-24:tn=1,"
                                "silenceremove=start_periods=1:start_threshold=-45dB:start_silence=0.05,"
                                "apad=pad_dur=0.28"
                            ),
                            "-ar", "24000", "-ac", "1", clean_ref,
                        ],
                        stdout=subprocess.DEVNULL,
                        stderr=subprocess.DEVNULL,
                        check=True,
                    )

                for idx, clause in enumerate(clauses):
                    raw_wav = tmp_dir / f"raw_{idx:03d}.wav"
                    # Slightly slower sec_per_syllable gives every Burmese consonant crisp articulation
                    orig_clean = tts.clean_burmese_text
                    tts.clean_burmese_text = lambda s, speed=1.0: orig_clean(
                        s, sec_per_syllable=0.31, tail_buffer=0.55, speed=speed
                    )
                    try:
                        tts.speak(
                            clause,
                            output_file=str(raw_wav),
                            ref_audio=clean_ref,
                            ref_text=ref_text if clean_ref else None,
                            speed=speed,
                            steps=steps,
                            cfg_strength=cfg_strength,
                        )
                    finally:
                        tts.clean_burmese_text = orig_clean
                    seg_wav = tmp_dir / f"seg_{idx:03d}.wav"
                    pad_sec = 0.24 if clause.endswith(("။", "?", "!")) else 0.14
                    subprocess.run(
                        [
                            ffmpeg_bin, "-y", "-i", str(raw_wav),
                            "-af", (
                                "silenceremove=start_periods=1:start_threshold=-48dB:start_silence=0.04,"
                                "areverse,silenceremove=start_periods=1:start_threshold=-48dB:start_silence=0.06,areverse,"
                                f"apad=pad_dur={pad_sec:.2f}"
                            ),
                            "-ar", "44100", "-ac", "1", str(seg_wav),
                        ],
                        stdout=subprocess.DEVNULL,
                        stderr=subprocess.DEVNULL,
                        check=True,
                    )
                    seg_files.append(seg_wav)

                concat_txt = tmp_dir / "concat.txt"
                concat_txt.write_text(
                    "\n".join(f"file '{p.resolve()}'" for p in seg_files),
                    encoding="utf-8",
                )
                merged = tmp_dir / "merged.wav"
                subprocess.run(
                    [ffmpeg_bin, "-y", "-f", "concat", "-safe", "0", "-i", str(concat_txt), "-c", "copy", str(merged)],
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    check=True,
                )
                Path(out_path).parent.mkdir(parents=True, exist_ok=True)
                subprocess.run(
                    [
                        ffmpeg_bin, "-y", "-i", str(merged),
                        "-af", STUDIO_MIC_AF,
                        "-ar", "44100", "-ac", "1", "-b:a", "160k",
                        str(out_path),
                    ],
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    check=True,
                )

            real_stdout.write(json.dumps({"id": req_id, "ok": True, "outPath": out_path}) + "\n")
            real_stdout.flush()
        except Exception as exc:
            real_stdout.write(
                json.dumps({
                    "id": req_id,
                    "ok": False,
                    "error": f"{exc}",
                    "trace": traceback.format_exc()[-500:],
                }) + "\n"
            )
            real_stdout.flush()

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
