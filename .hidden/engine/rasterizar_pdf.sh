#!/usr/bin/env bash
# ============================================================================
# Archivo   : rasterizar_pdf.sh
# Propósito : RASTERIZAR UNA PÁGINA DE UN PDF CON GHOSTSCRIPT (AR-05), LA
#             PÁGINA COMPLETA (MediaBox: LO QUE gs USA SIN OTRA INDICACIÓN).
#             EN CMYK, DIRECTO A CMYK: CONSERVA EL 100 % K. EL RESULTADO ES UN
#             ARCHIVO INTERNO DE LA CARPETA DE TRABAJO (TIFF EN CMYK, PNG EN RGB)
#             QUE DESPUÉS ENTRA POR abrir.sh COMO UN ORIGINAL MÁS; EL USUARIO
#             NO LO VE NI LO GUARDA.
# Uso       : rasterizar_pdf.sh <pdf> <página> <ppp> <destino> <salida>
#             <destino>: EL id DE destinos.conf. SE RASTERIZA CON SU BASE: EN
#             CMYK Y EN GRIS, EL PERFIL CMYK DEL PAPEL (EL GRIS SALE DESPUÉS DE
#             ÉL, CON LA CONVERSIÓN DE SIEMPRE); EN RGB, sRGB. CAMBIAR DE
#             DESTINO CON UN PDF ABIERTO VUELVE A RASTERIZAR: UN CMYK A OTRO
#             PAPEL LLEVARÍA EL 100 % K A CUATRO TINTAS (AR-01)
# Retorna   : 0 si quedó escrito; 1 si no
# ============================================================================
set -u

# --- 0. INICIALIZACIÓN ---
DIR=$(cd "$(dirname "$0")" && pwd)
source "$DIR/comun.sh"
[[ $# -eq 5 ]] || { falla "uso: rasterizar_pdf.sh <pdf> <página> <ppp> <destino> <salida>"; exit 1; }
pdf="$1"; pagina="$2"; ppp="$3"; destino="$4"; salida="$5"

# --- 1. VALIDACIÓN ---
[[ -f "$pdf" ]] || { falla "no existe «$pdf»"; exit 1; }
[[ "$pagina" =~ ^[1-9][0-9]*$ ]] || { falla "página inválida: «$pagina»"; exit 1; }
[[ "$ppp" =~ ^[1-9][0-9]*$ ]] || { falla "resolución inválida: «$ppp»"; exit 1; }
command -v gs >/dev/null || { falla "falta Ghostscript (gs)"; exit 1; }
leer_destino "$destino" || exit 1
perfil_salida="$DESTINO_BASE"

# --- 2. EL DISPOSITIVO Y LOS PERFILES SEGÚN EL TIPO ---
# CMYK Y GRIS: LA BASE COMO SALIDA Y TAMBIÉN COMO PERFIL POR OMISIÓN DEL CMYK
# DEL PDF. MEDIDO (Ghostscript 10.02.1, 06/12/2026, AR-05 PUNTO 5): SOLO CON
# -sOutputICCProfile EL TEXTO EN 100 % K SALE 74 69 62 76; CON LOS DOS IGUALES
# gs NO TRANSFORMA EL CMYK Y SALE 0 0 0 100. LO QUE EN EL PDF ES RGB SE
# CONVIERTE CON LA BASE
case "$DESTINO_TIPO" in
    cmyk|gris) dispositivo=tiff32nc; perfiles_gs=(-sDefaultCMYKProfile="$perfil_salida" -sOutputICCProfile="$perfil_salida") ;;
    rgb)       dispositivo=png16m;   perfiles_gs=(-sOutputICCProfile="$perfil_salida") ;;
    *)         falla "tipo inválido en destinos.conf: «$DESTINO_TIPO»"; exit 1 ;;
esac

# --- 3. RASTERIZAR LA PÁGINA ---
temporal="$salida.gs"
rm -f "$temporal"
gs -q -dSAFER -dBATCH -dNOPAUSE -sDEVICE="$dispositivo" -r"$ppp" \
   -dFirstPage="$pagina" -dLastPage="$pagina" \
   "${perfiles_gs[@]}" -sOutputFile="$temporal" "$pdf"
# UNA PÁGINA QUE NO EXISTE NO DA ERROR EN gs: NO ESCRIBE NADA
[[ -s "$temporal" ]] || { rm -f "$temporal"; falla "Ghostscript no produjo la página $pagina de «$pdf» (¿existe esa página?)"; exit 1; }

# --- 4. ASIGNAR EL PERFIL (gs NO LO EMBEBE): SIN CONVERTIR, SOLO DECLARAR ---
if ! convert "$temporal" -profile "$perfil_salida" "$salida"; then
    rm -f "$temporal"
    falla "no se pudo asignar el perfil a la página"
    exit 1
fi
rm -f "$temporal"
ok "página $pagina a ${ppp} ppp para «$DESTINO_NOMBRE»: $(identify -format '%w × %h px, %[colorspace]' "$salida[0]" 2>/dev/null)"
exit 0
