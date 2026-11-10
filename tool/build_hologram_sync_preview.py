"""Encode the Hologram frame, Holo HUD and Hologram Sync Flutter capture."""

from pathlib import Path

from PIL import Image


def main():
    folder = Path(__file__).resolve().parents[1] / "build/hologram-sync-preview"
    paths = sorted((folder / "frames").glob("[0-9][0-9][0-9].png"))
    if len(paths) != 120:
        raise SystemExit("Run hologram_sync_effect_test.dart with HOLOGRAM_SYNC_CAPTURE=true first.")
    with Image.open(paths[42]) as reference:
        palette = reference.convert("RGB").quantize(colors=256)
    frames = []
    for path in paths:
        with Image.open(path) as shot:
            frames.append(shot.convert("RGB").quantize(palette=palette, dither=Image.Dither.NONE))
    destination = folder / "hologram-sync.gif"
    frames[0].save(
        destination,
        save_all=True,
        append_images=frames[1:],
        duration=[60 if index % 3 == 0 else 70 for index in range(len(frames))],
        loop=0,
        optimize=True,
        disposal=2,
    )
    palette.close()
    for frame in frames:
        frame.close()
    print(f"Saved {destination} ({destination.stat().st_size:,} bytes)")


if __name__ == "__main__":
    main()
