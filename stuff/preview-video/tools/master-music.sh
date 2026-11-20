#!/bin/sh
# Makes the film's music (assets/audio/music.mp3) from the track as ElevenLabs delivered it
# (assets/audio/music-source.mp3): 4 dB louder, with a limiter that keeps the peaks 1.5 dB under full scale.
# The source's hit at 38.4 s peaks near full scale, so plain gain would clip there.
# usage: sh tools/master-music.sh
cd "$(dirname "$0")/../assets/audio" || exit 1
ffmpeg -v error -y -i music-source.mp3 \
  -af "volume=4dB,alimiter=limit=0.84:attack=3:release=60:level=disabled" \
  -codec:a libmp3lame -b:a 256k music.mp3
