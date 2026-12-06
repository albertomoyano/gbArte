#!/usr/bin/env bash
# ============================================================================
# Archivo   : comun.sh
# Propósito : FUNCIONES COMPARTIDAS POR LOS SCRIPTS DE engine/ DE gbArte. SE
#             CARGA CON source; NO SE EJECUTA SOLO.
#             LA RECETA DE COLOR (AR-01, AR-03, AR-04): PERFIL DE ORIGEN
#             SIEMPRE EXPLÍCITO, COLORIMÉTRICO RELATIVO CON COMPENSACIÓN DE
#             PUNTO NEGRO SIEMPRE EXPLÍCITO, PERFIL EMBEBIDO EN LA SALIDA.
#             EXPORTAR Y MEDIR PASAN POR LA MISMA FUNCIÓN (convertir_documento):
#             EL NÚMERO DEL CUENTAGOTAS ES EL DEL ARCHIVO.
# ============================================================================

# --- RUTAS ---
# LOS RECURSOS DEL PAQUETE SE LEEN EN SU LUGAR (EL MODELO DE gbpublisher,
# SC-11): destinos.conf ESTÁ AL LADO DE engine/, INSTALADO EN /usr/share/gbarte/
# Y DESDE EL IDE EN .hidden/. readlink -f SOBRE ESTE MISMO ARCHIVO
DIR_RECURSOS="$(dirname "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")")"
RUTA_DESTINOS="${GBARTE_DESTINOS:-$DIR_RECURSOS/destinos.conf}"
# LOS PERFILES NO VIAJAN CON gbArte: LOS ARMA EL INSTALADOR (AR-01). DESDE EL
# IDE, GAMBAS PASA GBARTE_PERFILES CON ~/.gbarte/perfiles; EL ARNÉS, CON SU
# CARPETA DE PRUEBA
RUTA_PERFILES="${GBARTE_PERFILES:-/usr/share/gbarte/perfiles}"

# --- TOPE DE Qt PARA ABRIR UNA IMAGEN: 128 MiB A 4 BYTES POR PÍXEL (AR-02, 6) ---
TOPE_PIXELES=33554432

# --- PERFIL QUE SE ASUME PARA UN CMYK SIN PERFIL: FOGRA39, COMO gbpublisher ---
PERFIL_CMYK_SUPUESTO="ISOcoated_v2_eci.icc"

# --- CALIDAD DE LOS JPG DE SALIDA, SIN SUBMUESTREO DE COLOR (4:4:4) ---
CALIDAD_JPG=95

# --- MENSAJES (COMO LOS DE engine/ DE gbpublisher) ---
VERDE=$'\e[32m'; ROJO=$'\e[31m'; AMARILLO=$'\e[33m'; NORMAL=$'\e[0m'
ok()    { echo "${VERDE}[OK]${NORMAL} $*"; }
aviso() { echo "${AMARILLO}[AVISO]${NORMAL} $*"; }
falla() { echo "${ROJO}[FALLA]${NORMAL} $*" >&2; }

# ============================================================================
# Función   : perfil
# Propósito : RUTA COMPLETA DE UN PERFIL DE LA CARPETA DE PERFILES
# Parámetros: $1 nombre del archivo
# Retorna   : imprime la ruta; 1 si el archivo no está
# ============================================================================
perfil() {
    local ruta="$RUTA_PERFILES/$1"
    [[ -f "$ruta" ]] || { falla "falta el perfil $ruta"; return 1; }
    echo "$ruta"
}

# ============================================================================
# Función   : leer_destino
# Propósito : BUSCAR UN DESTINO EN destinos.conf
# Parámetros: $1 id del destino
# Retorna   : 0 y deja DESTINO_NOMBRE, DESTINO_TIPO (cmyk|gris|rgb),
#             DESTINO_PERFIL Y DESTINO_BASE (RUTAS COMPLETAS; LA BASE ES EL
#             PERFIL CON QUE SE RASTERIZA UN PDF); 1 si no existe o falta un perfil
# ============================================================================
leer_destino() {
    local id="$1" linea campo_id nombre tipo archivo base
    [[ -f "$RUTA_DESTINOS" ]] || { falla "falta $RUTA_DESTINOS"; return 1; }
    while IFS= read -r linea; do
        # LAS LÍNEAS CON # Y LAS VACÍAS SE SALTEAN
        [[ -z "$linea" || "$linea" == \#* ]] && continue
        IFS='|' read -r campo_id nombre tipo archivo base <<< "$linea"
        [[ "$campo_id" == "$id" ]] || continue
        [[ -n "$base" ]] || { falla "el destino «$id» no tiene el quinto campo (base) en $RUTA_DESTINOS"; return 1; }
        DESTINO_NOMBRE="$nombre"
        DESTINO_TIPO="$tipo"
        DESTINO_PERFIL=$(perfil "$archivo") || return 1
        DESTINO_BASE=$(perfil "$base") || return 1
        return 0
    done < "$RUTA_DESTINOS"
    falla "el destino «$id» no está en $RUTA_DESTINOS"
    return 1
}

# ============================================================================
# Función   : describir_perfil
# Propósito : LA DESCRIPCIÓN DE UN PERFIL TAL COMO LA DA identify EN UNA IMAGEN
#             QUE LO TIENE EMBEBIDO: SIRVE PARA COMPARAR EL PERFIL DE UN
#             ORIGINAL CON EL DE UN DESTINO
# Parámetros: $1 ruta del perfil; $2 tipo (cmyk|gris|rgb)
# Retorna   : imprime la descripción
# ============================================================================
describir_perfil() {
    local espacio=sRGB
    [[ "$2" == cmyk ]] && espacio=CMYK
    [[ "$2" == gris ]] && espacio=Gray
    convert -size 1x1 xc:white -colorspace "$espacio" -profile "$1" -format '%[profile:icc]' info: 2>/dev/null
}

# ============================================================================
# Función   : datos_imagen
# Propósito : LEER CON identify LO QUE HACE FALTA DE UNA IMAGEN (PRIMER CUADRO)
# Parámetros: $1 ruta de la imagen
# Retorna   : 0 y deja IMG_ANCHO, IMG_ALTO, IMG_ESPACIO (sRGB|CMYK|Gray|...),
#             IMG_PROFUNDIDAD, IMG_PPP (ENTERO EN ppp; 0 SI NO ESTÁ DECLARADA),
#             IMG_ALFA (si|no), IMG_FORMATO, IMG_PERFIL (VACÍO SI NO TIENE O SI
#             ES EL sRGB ESTÁNDAR DE UN PNG, GV-156) Y IMG_TIPO (cmyk|gris|rgb);
#             1 SI identify NO LA LEE
# Nota      : EL PERFIL VA ÚLTIMO EN EL FORMATO: SU DESCRIPCIÓN ES TEXTO LIBRE
# ============================================================================
datos_imagen() {
    local datos resto unidad x
    datos=$(identify -format '%w|%h|%[colorspace]|%[depth]|%x|%U|%A|%m|%[profile:icc]' "$1[0]" 2>/dev/null) || return 1
    [[ -n "$datos" ]] || return 1
    IFS='|' read -r IMG_ANCHO IMG_ALTO IMG_ESPACIO IMG_PROFUNDIDAD x unidad IMG_ALFA IMG_FORMATO resto <<< "$datos"
    IMG_PERFIL="$resto"

    # --- RESOLUCIÓN EN ppp ENTEROS: EL PNG LA GUARDA POR CENTÍMETRO ---
    case "$unidad" in
        PixelsPerInch)       IMG_PPP=$(awk -v v="$x" 'BEGIN { printf "%d", v + 0.5 }') ;;
        PixelsPerCentimeter) IMG_PPP=$(awk -v v="$x" 'BEGIN { printf "%d", v * 2.54 + 0.5 }') ;;
        *)                   IMG_PPP=0 ;;
    esac

    # --- TRANSPARENCIA: True Y Blend LA TIENEN ---
    case "$IMG_ALFA" in True|Blend) IMG_ALFA=si ;; *) IMG_ALFA=no ;; esac

    # --- TIPO DE COLOR ---
    case "$IMG_ESPACIO" in
        CMYK) IMG_TIPO=cmyk ;;
        Gray) IMG_TIPO=gris ;;
        *)    IMG_TIPO=rgb ;;
    esac
    return 0
}

# ============================================================================
# Función   : opciones_origen
# Propósito : LAS OPCIONES DE ImageMagick QUE DEJAN LA IMAGEN CON SU PERFIL DE
#             ORIGEN EXPLÍCITO (AR-03). CON PERFIL EMBEBIDO NO HACE FALTA NADA:
#             EL -profile DE DESTINO CONVIERTE DESDE ÉL. SIN PERFIL SE ASIGNA:
#             sRGB A UN RGB, FOGRA39 A UN CMYK; UN GRIS SIN PERFIL SE TOMA COMO
#             sRGB NEUTRO (LO QUE MUESTRA LA PANTALLA)
# Parámetros: usa IMG_TIPO e IMG_PERFIL de datos_imagen
# Retorna   : deja el arreglo ORIGEN; 1 si falta un perfil
# ============================================================================
opciones_origen() {
    local p
    ORIGEN=()
    [[ -n "$IMG_PERFIL" ]] && return 0
    case "$IMG_TIPO" in
        cmyk) p=$(perfil "$PERFIL_CMYK_SUPUESTO") || return 1; ORIGEN=(-profile "$p") ;;
        gris) p=$(perfil sRGB.icc) || return 1; ORIGEN=(-colorspace sRGB -type TrueColor -profile "$p") ;;
        *)    p=$(perfil sRGB.icc) || return 1; ORIGEN=(-profile "$p") ;;
    esac
    return 0
}

# ============================================================================
# Función   : leer_registro
# Propósito : TRADUCIR EL REGISTRO DE OPERACIONES DEL DOCUMENTO (LO ESCRIBE
#             m_Documento) A OPCIONES DE ImageMagick. UNA OPERACIÓN POR LÍNEA:
#               rotar 90 | rotar -90
#               recortar <ancho> <alto> <x> <y>
#               tamano <ancho> <alto>
#               tono <nombre>       (BALANCE, NORMALIZAR, ENFOCAR, MOTAS, GRISES)
#             LAS DE GEOMETRÍA SE REPRODUCEN SOBRE EL ORIGINAL EN EL MISMO ORDEN:
#             LAS COORDENADAS SON LAS DEL MOMENTO Y COINCIDEN SIN CUENTAS (AR-01)
# Parámetros: $1 ruta del registro (PUEDE NO EXISTIR: SIN OPERACIONES)
# Retorna   : 0 y deja OPS (arreglo) y REG_TONO (si|no); 1 si una línea no se
#             entiende (NO SE ADIVINA: SE FRENA)
# ============================================================================
leer_registro() {
    local linea op a b c d n=0
    OPS=()
    REG_TONO=no
    [[ -f "$1" ]] || return 0
    while IFS= read -r linea; do
        n=$((n + 1))
        [[ -z "$linea" ]] && continue
        read -r op a b c d <<< "$linea"
        case "$op" in
            rotar)
                [[ "$a" == 90 || "$a" == -90 ]] || { falla "registro, línea $n: rotar admite 90 o -90 («$linea»)"; return 1; }
                OPS+=(-rotate "$a") ;;
            recortar)
                [[ "$a" =~ ^[0-9]+$ && "$b" =~ ^[0-9]+$ && "$c" =~ ^[0-9]+$ && "$d" =~ ^[0-9]+$ ]] || { falla "registro, línea $n: «$linea»"; return 1; }
                OPS+=(-crop "${a}x${b}+${c}+${d}" +repage) ;;
            tamano)
                [[ "$a" =~ ^[0-9]+$ && "$b" =~ ^[0-9]+$ ]] || { falla "registro, línea $n: «$linea»"; return 1; }
                OPS+=(-resize "${a}x${b}!") ;;
            tono)
                REG_TONO=si ;;
            *)
                falla "registro, línea $n: operación desconocida «$linea»"; return 1 ;;
        esac
    done < "$1"
    return 0
}

# ============================================================================
# Función   : convertir_documento
# Propósito : EL NÚCLEO DE exportar.sh Y medir.sh. ELIGE LA FUENTE, APLICA LA
#             RECETA DE COLOR DEL DESTINO Y ESCRIBE LA SALIDA (UN JPG/PNG O UN
#             CRUDO DE 8 BITS PARA EL CUENTAGOTAS).
#             LA FUENTE (AR-01):
#               SIN OPERACIONES DE TONO: EL ORIGINAL, CON LAS DE GEOMETRÍA
#                 REPRODUCIDAS. SI ADEMÁS EL ORIGINAL YA ESTÁ EN EL PERFIL DEL
#                 DESTINO, NO SE CONVIERTE EL COLOR: SIN PÉRDIDA.
#               CON OPERACIONES DE TONO: LA COPIA DE TRABAJO (sRGB DE GAMBAS).
# Parámetros: $1 modo (exportar|medir); $2 original; $3 copia de trabajo;
#             $4 registro; $5 id del destino; $6 salida; $7 ppp (0 = no declarar)
# Retorna   : 0 si la salida quedó escrita; 1 si no. Deja CAMINO con lo que hizo
# ============================================================================
convertir_documento() {
    local modo="$1" original="$2" trabajo="$3" registro="$4" destino="$5" salida="$6" ppp="$7"
    local fuente desc_origen desc_destino ext temporal formato
    local alfa_original
    local origen_ops=() color=() alfa=() densidad=() final=()

    # --- 1. DESTINO, REGISTRO Y DATOS DEL ORIGINAL ---
    leer_destino "$destino" || return 1
    leer_registro "$registro" || return 1
    datos_imagen "$original" || { falla "identify no lee $original"; return 1; }
    alfa_original="$IMG_ALFA"

    # --- 2. LA FUENTE ---
    if [[ "$REG_TONO" == no ]]; then
        fuente="$original[0]"
        opciones_origen || return 1
        # -auto-orient: EL GIRO DE UNA FOTO CON ETIQUETA EXIF, IGUAL QUE EN abrir.sh
        origen_ops=(-auto-orient "${ORIGEN[@]}" "${OPS[@]}")
        CAMINO="desde el original"
        # ¿YA ESTÁ EN EL PERFIL DEL DESTINO? ENTONCES NO SE TOCA EL COLOR
        if [[ "$IMG_TIPO" == "$DESTINO_TIPO" && "$DESTINO_TIPO" != rgb ]]; then
            desc_origen="$IMG_PERFIL"
            [[ -z "$desc_origen" && "$IMG_TIPO" == cmyk ]] && desc_origen=$(describir_perfil "$(perfil "$PERFIL_CMYK_SUPUESTO")" cmyk)
            desc_destino=$(describir_perfil "$DESTINO_PERFIL" "$DESTINO_TIPO")
            if [[ -n "$desc_origen" && "$desc_origen" == "$desc_destino" ]]; then
                CAMINO="desde el original, sin conversión de color (ya está en $desc_destino)"
            fi
        fi
    else
        [[ -f "$trabajo" ]] || { falla "falta la copia de trabajo $trabajo"; return 1; }
        fuente="$trabajo"
        # LA COPIA DE TRABAJO ES sRGB SIN PERFIL (LA ESCRIBE GAMBAS, AR-02): SE ASIGNA
        origen_ops=(-profile "$(perfil sRGB.icc)")
        CAMINO="desde la copia de trabajo (hubo ajustes de tono)"
    fi

    # --- 3. LA RECETA DE COLOR: RELATIVO + BPC, EXPLÍCITOS (AR-03) ---
    if [[ "$CAMINO" != *"sin conversión"* ]]; then
        color=(-intent Relative -black-point-compensation -profile "$DESTINO_PERFIL")
    fi
    # UN GRIS DE UN CANAL; LOS DEMÁS SIN TOCAR
    [[ "$DESTINO_TIPO" == gris ]] && color+=(-type Grayscale)

    # --- 4. TRANSPARENCIA: SOLO EN UN PNG RGB CUYO ORIGINAL LA TENÍA ---
    ext="${salida##*.}"; ext="${ext,,}"
    if [[ "$modo" == exportar && "$ext" == png && "$DESTINO_TIPO" == rgb && "$alfa_original" == si ]]; then
        alfa=()
    else
        alfa=(-background white -alpha remove -alpha off)
    fi

    # --- 5. RESOLUCIÓN DECLARADA (GAMBAS LA PIERDE, AR-02) ---
    # ppp 0 = LA DEL ORIGINAL. HACE FALTA DECIRLA SIEMPRE: DESDE LA COPIA DE
    # TRABAJO SALDRÍAN LOS 96 ppp QUE ESCRIBE GAMBAS. SI EL ORIGINAL TAMPOCO LA
    # DECLARABA, LA SALIDA QUEDA SIN DECLARAR
    [[ "$ppp" =~ ^[0-9]+$ ]] || { falla "ppp inválido: «$ppp»"; return 1; }
    [[ "$ppp" -eq 0 ]] && ppp="$IMG_PPP"
    if [[ "$ppp" -gt 0 ]]; then
        densidad=(-units PixelsPerInch -density "$ppp")
    else
        # -units Undefined NO BORRA LA UNIDAD QUE TRAE LA FUENTE: DESDE LA COPIA
        # DE TRABAJO (PNG DE GAMBAS, EN PÍXELES POR cm) LA SALIDA QUEDABA A 72
        # PÍXELES POR cm, UNOS 183 ppp. -set units SÍ (MEDIDO, IM 6.9.12-98,
        # 06/12/2026)
        densidad=(-set units Undefined -density 72)
    fi

    # --- 6. FORMATO DE SALIDA ---
    case "$modo" in
        medir)
            # CRUDO DE 8 BITS: EL MISMO NÚMERO QUE TENDRÁ EL ARCHIVO (AR-01)
            case "$DESTINO_TIPO" in cmyk) formato=cmyk ;; gris) formato=gray ;; *) formato=rgb ;; esac
            final=(-depth 8)
            temporal="$salida.tmp"
            convert "$fuente" "${origen_ops[@]}" "${color[@]}" "${alfa[@]}" "${final[@]}" "$formato:$temporal" || { rm -f "$temporal"; falla "no se pudo medir"; return 1; }
            mv -f "$temporal" "$salida"
            # LAS MEDIDAS DEL RESULTADO: EL CRUDO NO TIENE ENCABEZADO
            MEDIDAS=$(convert "$fuente" "${origen_ops[@]}" -format '%wx%h' info: 2>/dev/null)
            return 0 ;;
        exportar)
            # SIN OPERACIONES, SIN CONVERSIÓN, MISMO FORMATO Y MISMOS ppp: LA SALIDA
            # ES UNA COPIA DEL ORIGINAL. RECODIFICAR UN JPG LO DEGRADARÍA SIN MOTIVO
            if [[ "$CAMINO" == *"sin conversión"* && ${#OPS[@]} -eq 0 && "$IMG_FORMATO" == JPEG \
                  && ( "$ext" == jpg || "$ext" == jpeg ) && ( "${#densidad[@]}" -eq 0 || "$ppp" == "$IMG_PPP" ) ]]; then
                cp -f "$original" "$salida.tmp" && mv -f "$salida.tmp" "$salida" || { falla "no se pudo copiar"; return 1; }
                CAMINO="copia del original: ya estaba en el destino y no hubo operaciones"
                return 0
            fi
            case "$ext" in
                jpg|jpeg) final=(-quality "$CALIDAD_JPG" -sampling-factor 1x1) ;;
                png)      [[ "$DESTINO_TIPO" == rgb ]] || { falla "un PNG solo para el destino RGB"; return 1; }
                          final=() ;;
                *)        falla "formato de salida no admitido: .$ext (jpg o png)"; return 1 ;;
            esac
            # SIN EXIF NI NADA MÁS QUE EL PERFIL: EL GIRO YA ESTÁ EN LOS PÍXELES
            final+=(-depth 8 +profile '!icc,*')
            temporal="${salida%.*}.tmp.$ext"
            convert "$fuente" "${origen_ops[@]}" "${color[@]}" "${alfa[@]}" "${densidad[@]}" "${final[@]}" "$temporal" || { rm -f "$temporal"; falla "no se pudo exportar"; return 1; }
            mv -f "$temporal" "$salida"
            return 0 ;;
    esac
    falla "modo desconocido: $modo"
    return 1
}
