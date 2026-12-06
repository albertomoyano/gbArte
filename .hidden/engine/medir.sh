#!/usr/bin/env bash
# ============================================================================
# Archivo   : medir.sh
# Propósito : ESCRIBIR EL CRUDO DE 8 BITS QUE LEE EL CUENTAGOTAS (AR-01): LA
#             MISMA CONVERSIÓN QUE exportar.sh (convertir_documento), A UN
#             ARCHIVO SIN ENCABEZADO, 4 BYTES POR PÍXEL EN CMYK, 1 EN GRIS, 3
#             EN RGB. LO LANZA GAMBAS SIN CONSOLA Y ESPERA.
# Uso       : medir.sh <original> <trabajo.png> <registro> <destino> <salida.raw>
# Salida    : una línea «MEDIDAS <ancho>x<alto> <canales>» EN stdout
# Retorna   : 0 si el crudo quedó escrito; 1 si no
# ============================================================================
set -u

# --- 0. INICIALIZACIÓN ---
DIR=$(cd "$(dirname "$0")" && pwd)
source "$DIR/comun.sh"
[[ $# -eq 5 ]] || { falla "uso: medir.sh <original> <trabajo.png> <registro> <destino> <salida.raw>"; exit 1; }

# --- 1. CONVERTIR (SIN ppp: EL CRUDO NO LOS LLEVA) ---
convertir_documento medir "$1" "$2" "$3" "$4" "$5" 0 || exit 1

# --- 2. LO QUE GAMBAS NECESITA PARA UBICAR UN PÍXEL ---
case "$DESTINO_TIPO" in cmyk) canales=4 ;; gris) canales=1 ;; *) canales=3 ;; esac
echo "MEDIDAS $MEDIDAS $canales"
exit 0
