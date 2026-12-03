#!/bin/bash
# start_virtual_soundcard.sh - Crea un null sink en PulseAudio y lo deja
# como sink por defecto. El servidor de audio captura de su .monitor.

# Messages in Spanish when the system locale is Spanish, in English otherwise.
say() {
    case "${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}" in
    es*) echo "$1" ;;
    *) echo "$2" ;;
    esac
}

sink_name="${AUDIO_SINK:-distro_sink}"

if pactl list short sinks 2>/dev/null | grep -q "$sink_name"; then
    say "[audio] Null sink '$sink_name' ya existe" "[audio] Null sink '$sink_name' already exists"
else
    pactl load-module module-null-sink \
        sink_name="$sink_name" \
        sink_properties=device.description=DistroSink
    say "[audio] Null sink '$sink_name' creado" "[audio] Null sink '$sink_name' created"
fi

pactl set-default-sink "$sink_name"
say "[audio] Default sink fijado a '$sink_name'" "[audio] Default sink set to '$sink_name'"