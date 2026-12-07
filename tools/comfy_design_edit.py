"""Edit a character's design picture with Qwen-Image-Edit-2509 on the user's running ComfyUI (the
workflow tools/comfy/qwen_pixel_edit.json that tools/comfy_batch.py runs, with a prompt of our own and
no pixel-art clean-up): for a new outfit or pose of an approved design, the same face and hair kept.
First use (the user, 2026-12-07): Fumi in a bath towel, for an image-to-3D run, so her towel body comes
out of a scan like her kimono one.

    python -I tools/comfy_design_edit.py --src build/concepts/villagers/fumi.png \
        --prompt "..." --out build/concepts/villagers/fumi_towel --seeds 3

Writes <out>_<seed>.png, one per seed (the picture keeps the source's size), and <out>.json with the
prompt, the models and the seeds. Our jobs only go into ComfyUI's queue; nothing else is touched.
"""

import argparse
import json
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import comfy_batch as cb  # noqa: E402


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", required=True, help="the design picture to edit")
    ap.add_argument("--prompt", required=True)
    ap.add_argument("--out", required=True, help="the output path without .png")
    ap.add_argument("--seeds", type=int, default=3)
    ap.add_argument("--seed", type=int, default=-1, help="the first seed (default random)")
    ap.add_argument("--server", default="http://127.0.0.1:8188")
    ap.add_argument("--unet", default="qwen_image_edit_2509_fp8_e4m3fn.safetensors")
    ap.add_argument("--clip", default="qwen_2.5_vl_7b_fp8_scaled.safetensors")
    ap.add_argument("--vae", default="qwen_image_vae.safetensors")
    ap.add_argument("--lora", default="Qwen-Image-Edit-2509-Lightning-4steps-V1.0-bf16.safetensors")
    ap.add_argument("--wait", type=int, default=3 * 3600)
    args = ap.parse_args(argv)
    os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
    name = "hs_design_" + os.path.basename(args.out) + ".png"
    cb.upload(args.server, args.src, name)
    first = args.seed if args.seed >= 0 else random.randint(0, 2 ** 31 - 1)
    made = []
    for i in range(args.seeds):
        seed = first + i
        graph = cb.workflow({"unet": args.unet, "lora": args.lora, "clip": args.clip, "vae": args.vae,
                             "ref_image": name, "design_image": "", "prompt": args.prompt, "seed": seed,
                             "prefix": "harvest_son/design_" + os.path.basename(args.out)}, False, "qwen")
        path = f"{args.out}_{seed}.png"
        took = cb.run(args.server, graph, path, args.wait)
        print(f"{path}: {took:.0f} s")
        made.append(seed)
    with open(args.out + ".json", "w", encoding="utf-8") as f:
        json.dump({"src": args.src, "prompt": args.prompt, "seeds": made, "unet": args.unet, "clip": args.clip,
                   "vae": args.vae, "lora": args.lora}, f, indent=1)


if __name__ == "__main__":
    main(sys.argv[1:])
