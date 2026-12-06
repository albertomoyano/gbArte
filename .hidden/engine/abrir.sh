#!/usr/bin/env bash
# ============================================================================
# Archivo   : abrir.sh
# Propósito : PREPARAR UN ORIGINAL PARA gbArte (AR-01). LEE SUS DATOS Y ARMA
#             LA COPIA DE TRABAJO: sRGB DE 8 BITS, SIN PERFIL, CON EL GIRO EXIF
#             YA APLICADO. GAMBAS SOLO ABRE ESA COPIA (AR-02).
#             SI EL ORIGINAL PASA EL TOPE DE Qt, LA COPIA SE REDUCE HASTA
#             ENTRAR, CON LA MISMA PROPORCIÓN, Y SE AVISA (AR-01, EL DISEÑO).
# Uso       : abrir.sh <original> <carpeta de trabajo>
# Escribe   : <carpeta>/trabajo.png Y <carpeta>/original.txt (clave=valor):
#               ancho alto espacio tipo profundidad perfil ppp alfa formato
#               trabajo_ancho trabajo_alto reduccion (si|no)
#             SI HUBO REDUCCIÓN, GAMBAS LA ANOTA EN EL REGISTRO COMO
#             «tamano <trabajo_ancho> <trabajo_alto>»
# Retorna   : 0 si quedó listo; 1 si no (CON EL MOTIVO EN LA CONSOLA)
# ============================================================================
set -u

# --- 0. INICIALIZACIÓN ---
DIR=$(cd "$(dirname "$0")" && pwd)
source "$DIR/comun.sh"
original="${1:-}"
carpeta="${2:-}"
[[ -f "$original" ]] || { falla "no existe el original «$original»"; exit 1; }
[[ -d "$carpeta" ]] || { falla "no existe la carpeta de trabajo «$carpeta»"; exit 1; }
trabajo="$carpeta/trabajo.png"
datos="$carpeta/original.txt"

# --- 1. DATOS DEL ORIGINAL ---
datos_imagen "$original" || { falla "identify no lee «$original»: no es una imagen que gbArte pueda abrir"; exit 1; }
ok "original: ${IMG_ANCHO} × ${IMG_ALTO} px, ${IMG_ESPACIO}, ${IMG_PROFUNDIDAD} bits, perfil «${IMG_PERFIL:-ninguno}», ${IMG_PPP} ppp"

# --- 2. ¿PASA EL TOPE DE Qt? LA REDUCCIÓN CONSERVA LA PROPORCIÓN ---
reduccion=no
redimension=()
read -r nuevo_ancho nuevo_alto <<< "$(awk -v w="$IMG_ANCHO" -v h="$IMG_ALTO" -v t="$TOPE_PIXELES" 'BEGIN {
    if (w * h <= t) { print w, h; exit }
    f = sqrt(t / (w * h)); nw = int(w * f); nh = int(h * f)
    # EL REDONDEO HACIA ABAJO PUEDE NO ALCANZAR POR UN PÍXEL: SE ASEGURA
    while (nw * nh > t) { nw--; nh = int(nw * h / w) }
    print nw, nh }')"
if [[ "$nuevo_ancho" != "$IMG_ANCHO" ]]; then
    reduccion=si
    redimension=(-resize "${nuevo_ancho}x${nuevo_alto}!")
    ppp_nuevo=0
    [[ "$IMG_PPP" -gt 0 ]] && ppp_nuevo=$(awk -v p="$IMG_PPP" -v a="$nuevo_ancho" -v w="$IMG_ANCHO" 'BEGIN { printf "%d", p * a / w + 0.5 }')
    aviso "la imagen mide ${IMG_ANCHO} × ${IMG_ALTO} px y pasa el tope de $(awk -v t="$TOPE_PIXELES" 'BEGIN { printf "%.1f", t / 1e6 }') megapíxeles: se trabaja con una copia de ${nuevo_ancho} × ${nuevo_alto} px"
    [[ "$IMG_PPP" -gt 0 ]] && aviso "a igual tamaño impreso, la resolución baja de ${IMG_PPP} a ${ppp_nuevo} ppp"
fi

# --- 3. LA COPIA DE TRABAJO: sRGB 8 BITS SIN PERFIL ---
# EL ORIGEN EXPLÍCITO (AR-03) Y DESPUÉS A sRGB CON RELATIVO + BPC
opciones_origen || exit 1
srgb=$(perfil sRGB.icc) || exit 1
if [[ "$IMG_ALFA" == si ]]; then salida_png="png32:$trabajo.tmp"; else salida_png="png24:$trabajo.tmp"; fi
if ! convert "$original[0]" -auto-orient "${ORIGEN[@]}" -intent Relative -black-point-compensation \
        -profile "$srgb" "${redimension[@]}" -depth 8 +profile '*' "$salida_png"; then
    rm -f "$trabajo.tmp"
    falla "no se pudo armar la copia de trabajo"
    exit 1
fi
mv -f "$trabajo.tmp" "$trabajo"

# --- 4. LAS MEDIDAS DE LA COPIA (CON EL GIRO EXIF PUEDEN ESTAR INVERTIDAS) ---
read -r trabajo_ancho trabajo_alto <<< "$(identify -format '%w %h' "$trabajo" 2>/dev/null)"

# --- 5. LOS DATOS PARA GAMBAS ---
{
    echo "ancho=$IMG_ANCHO"
    echo "alto=$IMG_ALTO"
    echo "espacio=$IMG_ESPACIO"
    echo "tipo=$IMG_TIPO"
    echo "profundidad=$IMG_PROFUNDIDAD"
    echo "perfil=$IMG_PERFIL"
    echo "ppp=$IMG_PPP"
    echo "alfa=$IMG_ALFA"
    echo "formato=$IMG_FORMATO"
    echo "trabajo_ancho=$trabajo_ancho"
    echo "trabajo_alto=$trabajo_alto"
    echo "reduccion=$reduccion"
} > "$datos.tmp" && mv -f "$datos.tmp" "$datos"

ok "copia de trabajo: ${trabajo_ancho} × ${trabajo_alto} px"
exit 0
