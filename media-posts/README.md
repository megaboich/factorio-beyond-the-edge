# Media Posts

Publishing copy, images, and demo-video sources for Beyond the Edge. This directory is outside every mod root and is never packaged with a mod.

| Path | Contents |
| --- | --- |
| [warp-drive/](warp-drive/video/README.md), [spacelab/](spacelab/video/README.md), [stargate/](stargate/video/README.md) | Per mod: `video/` (demo-video scripts, subtitles, YouTube description, and thumbnail) and `mod-portal/` (portal copy and gallery). Stargate also keeps its [media strategy](stargate/media-strategy.md). |
| [posts/](posts/) | Announcement posts, one dated folder per release, such as [2026-11-warp-drive-and-space-lab](posts/2026-11-warp-drive-and-space-lab/README.md). |
| [forum-post/](forum-post/README.md) | Images the published forum post loads from GitHub. Do not move them. |
| [tools/](tools/) | Shared scripts: `make-mod-portal-assets.sh` and the Swift window helpers used by the recording scripts. |
| [video-workflow.md](video-workflow.md) | Published videos, shared video tools, and lessons learned. |
| [mod-portal.md](mod-portal.md) | How to publish a release on the Mod Portal. |
| `video-demo-output/` | Git-ignored recordings, masters, audio, and intermediate video assets, one folder per mod; created when needed. |

Run the portal asset generator from the repository root:

```sh
./media-posts/tools/make-mod-portal-assets.sh
```

It reads `media-posts/video-demo-output/`, writes galleries to `media-posts/<mod>/mod-portal/gallery/`, and writes the packaged thumbnails to the `spacelab/` and `warp-drive/` mod roots. Video scripts resolve their inputs and outputs relative to their own location; see the [video workflow](video-workflow.md).
