#!/bin/bash
# install.sh - Instalador del puente de audio para noVNC.
#
# 1. Instala dependencias (ffmpeg, python websockets, x11vnc, xauth, websockify).
# 2. Crea la contraseña VNC si no existe.
# 3. Coloca los ficheros systemd con el usuario/rutas reales.
# 4. Habilita y arranca los servicios.
#
# Uso: ./install.sh [ruta_fork_noVNC]
#   Si no pasas ruta, se busca el fork junto a este repo
#   (../noVNC-audio-fork o ../noVNC).
#   Para instalar sin preguntas: VNC_PASSWORD=... ./install.sh ...

set -euo pipefail

INSTALL_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$INSTALL_DIR"

NOVNC_DIR="${1:-}"
# Messages in Spanish when the system locale is Spanish, in English otherwise.
say() {
    case "${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}" in
    es*) echo "$1" ;;
    *) echo "$2" ;;
    esac
}

if [ -z "$NOVNC_DIR" ]; then
    for candidate in "$INSTALL_DIR/../noVNC-audio-fork" "$INSTALL_DIR/../noVNC"; do
        if [ -d "$candidate" ]; then
            NOVNC_DIR="$candidate"
            break
        fi
    done
fi
if [ -z "$NOVNC_DIR" ] || [ ! -x "$NOVNC_DIR/utils/novnc_proxy" ]; then
    say "[ERROR] No encuentro el fork de noVNC (falta utils/novnc_proxy)." "[ERROR] noVNC fork not found (utils/novnc_proxy is missing)." >&2
    say "        Indica su ruta: ./install.sh /ruta/noVNC-audio-fork" "        Give its path: ./install.sh /path/to/noVNC-audio-fork" >&2
    exit 1
fi
NOVNC_DIR="$(cd "$NOVNC_DIR" && pwd)"
say "==> Fork de noVNC: $NOVNC_DIR" "==> noVNC fork: $NOVNC_DIR"

# --- 1. Dependencias ---
say "==> Instalando dependencias (ffmpeg, python3-websockets, x11vnc, xauth, websockify)..." "==> Installing dependencies (ffmpeg, python3-websockets, x11vnc, xauth, websockify)..."
sudo apt-get update
sudo apt-get install -y ffmpeg python3 python3-websockets x11vnc xauth websockify

# --- 2. Variables de entorno ---
USER_NAME="$(id -un)"
USER_UID="$(id -u)"
USER_HOME="$HOME"
export AUDIO_SINK="${AUDIO_SINK:-distro_sink}"
export AUDIO_WS_PORT="${AUDIO_WS_PORT:-8088}"

# --- 3. Contraseña VNC (x11vnc la exige; sin ella nadie puede entrar) ---
if [ ! -f "$USER_HOME/.vnc/passwd" ]; then
    mkdir -p "$USER_HOME/.vnc"
    if [ -n "${VNC_PASSWORD:-}" ]; then
        x11vnc -storepasswd "$VNC_PASSWORD" "$USER_HOME/.vnc/passwd" >/dev/null
    else
        say "==> Elige la contraseña para entrar por VNC/noVNC:" "==> Choose the password to log in over VNC/noVNC:"
        x11vnc -storepasswd "$USER_HOME/.vnc/passwd"
    fi
    chmod 600 "$USER_HOME/.vnc/passwd"
fi

# --- 4. Instalar servicios systemd (reemplaza placeholders) ---
SYSTEMD_DIR="$HOME/.config/systemd/user"
mkdir -p "$SYSTEMD_DIR"

for unit in systemd/*.service systemd/*.timer; do
    name="$(basename "$unit")"
    say "==> Generando $SYSTEMD_DIR/$name" "==> Generating $SYSTEMD_DIR/$name"
    sed -e "s|__INSTALL_DIR__|$INSTALL_DIR|g" \
        -e "s|__NOVNC_DIR__|$NOVNC_DIR|g" \
        -e "s|__USER_HOME__|$USER_HOME|g" \
        -e "s|__USER_UID__|$USER_UID|g" \
        "$unit" > "$SYSTEMD_DIR/$name"
done

# --- 5. Permisos de scripts ---
chmod +x audio_server/*.sh

# --- 6. Activar servicios ---
say "==> Activando servicios..." "==> Enabling services..."
systemctl --user daemon-reload
systemctl --user enable --now novnc-audio.service
systemctl --user enable --now x11vnc.service
systemctl --user enable --now novnc.service

# El timer de reinicio es opcional pero recomendado
systemctl --user enable --now novnc-audio-restart.timer

# Logins persistentes (sin sesión iniciada)
if [ "$(loginctl show-user "$USER_NAME" -p Linger --value 2>/dev/null)" != "yes" ]; then
    sudo loginctl enable-linger "$USER_NAME" \
        || say "AVISO: no se pudo activar linger; los servicios se pararán al cerrar sesión." "WARNING: could not enable linger; the services will stop when you log out."
fi

echo ""
say "✅ Instalación completada." "✅ Installation complete."
echo "   Audio:  ws://$(hostname):${AUDIO_WS_PORT}"
echo "   noVNC:  http://localhost:6080/vnc.html"
echo ""
say "   IMPORTANTE: en el cliente del navegador el WebSocket usa ws:// en redes" "   NOTE: in the browser client the WebSocket uses ws:// on HTTP"
say "   HTTP y wss:// en HTTPS. El cliente JS derivado en vnc.html se ajusta solo." "   and wss:// on HTTPS. The JS client in vnc.html adapts by itself."
echo ""
say "   Ver estado: systemctl --user status novnc-audio.service" "   Status: systemctl --user status novnc-audio.service"
