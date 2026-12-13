"""VHS の実行ログと録画フレームから入力キーの字幕を作る。"""

from bisect import bisect_left
import json
from pathlib import Path
import shlex
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory
from time import time_ns


def prepare(tape, work):
    # コメントは実行ログに残らないため、待ち時間ゼロの Sleep を時刻の目印にする。
    source = tape.read_text()
    marker = "Sleep 0.000000ms"
    while marker in source:
        marker = marker.replace("ms", "0ms")
    captions = []
    active = False
    text = ""
    lines = [f'Output "{work}/raw.gif"', f'Output "{work}/frames.png"']
    for line in source.splitlines():
        directive = line.strip()
        if directive == "# @keys-on":
            active = True
            continue
        if directive in ("# @keys-clear", "# @keys-off"):
            if directive == "# @keys-off":
                active = False
            if text:
                text = ""
                captions.append(text)
                lines.append(marker)
            continue
        args = shlex.split(line, comments=True)
        if not args or args[0] == "Output":
            continue
        command = args[0].partition("@")[0]
        if not active or command not in ("Type", "Enter"):
            lines.append(line)
            continue
        # 一文字ごとに分けても Type@150ms などの入力速度は維持する。
        keys = (
            args[1]
            if command == "Type"
            else [" ↵"] * (int(args[1]) if len(args) > 1 else 1)
        )
        for key in keys:
            text += key
            captions.append(text)
            lines.append(marker)
            lines.append(
                args[0] + " " + json.dumps(key, ensure_ascii=False)
                if command == "Type"
                else args[0]
            )
    script = work / "record.tape"
    script.write_text("\n".join(lines) + "\n")
    return script, marker, captions


def record(vhs, script, marker, captions):
    times = []
    fps = 50
    with subprocess.Popen([vhs, script], stdout=subprocess.PIPE, text=True) as proc:
        for line in proc.stdout:
            now = time_ns()
            cmd, _, arg = line.rstrip("\n").partition(" ")
            if cmd == "Set" and arg.startswith("Framerate "):
                fps = int(arg.split()[1])
            elif line.strip() == marker:
                times.append(now)
        if proc.wait():
            raise SystemExit(proc.returncode)
    if len(times) != len(captions):
        raise RuntimeError("字幕の数と VHS の実行ログが一致しません")
    return list(zip(times, captions)), fps


def timestamp(ms):
    minutes, seconds = divmod(ms // 1000, 60)
    return f"{minutes // 60:02}:{minutes % 60:02}:{seconds:02},{ms % 1000:03}"


def subtitles(work, events, fps):
    # 録画中にフレームが欠けても、実際に保存された順番で映像の時刻に合わせる。
    frames = sorted(
        p.stat().st_mtime_ns for p in (work / "frames.png").glob("frame-text-*.png")
    )
    if not frames or not events:
        raise RuntimeError("録画フレームまたは入力ログを取得できませんでした")
    cues = {}
    for now, text in events:
        cues[round(bisect_left(frames, now) * 1000 / fps)] = text
    starts = list(cues)
    ends = starts[1:] + [round(len(frames) * 1000 / fps)]
    with (work / "keys.srt").open("w") as out:
        i = 0
        for (start, text), end in zip(cues.items(), ends):
            if not text or start >= end:
                continue
            i += 1
            print(i, file=out)
            print(timestamp(start), "-->", timestamp(end), file=out)
            print(text + "\n", file=out)
    return i


def render(tape, vhs):
    with TemporaryDirectory() as tmp:
        work = Path(tmp)
        events, fps = record(vhs, *prepare(tape, work))
        if not events or not subtitles(work, events, fps):
            shutil.move(work / "raw.gif", tape.stem + ".gif")
            return
        style = (
            "Fontname=HackGen,Fontsize=16,Alignment=3,MarginR=18,MarginV=42,"
            "BorderStyle=3,Outline=3,Shadow=0,OutlineColour=&H00342E2E,PrimaryColour=&H00F0E4D8"
        )
        filters = (
            f"subtitles=keys.srt:force_style='{style}',split[a][b];"
            "[a]palettegen[p];[b][p]paletteuse=dither=none"
        )
        subprocess.run(
            [
                "ffmpeg",
                "-v",
                "error",
                "-i",
                "raw.gif",
                "-filter_complex",
                filters,
                "-loop",
                "0",
                "out.gif",
            ],
            cwd=work,
            check=True,
        )
        shutil.move(work / "out.gif", tape.stem + ".gif")


if __name__ == "__main__":
    render(Path(sys.argv[1]), sys.argv[2])
