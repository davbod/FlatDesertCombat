#!/usr/bin/env python3
"""Generate Gulf War sound effects for FlatDesertCombat using local Stable Audio 3 small-sfx."""

import os
import time
import numpy as np
import soundfile as sf
from stable_audio_3 import StableAudioModel

SOUNDS = [
    ("m9_fire", 1.0, "9mm M9 Beretta pistol single gunshot, sharp punchy crack in dry open desert, no music"),
    ("m9_reload", 1.2, "9mm handgun magazine reload, metallic magazine release click, fresh mag snap in, slide rack"),
    ("m9_dry_fire", 0.6, "Empty handgun trigger pull, sharp dry metallic hammer click, close mic, no echo"),
    ("pickup_gear", 0.8, "Soldier picking up pistol and ammo box from wooden military crate, crisp metallic clink"),
    ("target_metal_hit", 0.8, "9mm bullet striking steel firing range target plate, sharp metallic clang and ping"),
    ("target_wood_hit", 0.8, "Bullet hitting wooden silhouette target and sand, sharp thud and splinter"),
    ("jump_sand", 0.6, "Soldier in combat boots jumping on dry packed desert sand and gravel"),
    ("humvee_engine", 2.5, "Military 4x4 diesel Humvee truck engine idling and light throttle hum, steady mechanical loop"),
    ("vehicle_door", 1.0, "Heavy military Humvee steel door unlatching and slamming shut"),
]

def main() -> None:
    out_dir = "/home/dmb/FlatDesertCombat/assets/sfx"
    os.makedirs(out_dir, exist_ok=True)

    t0 = time.time()
    print("Loading Stable Audio 3 small-sfx...", flush=True)
    model = StableAudioModel.from_pretrained("small-sfx", device="cpu")
    sr = model.model.sample_rate
    print(f"Loaded in {time.time() - t0:.2f}s (sr={sr})", flush=True)

    for idx, (name, duration, prompt) in enumerate(SOUNDS, start=1):
        ts = time.time()
        audio = model.generate(prompt=prompt, duration=duration, steps=6, batch_size=1, seed=2000 + idx * 17)
        samples = audio[0].detach().cpu().numpy().T  # [N, 2]
        # Peak normalize to -1.5 dBFS (~0.84) so SFX are punchy without clipping
        peak = float(np.abs(samples).max())
        if peak > 1e-5:
            samples = samples * (0.84 / peak)
        out_path = os.path.join(out_dir, f"{name}.wav")
        sf.write(out_path, samples, sr, subtype="PCM_16")
        print(f"[{idx}/{len(SOUNDS)}] {name}.wav ({duration}s) in {time.time() - ts:.2f}s", flush=True)

if __name__ == "__main__":
    main()
