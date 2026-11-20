#!/bin/sh
# Prints, for every sound in assets/audio, its length, where it starts to sound, its loudest moment and its
# level: a sound is placed so that its loudest moment lands on the picture it belongs to.
# usage: sh tools/audio-peaks.sh
cd "$(dirname "$0")/../assets/audio" || exit 1
for file in *.mp3; do
  length=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$file")
  # astats over 20 ms windows: the loudest window is the hit; the sound starts at the first window within 24 dB of it.
  shape=$(ffmpeg -v error -i "$file" -af "asetnsamples=882,astats=metadata=1:reset=1,ametadata=print:key=lavfi.astats.Overall.RMS_level:file=-" -f null - \
    | awk -F'[:= ]' '/pts_time/ { t = $NF } /RMS_level/ { n++; time[n] = t; level[n] = $NF; if (best == "" || $NF > best) { best = $NF; at = t } }
        END { for (i = 1; i <= n; i++) if (level[i] > best - 24) { start = time[i]; break }
              printf "starts %.2f s, loudest %.2f s at %.1f dB", start, at, best }')
  loud=$(ffmpeg -hide_banner -nostats -i "$file" -af volumedetect -f null - 2>&1 | awk '/max_volume/ { print "sample peak " $5 " dB" }')
  printf "%-20s %6.2f s   %s   %s\n" "$file" "$length" "$shape" "$loud"
done
