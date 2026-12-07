#!/usr/bin/env bash
# ============================================================================
# Script    : publicar.sh
# Propósito : Publica una versión de gbArte en GitHub: el .deb y el instalador
#             generado desde la plantilla, con las notas de release.txt. Sigue
#             el modelo del publicador de gbpublisher (SC-107).
#
# USO (desde cualquier carpeta)
#   bash .hidden/distribucion/publicar.sh                  publica la versión
#                                                          del .deb
#   bash .hidden/distribucion/publicar.sh --ensayo <dir>   arma todo en <dir>,
#                                                          sin etiquetar ni
#                                                          subir: para probar
#                                                          el instalador antes
#   bash .hidden/distribucion/publicar.sh --revision <N>   reemplaza solo
#                                                          instalador.sh en la
#                                                          versión publicada
#
# DE DÓNDE TOMA CADA COSA
#   El .deb: el único que haya en ~/Dropbox/ubuntu/gbArte (o en GBA_DIR_DEB).
#   Las notas: .hidden/distribucion/release.txt («PRERELEASE: no|si», «---» y
#   lo que trae la versión). Les agrega la línea para pegar.
#
# QUÉ CONTROLA ANTES (Y FRENA SI NO SE CUMPLE)
#   - Un solo .deb, con la versión de Version= en .project.
#   - El engine/ y destinos.conf del .deb iguales a los de .hidden.
#   - Que el .deb no traiga perfiles ni paquetes (.icc, .icm, .zip) y que el
#     ejecutable pese menos de 1 MB: gba3 mete en él toda carpeta visible
#     del proyecto, y el 06/12/2026 un .deb de 67 MB llevaba perfiles de
#     Adobe y de la ECI que no se pueden redistribuir (AR-06).
#   - Salvo en --ensayo: el repositorio limpio y empujado, y la etiqueta
#     sin usar (o, con --revision, la versión ya publicada).
#
# QUÉ SUBE
#   <paquete>.deb e instalador.sh. El nombre del instalador es fijo:
#   LEER-INSTALADOR.md apunta a releases/latest/download/instalador.sh.
#
# SALIDA: 0 publicado (o ensayo armado, o cancelado); 1 algo frenó.
# ============================================================================

set -uo pipefail

# --- 0. CONFIGURACIÓN ---
REPO="albertomoyano/gbArte"
DIR_DEB="${GBA_DIR_DEB:-${HOME}/Dropbox/ubuntu/gbArte}"
DIR_DISTRIBUCION="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DIR_REPO="$(cd "${DIR_DISTRIBUCION}/../.." && pwd)"
PLANTILLA="${DIR_DISTRIBUCION}/instalador.sh.in"
RELEASE_TXT="${DIR_DISTRIBUCION}/release.txt"
# EL EJECUTABLE DE UN PROYECTO SANO PESA UNOS CIENTOS DE KB (206 KB EL
# 06/12/2026). MÁS DE 1 MB QUIERE DECIR QUE ENTRÓ ALGO QUE NO ES CÓDIGO
TOPE_EJECUTABLE=1048576

if [ -t 1 ]; then
  ROJO=$'\e[0;31m'; VERDE=$'\e[0;32m'; NEGRITA=$'\e[1m'; RESET=$'\e[0m'
else
  ROJO=""; VERDE=""; NEGRITA=""; RESET=""
fi

ok()    { echo "${VERDE}✔${RESET} $*"; }
error() { echo "${ROJO}✖${RESET} $*" >&2; }

# ============================================
# Función   : frenar
# Propósito : Termina con un error
# Parámetros: $* — el motivo
# ============================================
frenar() {
  error "$*"
  exit 1
}

# --- 1. ARGUMENTOS ---
MODO="publicar"
ENSAYO_DIR=""
REVISION="0"
case "${1:-}" in
  "")         ;;
  --ensayo)   MODO="ensayo";   ENSAYO_DIR="${2:-}"; [ -n "$ENSAYO_DIR" ] || frenar "Uso: publicar.sh --ensayo <carpeta>" ;;
  --revision) MODO="revision"; REVISION="${2:-}"; [[ "$REVISION" =~ ^[1-9][0-9]*$ ]] || frenar "Uso: publicar.sh --revision <número, desde 1>" ;;
  *)          frenar "Opción desconocida: $1. Ver el encabezado del script." ;;
esac

for comando in git dpkg-deb sha256sum sed sort find stat; do
  command -v "$comando" >/dev/null 2>&1 || frenar "Falta el programa «${comando}»."
done
if [ "$MODO" != "ensayo" ]; then
  command -v gh >/dev/null 2>&1 || frenar "Falta gh (GitHub CLI)."
fi

TMP="$(mktemp -d /tmp/gbarte-publicar.XXXXXX)" || frenar "No se pudo crear una carpeta temporal."
trap 'rm -rf -- "$TMP"' EXIT

echo
echo "${NEGRITA}gbArte — publicación (${MODO})${RESET}"
echo

# --- 2. EL .deb Y SU VERSIÓN ---
mapfile -t DEBS < <(find "$DIR_DEB" -maxdepth 1 -name '*.deb' -type f | sort)
[ "${#DEBS[@]}" -eq 1 ] || frenar "Tiene que haber exactamente un .deb en ${DIR_DEB} (hay ${#DEBS[@]})."
DEB="${DEBS[0]}"
DEB_NOMBRE="$(basename "$DEB")"
# EL NOMBRE ES gbarte_0.0.2-0ubuntu1_all.deb: LA VERSIÓN ES EL SEGUNDO CAMPO
# SEPARADO POR _, HASTA EL GUION
VERSION="$(cut -d'_' -f2 <<< "$DEB_NOMBRE" | cut -d'-' -f1)"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || frenar "No se pudo leer la versión de ${DEB_NOMBRE}."
TAG="v${VERSION}"
VERSION_PROYECTO="$(sed -n 's/^Version=//p' "${DIR_REPO}/.project")"
[ "$VERSION_PROYECTO" = "$VERSION" ] || frenar "El .deb es ${VERSION} y .project dice ${VERSION_PROYECTO}: el .deb no es de este repositorio."
ok "Paquete: ${DEB_NOMBRE}"

dpkg-deb -x "$DEB" "${TMP}/deb" || frenar "No se pudo abrir el .deb."

# --- 3. LO QUE EL .deb NO PUEDE TRAER ---
# PERFILES O PAQUETES SUELTOS, Y UN EJECUTABLE INFLADO (gba3 EMPAQUETA TODA
# CARPETA VISIBLE DEL PROYECTO: UN perfiles/ O UNA SALIDA DE PRUEBAS QUE
# QUEDÓ ADENTRO VIAJA EN EL EJECUTABLE, NO COMO ARCHIVO SUELTO)
mapfile -t PROHIBIDOS < <(find "${TMP}/deb" -type f \( -iname '*.icc' -o -iname '*.icm' -o -iname '*.zip' \) | sed "s|^${TMP}/deb||")
if [ "${#PROHIBIDOS[@]}" -gt 0 ]; then
  error "El .deb trae perfiles o paquetes que no pueden viajar con gbArte (AR-06):"
  printf '    %s\n' "${PROHIBIDOS[@]}" >&2
  frenar "Quítelos del proyecto y vuelva a generar el .deb."
fi
EJECUTABLE="${TMP}/deb/usr/bin/gbArte"
[ -f "$EJECUTABLE" ] || frenar "El .deb no trae usr/bin/gbArte."
PESO="$(stat -c %s "$EJECUTABLE")"
if [ "$PESO" -gt "$TOPE_EJECUTABLE" ]; then
  frenar "El ejecutable pesa ${PESO} bytes (tope ${TOPE_EJECUTABLE}): entró al proyecto una carpeta visible que no es código (¿perfiles/, minitests/, pruebas/salida/?). Bórrela y vuelva a generar el .deb."
fi
ok "Sin perfiles ni paquetes; ejecutable de ${PESO} bytes"

# --- 4. engine/ Y destinos.conf DEL .deb CONTRA EL REPOSITORIO ---
# UN .deb ARMADO ANTES DEL ÚLTIMO CAMBIO EN engine/ INSTALARÍA SCRIPTS QUE NO
# SON LOS DEL REPOSITORIO. SE COMPARAN LOS ARCHIVOS QUE SIGUE git, Y SE
# NOMBRA LO QUE EL .deb TRAE DE MÁS
DIR_USR="${TMP}/deb/usr/share/gbarte"
[ -d "${DIR_USR}/engine" ] || frenar "El .deb no trae usr/share/gbarte/engine (¿falta en ExtraFiles del proyecto?)."
DIFERENCIAS=()
while IFS= read -r rel; do
  r="${rel#.hidden/engine/}"
  if [ ! -f "${DIR_USR}/engine/${r}" ]; then
    DIFERENCIAS+=("falta en el .deb: engine/${r}")
  elif ! cmp -s "${DIR_REPO}/${rel}" "${DIR_USR}/engine/${r}"; then
    DIFERENCIAS+=("distinto: engine/${r}")
  fi
done < <(git -C "$DIR_REPO" ls-files ".hidden/engine")
while IFS= read -r f; do
  r="${f#"${DIR_USR}"/engine/}"
  git -C "$DIR_REPO" ls-files --error-unmatch ".hidden/engine/${r}" >/dev/null 2>&1 \
    || DIFERENCIAS+=("el .deb trae y el repositorio no sigue: engine/${r}")
done < <(find "${DIR_USR}/engine" -type f | sort)
cmp -s "${DIR_REPO}/.hidden/destinos.conf" "${DIR_USR}/destinos.conf" || DIFERENCIAS+=("distinto o ausente: destinos.conf")
if [ "${#DIFERENCIAS[@]}" -gt 0 ]; then
  error "El .deb no es el del repositorio:"
  printf '    %s\n' "${DIFERENCIAS[@]}" >&2
  frenar "Vuelva a generar el .deb desde el repositorio actual."
fi
ok "engine/ y destinos.conf del .deb iguales a los del repositorio"

# --- 5. LAS NOTAS ---
[ -f "$RELEASE_TXT" ] || frenar "Falta ${RELEASE_TXT}."
PRERELEASE_FLAG=""
if head -n 1 "$RELEASE_TXT" | tr '[:upper:]' '[:lower:]' | grep -q "prerelease: si"; then
  PRERELEASE_FLAG="--prerelease"
fi
NOTAS_PROPIAS="$(awk '/^---$/{f=1; next} f{print}' "$RELEASE_TXT")"
[ -n "$(tr -d '[:space:]' <<< "$NOTAS_PROPIAS")" ] || frenar "No hay notas en ${RELEASE_TXT} (¿falta el separador ---?)."

# --- 6. EL REPOSITORIO ---
COMMIT="$(git -C "$DIR_REPO" rev-parse HEAD)"
if [ "$MODO" != "ensayo" ]; then
  # LIMPIO: LO PUBLICADO TIENE QUE PODER RECONSTRUIRSE DESDE LA ETIQUETA
  [ -z "$(git -C "$DIR_REPO" status --porcelain)" ] || frenar "El repositorio tiene cambios sin commit (git status)."
  git -C "$DIR_REPO" fetch --quiet origin || frenar "No se pudo consultar el repositorio remoto."
  REMOTO="$(git -C "$DIR_REPO" rev-parse '@{u}' 2>/dev/null)" || frenar "La rama no sigue a una rama remota."
  [ "$COMMIT" = "$REMOTO" ] || frenar "La rama no está empujada, o le falta traer cambios (git push / git pull)."
  ok "Repositorio limpio y empujado (${COMMIT:0:10})"
  if [ "$MODO" = "publicar" ]; then
    if git -C "$DIR_REPO" rev-parse -q --verify "refs/tags/${TAG}" >/dev/null \
       || [ -n "$(git -C "$DIR_REPO" ls-remote --tags origin "refs/tags/${TAG}")" ]; then
      frenar "La etiqueta ${TAG} ya existe. Para corregir solo el instalador: --revision <N>."
    fi
  else
    gh release view "$TAG" --repo "$REPO" >/dev/null 2>&1 || frenar "La versión ${TAG} no está publicada."
  fi
fi

# --- 7. LO QUE SE SUBE ---
SALIDA="${TMP}/salida"
mkdir -p "$SALIDA"

if [ "$MODO" = "revision" ]; then
  # UNA REVISIÓN NO CAMBIA EL .deb: SE TOMA EL PUBLICADO, Y EL DE DROPBOX
  # TIENE QUE SER EL MISMO
  gh release download "$TAG" --repo "$REPO" --dir "$SALIDA" --pattern "$DEB_NOMBRE" \
    || frenar "No se pudo bajar el .deb publicado de ${TAG}."
  cmp -s "$DEB" "${SALIDA}/${DEB_NOMBRE}" || frenar "El .deb de ${DIR_DEB} no es el publicado en ${TAG}: una revisión solo cambia el instalador."
else
  cp "$DEB" "${SALIDA}/" || frenar "No se pudo copiar el .deb."
fi
DEB_SHA="$(sha256sum "${SALIDA}/${DEB_NOMBRE}" | cut -d' ' -f1)"

# EL INSTALADOR: LA PLANTILLA CON LAS MARCAS REEMPLAZADAS. LOS VALORES SON
# NÚMEROS DE VERSIÓN, HUELLAS Y NOMBRES DE ARCHIVO: NO TIENEN «|»
sed -e "s|@VERSION@|${VERSION}|g" \
    -e "s|@REVISION@|${REVISION}|g" \
    -e "s|@DEB_NOMBRE@|${DEB_NOMBRE}|g" \
    -e "s|@DEB_SHA@|${DEB_SHA}|g" \
    -e "s|@GENERADO@|$(date '+%Y-%m-%d %H:%M') desde ${COMMIT:0:10}|g" \
    "$PLANTILLA" > "${SALIDA}/instalador.sh"
if grep -nE '@[A-Z_]+@' "${SALIDA}/instalador.sh" >&2; then
  frenar "Quedaron marcas sin reemplazar en el instalador."
fi
bash -n "${SALIDA}/instalador.sh" || frenar "El instalador generado tiene un error de sintaxis."
chmod 755 "${SALIDA}/instalador.sh"

# LAS NOTAS: LAS DE release.txt Y LA LÍNEA PARA PEGAR. LA LÍNEA APUNTA A ESTA
# VERSIÓN, NO A latest: LAS NOTAS DE UNA VERSIÓN VIEJA TIENEN QUE SEGUIR
# INSTALANDO ESA VERSIÓN
{
  printf '%s\n' "$NOTAS_PROPIAS"
  echo
  echo "### Instalación"
  echo
  echo "Lea antes [LEER-INSTALADOR.md](https://github.com/${REPO}/blob/${TAG}/LEER-INSTALADOR.md). Después, en una terminal, pegue esta línea:"
  echo
  echo '```'
  echo "curl -fsSLo instalador.sh https://github.com/${REPO}/releases/download/${TAG}/instalador.sh && bash instalador.sh"
  echo '```'
  echo
  echo "Para desinstalar: \`bash instalador.sh --desinstalar\`."
} > "${SALIDA}/notas.md"

ok "Instalador generado (revisión ${REVISION})"

# --- 8. RESUMEN Y CONFIRMACIÓN ---
echo
echo "=========================================="
echo "  ${NEGRITA}${TAG}${RESET} — ${MODO}"
echo "=========================================="
echo "  .deb      : ${DEB_NOMBRE}"
echo "  instalador: instalador.sh (revisión ${REVISION})"
echo "  commit    : ${COMMIT:0:10}"
if [ -n "$PRERELEASE_FLAG" ]; then echo "  tipo      : PRE-RELEASE"; else echo "  tipo      : ESTABLE"; fi
echo
echo "  Notas:"
sed 's/^/    /' "${SALIDA}/notas.md"
echo "=========================================="
echo

if [ "$MODO" = "ensayo" ]; then
  mkdir -p "$ENSAYO_DIR" || frenar "No se pudo crear ${ENSAYO_DIR}."
  cp "${SALIDA}"/* "$ENSAYO_DIR/" || frenar "No se pudo copiar a ${ENSAYO_DIR}."
  ok "Ensayo armado en ${ENSAYO_DIR}"
  echo
  echo "  Copie esa carpeta a la máquina de prueba y, ahí, ejecute:"
  echo "    bash instalador.sh"
  echo "  El instalador usa el .deb que está a su lado y no lo descarga. Si"
  echo "  copia también eci_offset_2009.zip a esa carpeta, tampoco baja ese."
  exit 0
fi

read -r -p "¿Publicar? [s/n]: " CONFIRMAR
case "${CONFIRMAR,,}" in
  s|si|sí) ;;
  *) echo "No se publicó nada."; exit 0 ;;
esac

# --- 9. PUBLICACIÓN ---
if [ "$MODO" = "publicar" ]; then
  # LA ETIQUETA SE CREA EN EL COMMIT CONTROLADO, NO EN LA PUNTA DE LA RAMA
  # PRINCIPAL DE ESE MOMENTO
  gh release create "$TAG" \
     "${SALIDA}/${DEB_NOMBRE}" "${SALIDA}/instalador.sh" \
     --repo "$REPO" --title "gbArte ${TAG}" --notes-file "${SALIDA}/notas.md" \
     --target "$COMMIT" $PRERELEASE_FLAG \
     || frenar "La publicación falló: el motivo está más arriba."
else
  # --clobber BORRA EL instalador.sh PUBLICADO Y SUBE EL NUEVO. LA REVISIÓN
  # QUEDA ESCRITA ADENTRO Y EN EL REGISTRO DE CADA INSTALACIÓN
  gh release upload "$TAG" "${SALIDA}/instalador.sh" --repo "$REPO" --clobber \
     || frenar "No se pudo reemplazar el instalador: el motivo está más arriba."
fi

echo
ok "${TAG} publicado."
