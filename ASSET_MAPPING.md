# ASSET_MAPPING — VoiceUp (VIP production batch v1)

Status policy: source committed ≠ render generated ≠ published ≠ app tested ≠ visually approved. No unverified asset is production complete.

## VIP frames

Original SVG masters use the existing Flutter VIP palette direction (not extracted YoHo art). Progressive ornament count, metal bevels, gemstones, wings and crowns; transparent central opening. Existing reference assets are not overwritten.

| VIP | Editable master | CDN-relative SVGA (generated) | PNG fallback (generated) | Preview (generated) |
|---|---|---|---|---|
| 1 | `art-source/vip/vip01.svg` | `frames/generated-v1/vip01.svga` | `frames/generated-v1/vip01.png` | `asset-previews/vip/vip01.gif` |
| 2 | `art-source/vip/vip02.svg` | `frames/generated-v1/vip02.svga` | `frames/generated-v1/vip02.png` | `asset-previews/vip/vip02.gif` |
| 3 | `art-source/vip/vip03.svg` | `frames/generated-v1/vip03.svga` | `frames/generated-v1/vip03.png` | `asset-previews/vip/vip03.gif` |
| 4 | `art-source/vip/vip04.svg` | `frames/generated-v1/vip04.svga` | `frames/generated-v1/vip04.png` | `asset-previews/vip/vip04.gif` |
| 5 | `art-source/vip/vip05.svg` | `frames/generated-v1/vip05.svga` | `frames/generated-v1/vip05.png` | `asset-previews/vip/vip05.gif` |
| 6 | `art-source/vip/vip06.svg` | `frames/generated-v1/vip06.svga` | `frames/generated-v1/vip06.png` | `asset-previews/vip/vip06.gif` |
| 7 | `art-source/vip/vip07.svg` | `frames/generated-v1/vip07.svga` | `frames/generated-v1/vip07.png` | `asset-previews/vip/vip07.gif` |
| 8 | `art-source/vip/vip08.svg` | `frames/generated-v1/vip08.svga` | `frames/generated-v1/vip08.png` | `asset-previews/vip/vip08.gif` |
| 9 | `art-source/vip/vip09.svg` | `frames/generated-v1/vip09.svga` | `frames/generated-v1/vip09.png` | `asset-previews/vip/vip09.gif` |
| 10 | `art-source/vip/vip10.svg` | `frames/generated-v1/vip10.svga` | `frames/generated-v1/vip10.png` | `asset-previews/vip/vip10.gif` |
| 11 | `art-source/vip/vip11.svg` | `frames/generated-v1/vip11.svga` | `frames/generated-v1/vip11.png` | `asset-previews/vip/vip11.gif` |
| 12 | `art-source/vip/vip12.svg` | `frames/generated-v1/vip12.svga` | `frames/generated-v1/vip12.png` | `asset-previews/vip/vip12.gif` |

## Reproduction and integration

- `node app/tool/generate_vip_svg.mjs` regenerates the masters.
- `python -m pip install Pillow==11.3.0 CairoSVG==2.8.2`; `python app/tool/build_vip_assets.py` creates SVGA 2.0 (zlib-compressed protobuf), PNG, GIF and SHA-256 manifest; generator checks images, dimensions, transparent center, frame count, sprite references and file size.
- The Actions workflow **Generate and validate VIP assets** uploads generated files as a downloadable artifact. The generator does not deploy or update live DB data.
- Existing backend `vip_levels.frame_path` and `VipService.adminSetLevel` resolve the CDN URL; `VipStyles`, `Avatar` and `SvgaView` already consume it. Publish the files at the configured ASSETS_BASE_URL first, verify HTTP 200 and decode/playback, then set each level's framePath using the admin interface. Do not change VIP prices, perks, membership, existing CDN paths or store ownership. Store listing and pricing require a separate product decision.
- Test 24fps, 3s seamless loop, frame layering, low-end Android, cache refresh, VIP profile/room and store override. Check actual device memory and visual quality before production.
- Current batch: twelve editable SVG sources committed. Binary build, visual review, app playback and CDN publication are separate gates. No reference ZIP was inspected in this run.

## Remaining batches (not complete)
Entry effects and cars; standalone crowns/wings/badges; static and animated gifts; chat bubbles; room/profile backgrounds; mic and lighting particles; icons/buttons; game boards/pieces/characters; sound and transitions. Audit existing implementations in app/lib/ui, app/assets and backend catalog before replacement. Use genuine formats only; do not use placeholders or claim visual approval without review.
