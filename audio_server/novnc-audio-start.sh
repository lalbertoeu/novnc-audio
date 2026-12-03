#!/bin/bash
# novnc-audio-start.sh - Wrapper para el servicio de audio noVNC.
# Crea la tarjeta de sonido virtual (null sink) y arranca el servidor WebSocket.
# Corre en foreground para que systemd lo controle.

set -euo pipefail

# --- Rutas relativas a este script ---
# Messages in Spanish when the system locale is Spanish, in English otherwise.
say() {
    case "${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}" in
    es*) echo "$1" ;;
    *) echo "$2" ;;
    esac
}

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# --- Tarjeta de sonido virtual (idempotente) ---
SINK_NAME="${AUDIO_SINK:-distro_sink}"

if ! pactl list short sinks 2>/dev/null | grep -q "$SINK_NAME"; then
    pactl load-module module-null-sink \
        sink_name="$SINK_NAME" \
        sink_properties=device.description=DistroSink
    say "[audio] Null sink '$SINK_NAME' creado" "[audio] Null sink '$SINK_NAME' created"
else
    say "[audio] Null sink '$SINK_NAME' ya existe, omitiendo creación" "[audio] Null sink '$SINK_NAME' already exists, skipping"
fi

# Siempre forzar el default sink (se pierde en reinicios de PulseAudio)
pactl set-default-sink "$SINK_NAME"
say "[audio] Default sink fijado a '$SINK_NAME'" "[audio] Default sink set to '$SINK_NAME'"

# Mover todos los sink-inputs activos al sink de captura
for idx in $(pactl list short sink-inputs 2>/dev/null | awk '{print $1}'); do
    pactl move-sink-input "$idx" "$SINK_NAME" 2>/dev/null && \
        say "[audio] Sink-input $idx movido a '$SINK_NAME'" "[audio] Sink-input $idx moved to '$SINK_NAME'"
done

# --- Servidor de audio WebSocket ---
say "[audio] Arrancando audio_server_ws.py..." "[audio] Starting audio_server_ws.py..."
cd "$SCRIPT_DIR"
exec python3 -u audio_server_ws.py