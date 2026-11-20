#!/bin/sh
# Makes the film's voice (assets/audio/voice.mp3) from the take as ElevenLabs delivered it
# (assets/audio/voice-source.mp3): rumble cut, evened out, 14 dB louder, peaks kept 1.5 dB under full scale.
# The timing stays as it is: index.html plays each line from its place in this one file (data-media-start).
# usage: sh tools/master-voice.sh
cd "$(dirname "$0")/../assets/audio" || exit 1
ffmpeg -v error -y -i voice-source.mp3 \
  -af "highpass=f=80,acompressor=threshold=-24dB:ratio=3:attack=8:release=120,volume=14dB,alimiter=limit=0.84:attack=3:release=60:level=disabled" \
  -codec:a libmp3lame -b:a 192k voice.mp3
