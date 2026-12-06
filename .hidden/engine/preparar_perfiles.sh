#!/usr/bin/env bash
# ============================================================================
# Archivo   : preparar_perfiles.sh
# Propósito : ARMAR LA CARPETA DE PERFILES DE gbArte (AR-01, AR-06, AR-07). LO
#             LLAMA EL INSTALADOR CON /usr/share/gbarte/perfiles; EL ARNÉS, CON
#             UNA CARPETA DE PRUEBA.
#               1. VERIFICA LA HUELLA DEL PAQUETE DE LA ECI Y LA DE CADA PERFIL
#               2. EXTRAE LOS TRES PERFILES CMYK DE LOS DESTINOS
#               3. COPIA EL sRGB DE GHOSTSCRIPT (DEPENDENCIA DEL .deb)
#               4. GENERA LOS GRISES DE destinos.conf DESDE EL CANAL NEGRO DE SU
#                  BASE (generar_gris.py)
#             NADA DE ESTO VIAJA CON gbArte: SE ARMA EN CADA MÁQUINA.
# Uso       : preparar_perfiles.sh <eci_offset_2009.zip> <carpeta de destino>
# Retorna   : 0 si la carpeta quedó completa; 1 si no
# ============================================================================
set -u

# --- 0. INICIALIZACIÓN ---
DIR=$(cd "$(dirname "$0")" && pwd)
source "$DIR/comun.sh"
[[ $# -eq 2 ]] || { falla "uso: preparar_perfiles.sh <eci_offset_2009.zip> <carpeta de destino>"; exit 1; }
paquete="$1"; destino="$2"

# HUELLAS DE AR-06
HUELLA_PAQUETE=e4537702b825ef14c3eb930f68df0a73550220b832bdda4bd812dcf3fe966306
declare -A HUELLA=(
    [ISOcoated_v2_eci.icc]=128dc02f7246cc3807af0323695379f64151a8f27a587736acc59f8b6ce894b8
    [PSO_Uncoated_ISO12647_eci.icc]=e170a59fbf26e7845c62b07e95901b1ef3335a664c03e7ef48ddb84fa08337be
    [ISOuncoatedyellowish.icc]=1da8611a83588453251ce6486d82ed08374e749fb04953301d3beea9b130bea8
)
# LA DESCRIPCIÓN DE CADA GRIS, POR EL PERFIL CMYK DEL QUE SALE. QUÉ GRISES HAY
# Y DE QUÉ PAPEL SALE CADA UNO LO DICE destinos.conf (CAMPOS perfil Y base):
# UN SOLO LUGAR. LA DESCRIPCIÓN QUEDA ACÁ PORQUE VA DENTRO DEL ARCHIVO Y DE ELLA
# DEPENDE SU HUELLA (AR-07)
declare -A DESCRIPCION_GRIS=(
    [PSO_Uncoated_ISO12647_eci.icc]="Gris una tinta - PSO Uncoated ISO12647 (FOGRA47)"
    [ISOuncoatedyellowish.icc]="Gris una tinta - ISO Uncoated Yellowish (FOGRA30)"
    [ISOcoated_v2_eci.icc]="Gris una tinta - ISO Coated v2 (FOGRA39)"
)
SRGB_GHOSTSCRIPT=/usr/share/color/icc/ghostscript/srgb.icc

# --- 1. VALIDACIÓN ---
[[ -f "$paquete" ]] || { falla "no existe el paquete «$paquete»"; exit 1; }
[[ -f "$RUTA_DESTINOS" ]] || { falla "falta $RUTA_DESTINOS"; exit 1; }
command -v unzip >/dev/null || { falla "falta unzip"; exit 1; }
[[ -f "$SRGB_GHOSTSCRIPT" ]] || { falla "falta $SRGB_GHOSTSCRIPT (paquete libgs-common, viene con ghostscript)"; exit 1; }
python3 -I -c "from PIL import ImageCms; ImageCms.createProfile('LAB', 5000)" 2>/dev/null \
    || { falla "falta Pillow con ImageCms en el sistema (python3-pil); se usa python3 -I (AR-07)"; exit 1; }
mkdir -p "$destino" || { falla "no se pudo crear «$destino»"; exit 1; }

# --- 2. LA HUELLA DEL PAQUETE: SI LA ECI LO CAMBIÓ, NO SE SIGUE ---
huella=$(sha256sum "$paquete" | cut -d' ' -f1)
[[ "$huella" == "$HUELLA_PAQUETE" ]] || { falla "el paquete de la ECI no es el esperado (sha256 $huella). ¿Cambió en eci.org?"; exit 1; }
ok "paquete de la ECI verificado"

# --- 3. LOS TRES PERFILES CMYK, CADA UNO CON SU HUELLA ---
for archivo in "${!HUELLA[@]}"; do
    unzip -p "$paquete" "ECI_Offset_2009/$archivo" > "$destino/$archivo.tmp" || { falla "no se pudo extraer $archivo"; exit 1; }
    huella=$(sha256sum "$destino/$archivo.tmp" | cut -d' ' -f1)
    [[ "$huella" == "${HUELLA[$archivo]}" ]] || { rm -f "$destino/$archivo.tmp"; falla "$archivo no es el esperado"; exit 1; }
    mv -f "$destino/$archivo.tmp" "$destino/$archivo"
    ok "$archivo"
done

# --- 4. EL sRGB DE GHOSTSCRIPT ---
cp -f "$SRGB_GHOSTSCRIPT" "$destino/sRGB.icc" || { falla "no se pudo copiar el sRGB"; exit 1; }
ok "sRGB.icc (de Ghostscript)"

# --- 5. LOS GRISES DE destinos.conf (AR-07) ---
# leer_destino NO SIRVE ACÁ: EXIGE QUE EL PERFIL DEL GRIS YA EXISTA
grises=0
while IFS='|' read -r _ _ tipo archivo origen; do
    [[ "$tipo" == gris ]] || continue
    descripcion="${DESCRIPCION_GRIS[$origen]:-}"
    [[ -n "$descripcion" ]] || { falla "$archivo: no hay descripción para un gris de «$origen»"; exit 1; }
    [[ -f "$destino/$origen" ]] || { falla "$archivo: falta su perfil CMYK «$origen»"; exit 1; }
    python3 -I "$DIR/generar_gris.py" "$destino/$origen" "$destino/$archivo.tmp" "$descripcion" \
        || { rm -f "$destino/$archivo.tmp"; falla "no se pudo generar $archivo"; exit 1; }
    mv -f "$destino/$archivo.tmp" "$destino/$archivo"
    ok "$archivo"
    grises=$((grises + 1))
done < <(grep -v -e '^#' -e '^$' "$RUTA_DESTINOS")
[[ $grises -gt 0 ]] || { falla "destinos.conf no tiene ningún destino gris"; exit 1; }

ok "carpeta de perfiles completa: $destino"
exit 0
