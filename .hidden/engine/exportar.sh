#!/usr/bin/env bash
# ============================================================================
# Archivo   : exportar.sh
# Propósito : ESCRIBIR LA SALIDA DE UN DOCUMENTO EN EL DESTINO ELEGIDO (AR-01):
#             JPG PARA CMYK Y GRIS; JPG O PNG (CON TRANSPARENCIA, SI EL ORIGINAL
#             LA TENÍA) PARA RGB. EL ORIGINAL NO SE TOCA NUNCA.
# Uso       : exportar.sh <original> <trabajo.png> <registro> <destino> <salida> <ppp>
# Retorna   : 0 si la salida quedó escrita; 1 si no
# ============================================================================
set -u

# --- 0. INICIALIZACIÓN ---
DIR=$(cd "$(dirname "$0")" && pwd)
source "$DIR/comun.sh"
[[ $# -eq 6 ]] || { falla "uso: exportar.sh <original> <trabajo.png> <registro> <destino> <salida> <ppp>"; exit 1; }
original="$1"; salida="$5"

# --- 1. EL ORIGINAL NO SE SOBRESCRIBE (AR-01) ---
[[ "$(readlink -f "$salida")" != "$(readlink -f "$original")" ]] || { falla "la salida no puede ser el original"; exit 1; }

# --- 2. CONVERTIR ---
convertir_documento exportar "$@" || exit 1
ok "$DESTINO_NOMBRE: $salida"
ok "camino: $CAMINO"
echo "  $(identify -format '%w × %h px, %[colorspace], %[channels], %x × %y %U, perfil «%[profile:icc]»' "$salida" 2>/dev/null)"
exit 0
