# Media Posts

Publishing copy, images, and demo-video sources for Beyond the Edge. This directory is outside every mod root and is never packaged with a mod.

| Path | Contents |
| --- | --- |
| [warp-drive/](warp-drive/video/README.md), [spacelab/](spacelab/video/README.md), [stargate/](stargate/video/README.md) | Per mod: `video/` (demo-video scripts, YouTube description, `thumbnail.jpg`, and the 416x234 `thumbnail-small.jpg` for forum posts) and `mod-portal/` (portal copy and gallery). Stargate also keeps its [media strategy](stargate/media-strategy.md) and a [Reddit post draft](stargate/reddit-post-draft.md). |
| [warp-drive/forum-post/](warp-drive/forum-post/post.md), [warp-drive/reddit-post/](warp-drive/reddit-post/post.md) | The November 2026 Warp Drive and Space Lab announcement posts (Factorio forum and r/factorio), with their images. |
| [forum-post/](forum-post/README.md) | Images the live forum post still loads from GitHub. Keep them until that post is updated. |
| [tools/](tools/) | Shared scripts: `make-mod-portal-assets.sh` and the Swift window helpers used by the recording scripts. |
| [video-workflow.md](video-workflow.md) | Published videos, shared video tools, and lessons learned. |
| [mod-portal.md](mod-portal.md) | How to publish a release on the Mod Portal. |
| `video-demo-output/` | Git-ignored recordings, masters, audio, and intermediate video assets, one folder per mod; created when needed. |

Run the portal asset generator from the repository root:

```sh
./media-posts/tools/make-mod-portal-assets.sh
```

It reads `media-posts/video-demo-output/`, writes galleries to `media-posts/<mod>/mod-portal/gallery/`, and writes the packaged thumbnails to the `spacelab/` and `warp-drive/` mod roots. Video scripts resolve their inputs and outputs relative to their own location; see the [video workflow](video-workflow.md).
