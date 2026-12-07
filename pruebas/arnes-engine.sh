#!/usr/bin/env bash
# ============================================================================
# Archivo   : arnes-engine.sh
# Propósito : PRUEBA DE LOS SCRIPTS DE engine/ DE gbArte. GENERA SUS PROPIAS
#             IMÁGENES (NINGÚN ARCHIVO DE TERCEROS NI FIGURAS DE LIBROS) Y
#             VERIFICA CADA COMPORTAMIENTO ACORDADO EN AR-01.
# Uso       : GBARTE_PERFILES=/ruta/a/perfiles ./arnes-engine.sh
#             LA CARPETA DE PERFILES LA ARMA preparar_perfiles.sh (LA MISMA QUE
#             EL INSTALADOR EN /usr/share/gbarte/perfiles). VER LEEME.md
# Salida    : ${TMPDIR:-/tmp}/gbarte-arnes, O GBARTE_ARNES_SALIDA. FUERA DEL
#             PROYECTO: gba3 METE EN EL EJECUTABLE TODA CARPETA VISIBLE DEL
#             PROYECTO, Y UNA SALIDA ADENTRO INFLABA EL .deb (06/12/2026).
#             UNA LÍNEA POR PRUEBA
# Retorna   : 0 si pasan todas; 1 si alguna falla
# ============================================================================
set -u

# --- 0. INICIALIZACIÓN ---
DIR=$(cd "$(dirname "$0")" && pwd)
ENGINE="$DIR/../.hidden/engine"
# destinos.conf NO SE PASA: comun.sh LO BUSCA AL LADO DE engine/ (SC-11), Y ESO
# MISMO SE PRUEBA
unset GBARTE_DESTINOS
export GBARTE_PERFILES="${GBARTE_PERFILES:-/usr/share/gbarte/perfiles}"
S="${GBARTE_ARNES_SALIDA:-${TMPDIR:-/tmp}/gbarte-arnes}"
mkdir -p "$S"
PASAN=0; FALLAN=0
VERDE=$'\e[32m'; ROJO=$'\e[31m'; NORMAL=$'\e[0m'

# ============================================================================
# Función   : prueba
# Propósito : REGISTRAR EL RESULTADO DE UNA PRUEBA
# Parámetros: $1 nombre; $2 0 si pasó; $3 detalle
# ============================================================================
prueba() {
    if [[ "$2" == 0 ]]; then
        PASAN=$((PASAN + 1)); echo "${VERDE}PASA${NORMAL}  $1  $3"
    else
        FALLAN=$((FALLAN + 1)); echo "${ROJO}FALLA${NORMAL} $1  $3"
    fi
}

# ============================================================================
# Función   : id_de
# Propósito : identify CON UN FORMATO, DEL PRIMER CUADRO
# ============================================================================
id_de() { identify -format "$2" "$1[0]" 2>/dev/null; }

# ============================================================================
# Función   : abrir
# Propósito : CORRER abrir.sh SOBRE UN ORIGINAL EN SU PROPIA CARPETA DE TRABAJO
# Parámetros: $1 nombre del caso; $2 original
# ============================================================================
abrir() {
    mkdir -p "$S/$1"
    bash "$ENGINE/abrir.sh" "$2" "$S/$1" > "$S/$1/abrir.log" 2>&1
}

dato() { grep "^$2=" "$S/$1/original.txt" | cut -d= -f2-; }

# --- 1. PERFILES Y HERRAMIENTAS ---
for f in sRGB.icc ISOcoated_v2_eci.icc PSO_Uncoated_ISO12647_eci.icc ISOuncoatedyellowish.icc \
         gris-obra-blanco.icc gris-obra-ahuesado.icc gris-ilustracion.icc; do
    [[ -f "$GBARTE_PERFILES/$f" ]] || { echo "falta $GBARTE_PERFILES/$f"; exit 1; }
done
P="$GBARTE_PERFILES"

# --- 2. ENTRADAS, GENERADAS ACÁ ---
# UNA "FOTO" DETERMINISTA (plasma CON SEMILLA) Y EL MUESTRARIO DE 10 COLORES DEL MT2
convert -seed 7 -size 1200x800 plasma:fractal -profile "$P/sRGB.icc" "$S/foto-srgb.jpg"
args=(); for c in 808080 404040 C0C0C0 000000 E0AC8A FF0000 0000FF 00A651 F5E6C8 4B2E1F; do args+=(-size 200x200 "xc:#$c"); done
convert "${args[@]}" +append -profile "$P/sRGB.icc" "$S/muestrario.png"
# CMYK CON PERFIL (FOGRA39 DE LA ECI) Y SIN PERFIL
convert "$S/foto-srgb.jpg" -intent Relative -black-point-compensation -profile "$P/ISOcoated_v2_eci.icc" -quality 95 "$S/foto-cmyk.jpg"
convert "$S/foto-cmyk.jpg" +profile '*' "$S/foto-cmyk-sinperfil.jpg"
# RGB CON UN PERFIL QUE NO ES sRGB
python3 -I "$DIR/perfil_rgb_prueba.py" "$S/rgb-ancho.icc"
convert "$S/foto-srgb.jpg" -intent Relative -profile "$S/rgb-ancho.icc" "$S/foto-rgb-ancho.jpg"
# GRIS SIN PERFIL, 16 BITS, CON TRANSPARENCIA, CON GIRO EXIF Y UNA MÁS GRANDE QUE EL TOPE
convert "$S/foto-srgb.jpg" -colorspace Gray +profile '*' "$S/foto-gris.jpg"
# 16 BITS DE VERDAD: UN DEGRADADO EN png48 (UN 8 BITS CON -depth 16 SE INFORMA COMO 8)
convert -size 1200x800 gradient:'#202020'-'#E0E0E0' -depth 16 "png48:$S/foto-16.png"
convert "$S/foto-srgb.jpg" \( -size 1200x800 radial-gradient:white-black \) -alpha off -compose CopyOpacity -composite "$S/foto-alfa.png"
# GIRO EXIF CON exiftool (-orient DE ImageMagick NO ESCRIBE LA ETIQUETA SIN UN EXIF PREVIO)
# exiftool NO ES DEPENDENCIA DE gbArte: SIN ÉL, ESA PRUEBA SE SALTEA
HAY_EXIFTOOL=no
if command -v exiftool >/dev/null; then
    HAY_EXIFTOOL=si
    cp "$S/foto-srgb.jpg" "$S/foto-exif.jpg"
    exiftool -q -overwrite_original -n -Orientation=6 "$S/foto-exif.jpg"
fi
convert -size 7760x4751 gradient:'#E0AC8A'-'#0000FF' -profile "$P/sRGB.icc" -quality 80 "$S/grande.jpg"
# PDF DE DOS PÁGINAS: TEXTO EN 100 % K Y UN RECUADRO 60 C 40 M (EL DEL MT3)
cat > "$S/prueba-k.tex" <<'EOF'
\documentclass{article}
\usepackage[cmyk]{xcolor}
\pagestyle{empty}
\begin{document}
\color[cmyk]{0,0,0,1}\fontsize{40}{48}\selectfont Texto en negro 100 K
\newpage
\color[cmyk]{0.6,0.4,0,0}\rule{5cm}{2cm}
\end{document}
EOF
( cd "$S" && lualatex -interaction=batchmode prueba-k.tex >/dev/null 2>&1 )

# --- 3. abrir.sh ---
for caso in foto-srgb.jpg foto-cmyk.jpg foto-cmyk-sinperfil.jpg foto-rgb-ancho.jpg foto-gris.jpg foto-16.png foto-alfa.png muestrario.png; do
    n="${caso%.*}"
    abrir "$n" "$S/$caso"; rc=$?
    t="$S/$n/trabajo.png"
    info=$(id_de "$t" '%[colorspace] %[depth] %wx%h')
    [[ $rc -eq 0 && "$info" == "sRGB 8 "* ]]; prueba "abrir $caso" $? "→ $info"
done
# 16 BITS: LA COPIA QUEDA EN 8
[[ "$(dato foto-16 profundidad)" == 16 ]]; prueba "abrir lee 16 bits" $? "profundidad=$(dato foto-16 profundidad)"
# TRANSPARENCIA: LA COPIA LA CONSERVA
[[ "$(dato foto-alfa alfa)" == si && "$(id_de "$S/foto-alfa/trabajo.png" '%A')" =~ True|Blend ]]; prueba "abrir conserva la transparencia" $? ""
# GIRO EXIF: LA COPIA SALE GIRADA (800 x 1200)
if [[ "$HAY_EXIFTOOL" == si ]]; then
    abrir foto-exif "$S/foto-exif.jpg"
    [[ "$(dato foto-exif trabajo_ancho)x$(dato foto-exif trabajo_alto)" == 800x1200 ]]; prueba "abrir aplica el giro EXIF" $? "$(dato foto-exif trabajo_ancho)x$(dato foto-exif trabajo_alto)"
else
    echo "SALTEA abrir aplica el giro EXIF (falta exiftool para armar la entrada)"
fi
# MÁS GRANDE QUE EL TOPE: SE REDUCE Y AVISA
abrir grande "$S/grande.jpg"
pix=$(( $(dato grande trabajo_ancho) * $(dato grande trabajo_alto) ))
[[ "$(dato grande reduccion)" == si && $pix -le 33554432 ]] && grep -q "pasa el tope" "$S/grande/abrir.log"
prueba "abrir reduce lo que pasa el tope" $? "$(dato grande trabajo_ancho)x$(dato grande trabajo_alto) = $pix px"
# UN ARCHIVO QUE NO ES IMAGEN
echo "no soy una imagen" > "$S/falsa.jpg"
abrir falsa "$S/falsa.jpg"; [[ $? -ne 0 ]]; prueba "abrir frena con un archivo que no es imagen" $? ""

# --- 4. exportar.sh ---
exp() { bash "$ENGINE/exportar.sh" "$@" > "$S/ultimo-exportar.log" 2>&1; }

# 4.1 CMYK YA EN EL DESTINO, SIN OPERACIONES: COPIA DEL ORIGINAL
exp "$S/foto-cmyk.jpg" "$S/foto-cmyk/trabajo.png" /dev/null ilustracion "$S/x-copia.jpg" 0
cmp -s "$S/foto-cmyk.jpg" "$S/x-copia.jpg"; prueba "exportar: CMYK ya en el destino sin operaciones = copia" $? ""

# 4.2 CMYK CON GIRO Y RECORTE, MISMO DESTINO: SIN CONVERSIÓN DE COLOR
printf 'rotar 90\nrecortar 400 300 100 50\n' > "$S/reg-geo"
exp "$S/foto-cmyk.jpg" "$S/foto-cmyk/trabajo.png" "$S/reg-geo" ilustracion "$S/x-geo.jpg" 300
grep -q "sin conversión de color" "$S/ultimo-exportar.log"; r1=$?
[[ "$(id_de "$S/x-geo.jpg" '%wx%h %[colorspace] %x')" == "400x300 CMYK 300" ]]; r2=$?
[[ $r1 -eq 0 && $r2 -eq 0 ]]; prueba "exportar: CMYK girado y recortado, sin conversión, 300 ppp" $? "$(id_de "$S/x-geo.jpg" '%wx%h %[colorspace] %x %U')"

# 4.3 CMYK SIN PERFIL A ILUSTRACIÓN: SE ASUME FOGRA39 Y NO SE CONVIERTE
exp "$S/foto-cmyk-sinperfil.jpg" "$S/foto-cmyk-sinperfil/trabajo.png" "$S/reg-geo" ilustracion "$S/x-sinperfil.jpg" 0
grep -q "sin conversión" "$S/ultimo-exportar.log" && [[ "$(id_de "$S/x-sinperfil.jpg" '%[profile:icc]')" == "ISO Coated v2 (ECI)" ]]
prueba "exportar: CMYK sin perfil se toma como FOGRA39" $? "perfil «$(id_de "$S/x-sinperfil.jpg" '%[profile:icc]')»"

# 4.4 CMYK A OTRO PAPEL: SE CONVIERTE DESDE EL ORIGINAL CMYK, NO DESDE LA COPIA
exp "$S/foto-cmyk.jpg" "$S/foto-cmyk/trabajo.png" /dev/null obra-ahuesado "$S/x-ahuesado.jpg" 0
grep -q "desde el original" "$S/ultimo-exportar.log" && ! grep -q "sin conversión" "$S/ultimo-exportar.log" && [[ "$(id_de "$S/x-ahuesado.jpg" '%[profile:icc]')" == "ISO Uncoated Yellowish" ]]
prueba "exportar: CMYK a otro papel, desde el original" $? ""

# 4.5 CON UNA OPERACIÓN DE TONO: DESDE LA COPIA DE TRABAJO
convert "$S/foto-srgb/trabajo.png" -modulate 110 "png32:$S/foto-srgb/trabajo.png"   # COMO LA GUARDARÍA GAMBAS: CON ALFA
printf 'tono balance\n' > "$S/reg-tono"
exp "$S/foto-srgb.jpg" "$S/foto-srgb/trabajo.png" "$S/reg-tono" obra-blanco "$S/x-tono.jpg" 300
grep -q "desde la copia de trabajo" "$S/ultimo-exportar.log" && [[ "$(id_de "$S/x-tono.jpg" '%[colorspace] %[profile:icc]')" == "CMYK PSO Uncoated ISO12647 (ECI)" ]]
prueba "exportar: con tono, desde la copia, a obra blanco" $? "$(id_de "$S/x-tono.jpg" '%[colorspace] %[profile:icc]')"

# 4.5b ppp 0 = LOS DEL ORIGINAL, TAMBIÉN DESDE LA COPIA DE TRABAJO (QUE GAMBAS DEJA A 96)
convert "$S/foto-srgb.jpg" -units PixelsPerInch -density 300 "$S/foto-300.jpg"
convert "$S/foto-srgb/trabajo.png" -units PixelsPerInch -density 96 "png32:$S/trabajo-96.png"
exp "$S/foto-300.jpg" "$S/trabajo-96.png" "$S/reg-tono" ilustracion "$S/x-ppp.jpg" 0
[[ "$(id_de "$S/x-ppp.jpg" '%x %U')" == "300 PixelsPerInch" ]]; prueba "exportar: ppp 0 toma los del original, no los 96 de Gambas" $? "$(id_de "$S/x-ppp.jpg" '%x %U')"

# 4.6 GRIS: UN CANAL CON EL PERFIL DE GRIS DEL PAPEL
exp "$S/foto-srgb.jpg" "$S/foto-srgb/trabajo.png" /dev/null gris-obra-ahuesado "$S/x-gris.jpg" 300
[[ "$(id_de "$S/x-gris.jpg" '%[colorspace] %[channels] %[profile:icc]')" == "Gray gray Gris una tinta - ISO Uncoated Yellowish (FOGRA30)" ]]
prueba "exportar: gris de un canal con su perfil" $? "$(id_de "$S/x-gris.jpg" '%[colorspace] %[channels] %[profile:icc]')"

# 4.7 RGB CON PERFIL ANCHO A PANTALLA: QUEDA EN sRGB
exp "$S/foto-rgb-ancho.jpg" "$S/foto-rgb-ancho/trabajo.png" /dev/null pantalla "$S/x-pantalla.jpg" 0
[[ "$(id_de "$S/x-pantalla.jpg" '%[profile:icc]')" == *sRGB* ]]; prueba "exportar: RGB de gama ancha a sRGB" $? "«$(id_de "$S/x-pantalla.jpg" '%[profile:icc]')»"

# 4.8 TRANSPARENCIA: SE CONSERVA EN PNG RGB, SE APLANA EN JPG
exp "$S/foto-alfa.png" "$S/foto-alfa/trabajo.png" /dev/null pantalla "$S/x-alfa.png" 0
[[ "$(id_de "$S/x-alfa.png" '%A')" =~ True|Blend ]]; prueba "exportar: PNG RGB conserva la transparencia" $? ""
exp "$S/foto-alfa.png" "$S/foto-alfa/trabajo.png" /dev/null pantalla "$S/x-alfa.jpg" 0
[[ ! "$(id_de "$S/x-alfa.jpg" '%A')" =~ True|Blend ]]; prueba "exportar: JPG aplana la transparencia" $? ""

# 4.9 LO QUE TIENE QUE FRENAR
exp "$S/foto-srgb.jpg" "$S/foto-srgb/trabajo.png" /dev/null ilustracion "$S/foto-srgb.jpg" 0; [[ $? -ne 0 ]]
prueba "exportar frena si la salida es el original" $? ""
exp "$S/foto-srgb.jpg" "$S/foto-srgb/trabajo.png" /dev/null ilustracion "$S/x.png" 0; [[ $? -ne 0 ]]
prueba "exportar frena con PNG en CMYK" $? ""
printf 'girar 45\n' > "$S/reg-malo"
exp "$S/foto-srgb.jpg" "$S/foto-srgb/trabajo.png" "$S/reg-malo" ilustracion "$S/x-malo.jpg" 0; [[ $? -ne 0 ]]
prueba "exportar frena con una línea de registro desconocida" $? ""
exp "$S/foto-srgb.jpg" "$S/foto-srgb/trabajo.png" /dev/null no-existe "$S/x-nada.jpg" 0; [[ $? -ne 0 ]]
prueba "exportar frena con un destino que no existe" $? ""

# 4.10 REPRODUCIBLE: DOS EXPORTACIONES IGUALES DAN LOS MISMOS BYTES
exp "$S/foto-cmyk.jpg" "$S/foto-cmyk/trabajo.png" "$S/reg-geo" obra-blanco "$S/x-r1.jpg" 300
exp "$S/foto-cmyk.jpg" "$S/foto-cmyk/trabajo.png" "$S/reg-geo" obra-blanco "$S/x-r2.jpg" 300
cmp -s "$S/x-r1.jpg" "$S/x-r2.jpg"; prueba "exportar es reproducible" $? ""

# --- 5. medir.sh: EL NÚMERO DEL CUENTAGOTAS ES EL DEL ARCHIVO ---
med() { bash "$ENGINE/medir.sh" "$@" 2> "$S/ultimo-medir.log"; }
# 5.1 EL PARCHE DE PIEL (x=900) DEL MUESTRARIO EN OBRA BLANCO: EL CRUDO CONTRA LA CONVERSIÓN DIRECTA
salida=$(med "$S/muestrario.png" "$S/muestrario/trabajo.png" /dev/null obra-blanco "$S/m.raw")
[[ "$salida" == "MEDIDAS 2000x200 4" ]]; prueba "medir informa medidas y canales" $? "«$salida»"
crudo=$(python3 -I -c "d=open('$S/m.raw','rb').read(); o=(100*2000+900)*4; print(' '.join(str(round(b*100/255)) for b in d[o:o+4]))")
directo=$(convert -size 1x1 xc:'#E0AC8A' -profile "$P/sRGB.icc" -intent Relative -black-point-compensation -profile "$P/PSO_Uncoated_ISO12647_eci.icc" -depth 8 cmyk:- | python3 -I -c "import sys; d=sys.stdin.buffer.read(); print(' '.join(str(round(b*100/255)) for b in d[:4]))")
[[ "$crudo" == "$directo" ]]; prueba "medir: el crudo da lo mismo que la conversión directa" $? "crudo $crudo / directo $directo"
# 5.2 GRIS: UN BYTE POR PÍXEL
salida=$(med "$S/muestrario.png" "$S/muestrario/trabajo.png" /dev/null gris-obra-blanco "$S/g.raw")
[[ "$salida" == "MEDIDAS 2000x200 1" && $(stat -c %s "$S/g.raw") -eq 400000 ]]; prueba "medir en gris: un canal" $? "«$salida», $(stat -c %s "$S/g.raw") bytes"
# 5.3 CON GIRO: LAS MEDIDAS SON LAS DEL RESULTADO
salida=$(med "$S/foto-cmyk.jpg" "$S/foto-cmyk/trabajo.png" "$S/reg-geo" ilustracion "$S/geo.raw")
[[ "$salida" == "MEDIDAS 400x300 4" ]]; prueba "medir con operaciones: medidas del resultado" $? "«$salida»"

# --- 6. rasterizar_pdf.sh ---
ras() { bash "$ENGINE/rasterizar_pdf.sh" "$@" > "$S/ultimo-ras.log" 2>&1; }
ras "$S/prueba-k.pdf" 1 300 ilustracion "$S/pagina1.tif"
max=$(convert "$S/pagina1.tif" -separate -format '%[fx:round(100*maxima)] ' info: 2>/dev/null)
[[ "$max" == "0 0 0 100 " ]]; prueba "rasterizar en CMYK conserva el 100 % K" $? "máximos C M Y K: $max"
[[ "$(id_de "$S/pagina1.tif" '%[profile:icc] %x')" == "ISO Coated v2 (ECI) 300" ]]; prueba "rasterizar asigna el perfil y los ppp" $? "$(id_de "$S/pagina1.tif" '%[profile:icc] %x %U')"
# 6.1 LA PÁGINA ENTRA COMO UN ORIGINAL MÁS Y SALE SIN PERDER EL K PURO
abrir pagina1 "$S/pagina1.tif"
printf 'rotar 90\n' > "$S/reg-rot"
exp "$S/pagina1.tif" "$S/pagina1/trabajo.png" "$S/reg-rot" cartulina "$S/x-pagina.jpg" 300
max=$(convert "$S/x-pagina.jpg" -separate -format '%[fx:round(100*maxima)] ' info: 2>/dev/null)
c=$(convert "$S/x-pagina.jpg" -separate -format '%[fx:round(100*maxima)] ' info: 2>/dev/null | cut -d' ' -f1-3)
[[ "$c" == "0 0 0" ]]; prueba "PDF → abrir → girar → exportar: el negro sigue puro" $? "máximos C M Y K: $max"
ras "$S/prueba-k.pdf" 2 150 pantalla "$S/pagina2.png"
[[ $? -eq 0 && "$(id_de "$S/pagina2.png" '%[colorspace]')" == sRGB ]]; prueba "rasterizar en RGB" $? ""
ras "$S/prueba-k.pdf" 9 300 ilustracion "$S/pagina9.tif"; [[ $? -ne 0 ]]
prueba "rasterizar frena con una página que no existe" $? ""
# 6.2 PDF PARA UN DESTINO GRIS: SE RASTERIZA EN CMYK CON LA BASE DEL PAPEL
ras "$S/prueba-k.pdf" 1 300 gris-obra-ahuesado "$S/pagina1-gris.tif"
r=$?
max=$(convert "$S/pagina1-gris.tif" -separate -format '%[fx:round(100*maxima)] ' info: 2>/dev/null)
[[ $r -eq 0 && "$max" == "0 0 0 100 " && "$(id_de "$S/pagina1-gris.tif" '%[profile:icc]')" == "ISO Uncoated Yellowish" ]]
prueba "rasterizar para gris: CMYK con la base del papel, 100 % K" $? "máximos $max, perfil «$(id_de "$S/pagina1-gris.tif" '%[profile:icc]')»"
abrir pagina1-gris "$S/pagina1-gris.tif"
exp "$S/pagina1-gris.tif" "$S/pagina1-gris/trabajo.png" /dev/null gris-obra-ahuesado "$S/x-pagina-gris.jpg" 0
k=$(convert "$S/x-pagina-gris.jpg" -format '%[colorspace] %[fx:round(100*(1-minima))]' info: 2>/dev/null)
[[ "$k" == "Gray 100" ]]; prueba "PDF → gris: el texto en 100 % K llega como K 100" $? "«$k»"
# 6.3 CAMBIAR DE PAPEL CONVIRTIENDO EL CMYK LLEVA EL K PURO A CUATRO TINTAS: POR
# ESO, CON UN PDF, GAMBAS VUELVE A RASTERIZAR (AR-01). LA PRUEBA DEJA ASENTADO EL MOTIVO
exp "$S/pagina1.tif" "$S/pagina1/trabajo.png" /dev/null obra-blanco "$S/x-pagina-otro.jpg" 0
c=$(convert "$S/x-pagina-otro.jpg" -separate -format '%[fx:round(100*maxima)] ' info: 2>/dev/null)
[[ "$(echo "$c" | cut -d' ' -f1)" -gt 0 ]]; prueba "el motivo: CMYK de ilustración a obra blanco pierde el K puro" $? "máximos C M Y K: $c"
ras "$S/prueba-k.pdf" 1 300 obra-blanco "$S/pagina1-obra.tif"
max=$(convert "$S/pagina1-obra.tif" -separate -format '%[fx:round(100*maxima)] ' info: 2>/dev/null)
[[ "$max" == "0 0 0 100 " ]]; prueba "la solución: rasterizar de nuevo para obra blanco" $? "máximos C M Y K: $max"

# 6.4 SIN RESOLUCIÓN DECLARADA Y CON TONO: LA SALIDA SALE DE LA COPIA DE TRABAJO
# (UN PNG EN PÍXELES POR cm, COMO EL QUE ESCRIBE GAMBAS) Y TIENE QUE QUEDAR SIN
# DECLARAR, NO A 72 PÍXELES POR cm
convert "$S/foto-srgb/trabajo.png" -units PixelsPerCentimeter -density 37.8 "$S/trabajo-ppc.png"
printf 'tono normalizar\n' > "$S/reg-tono-ppc"
exp "$S/foto-srgb.jpg" "$S/trabajo-ppc.png" "$S/reg-tono-ppc" ilustracion "$S/x-sin-ppp.jpg" 0
u=$(id_de "$S/x-sin-ppp.jpg" '%U')
[[ "$u" == Undefined ]]; prueba "sin ppp en el original y con tono: la salida queda sin declarar" $? "unidad «$u»"

# --- 7. preparar_perfiles.sh LEE LOS GRISES DE destinos.conf ---
# SOLO SI ESTÁ EL PAQUETE DE LA ECI (NO VIAJA EN EL REPOSITORIO NI EN EL
# PROYECTO: VIVE EN ~/.gbarte, FUERA DE LO QUE EMPAQUETA gba3)
ZIP="${GBARTE_ECI_ZIP:-$HOME/.gbarte/eci_offset_2009.zip}"
if [[ -f "$ZIP" ]]; then
    rm -rf "$S/perfiles-nuevos"
    bash "$ENGINE/preparar_perfiles.sh" "$ZIP" "$S/perfiles-nuevos" > "$S/preparar.log" 2>&1
    r=$?
    iguales=0
    for f in gris-obra-blanco.icc gris-obra-ahuesado.icc gris-ilustracion.icc sRGB.icc; do
        cmp -s "$S/perfiles-nuevos/$f" "$P/$f" && iguales=$((iguales + 1))
    done
    [[ $r -eq 0 && $iguales -eq 4 ]]; prueba "preparar_perfiles desde destinos.conf: los mismos perfiles, byte a byte" $? "$iguales de 4 iguales"
else
    echo "(sin $ZIP: se saltea la prueba de preparar_perfiles.sh)"
fi

# --- 8. RESUMEN ---
echo
echo "pasan $PASAN, fallan $FALLAN"
[[ $FALLAN -eq 0 ]]
