# Pruebas de engine/

El arnés prueba los scripts de `.hidden/engine/` sin la interfaz. Genera sus propias
imágenes (ningún archivo de terceros ni figuras de libros) y deja todo en
`/tmp/gbarte-arnes` (o donde diga `GBARTE_ARNES_SALIDA`), fuera del proyecto:
`gba3` mete en el ejecutable toda carpeta visible del proyecto, y una salida
adentro infla el `.deb`.

El paquete de la ECI vive en `~/.gbarte/eci_offset_2009.zip`, por la misma razón
y porque no se puede redistribuir.

## 1. Armar una carpeta de perfiles de prueba

Con el mismo script que usa el instalador, en una carpeta cualquiera en lugar de
`/usr/share/gbarte/perfiles`:

    bash .hidden/engine/preparar_perfiles.sh /ruta/a/eci_offset_2009.zip ~/gbarte-perfiles-prueba

Necesita `ghostscript`, `imagemagick`, `python3-pil` y `unzip`. Verifica la huella
del paquete de la ECI y de cada perfil, copia el sRGB de Ghostscript y genera los
tres grises.

## 2. Correr el arnés

    GBARTE_PERFILES=~/gbarte-perfiles-prueba bash pruebas/arnes-engine.sh

Necesita además `lualatex` (para el PDF de prueba). `exiftool` es optativo: sin él
se saltea la prueba del giro EXIF.

Si está el paquete de la ECI en `~/.gbarte/eci_offset_2009.zip` (o donde diga
`GBARTE_ECI_ZIP`), el arnés corre además `preparar_perfiles.sh` en una carpeta propia
y compara byte a byte los grises y el sRGB con los de `GBARTE_PERFILES`.

`destinos.conf` no se pasa: `comun.sh` lo busca al lado de `engine/`, como lo hará
instalado.

Una línea por prueba (PASA / FALLA) y el resumen al final.

## 3. Correr gbArte desde el IDE

gbArte toma los perfiles de `~/.gbarte/perfiles/` cuando corre desde el IDE. Se arman
una vez:

    bash .hidden/engine/preparar_perfiles.sh ~/.gbarte/eci_offset_2009.zip ~/.gbarte/perfiles
