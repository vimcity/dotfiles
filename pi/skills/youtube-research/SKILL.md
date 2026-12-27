---
name: youtube-research
description: Research YouTube topics with yt-dlp — search videos, pull transcripts/subtitles, and summarize findings with video links. Use when the user asks what YouTube says about a topic, wants video recommendations, or asks to research via YouTube instead of web search.
---

# YouTube Research

Research a topic through YouTube using `yt-dlp` (already installed; see also `bin/ytui.bash` for the interactive TUI). Never download full videos for research; prefer metadata and subtitles.

## Workflow

1. **Search** for candidate videos (metadata only, no download):

   ```bash
   yt-dlp "ytsearch15:<query>" --flat-playlist --print "%(id)s|%(channel)s|%(duration_string)s|%(view_count)s|%(title)s" --skip-download
   ```

   Prefer videos with substantial view counts and recent upload dates; add `--print upload_date` and `--dateafter 20240101` when recency matters.

2. **Pick 3–6 videos**, then pull transcripts for the most promising ones:

   ```bash
   yt-dlp "https://www.youtube.com/watch?v=<id>" --write-auto-subs --sub-langs "en.*" --skip-download --sub-format vtt -o "/tmp/ytres/<id>"
   ```

   Read the `.vtt` file and strip timestamp lines (`grep -v '^[0-9]' ` plus dedupe repeated cue text) to get prose.

3. **Summarize** per video: core claim, supporting points, disagreements between videos. Cite each as `title — channel (https://youtu.be/<id>)`.

## Preferred creators

Maintain an optional list of trusted channels; bias search toward them when present:

```bash
# e.g. check ~/.config/ytui/subscriptions.tsv (managed by bin/ytui.bash subs)
```

If a preferred creator has covered the topic, include their video first.

## Rules

- No full-video downloads; subtitles + metadata only.
- Cap transcript pulls at ~6 videos to keep context small.
- If auto-subs are missing for a video, fall back to the description and skip it.
- Output format: short bullets per video, then a synthesis of where creators agree/disagree.