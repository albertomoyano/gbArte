#!/usr/bin/env python3
# ============================================================================
# Archivo   : generar_gris.py
# Propósito : ARMA UN PERFIL ICC DE GRIS (UNA TINTA) A PARTIR DEL CANAL NEGRO
#             DE UN PERFIL CMYK: MIDE CON lcms (Pillow ImageCms) EL Y QUE DA
#             CADA K SOLO SOBRE EL PAPEL Y LO ESCRIBE COMO kTRC. NO COPIA
#             NINGÚN PERFIL DE GRIS: LA CURVA SALE DE LA CONDICIÓN DE IMPRESIÓN.
# Uso       : generar_gris.py <perfil CMYK> <salida.icc> "<descripción>"
# ============================================================================
import sys, struct, time
from PIL import Image, ImageCms

def s15(v):  # s15Fixed16Number
    return struct.pack('>i', round(v * 65536))

def etiqueta_desc(texto):
    a = texto.encode('ascii', 'replace') + b'\0'
    cuerpo = b'desc' + b'\0'*4 + struct.pack('>I', len(a)) + a + b'\0'*4 + b'\0'*4 + b'\0'*2 + b'\0' + b'\0'*67
    return cuerpo

def etiqueta_text(texto):
    return b'text' + b'\0'*4 + texto.encode('ascii', 'replace') + b'\0'

def etiqueta_xyz(x, y, z):
    return b'XYZ ' + b'\0'*4 + s15(x) + s15(y) + s15(z)

def etiqueta_curv(valores):
    return b'curv' + b'\0'*4 + struct.pack('>I', len(valores)) + b''.join(struct.pack('>H', round(v*65535)) for v in valores)

def rellenar(b):
    return b + b'\0' * ((4 - len(b) % 4) % 4)

def main():
    origen, salida, descripcion = sys.argv[1], sys.argv[2], sys.argv[3]

    # --- 1. Y DE CADA K SOLO, EN COLORIMÉTRICO ABSOLUTO (PAPEL INCLUIDO) ---
    lab = ImageCms.createProfile('LAB', 5000)
    cmyk = ImageCms.getOpenProfile(origen)
    t = ImageCms.buildTransform(cmyk, lab, 'CMYK', 'LAB', renderingIntent=ImageCms.Intent.ABSOLUTE_COLORIMETRIC)
    def y_de_l(L):
        return ((L + 16) / 116) ** 3 if L > 8 else L / 903.3
    ys = []
    for i in range(256):
        # i ES EL NIVEL DE GRIS DEL ARCHIVO: 255 = BLANCO (K 0), 0 = NEGRO (K 100)
        im = Image.new('CMYK', (1, 1), (0, 0, 0, 255 - i))
        L = t.apply(im).getpixel((0, 0))[0] * 100 / 255
        ys.append(y_de_l(L))

    # --- 2. RELATIVO AL PAPEL: EL BLANCO DEL ARCHIVO ES EL PAPEL (Y = 1) ---
    papel = ys[255]
    curva = [min(1.0, y / papel) for y in ys]
    # MONÓTONA (lcms LA INVIERTE PARA IR DE PCS A GRIS)
    for i in range(1, 256):
        curva[i] = max(curva[i], curva[i-1])

    # --- 3. ETIQUETAS ---
    etiquetas = [
        (b'desc', etiqueta_desc(descripcion)),
        (b'cprt', etiqueta_text('Generado por gbArte a partir del canal negro del perfil de impresion. Sin restricciones.')),
        (b'wtpt', etiqueta_xyz(0.9642, 1.0, 0.8249)),
        (b'bkpt', etiqueta_xyz(0.9642 * curva[0], curva[0], 0.8249 * curva[0])),
        (b'kTRC', etiqueta_curv(curva)),
    ]
    tabla = struct.pack('>I', len(etiquetas))
    datos = b''
    desplazamiento = 128 + 4 + 12 * len(etiquetas)
    for firma, cuerpo in etiquetas:
        tabla += firma + struct.pack('>II', desplazamiento + len(datos), len(cuerpo))
        datos += rellenar(cuerpo)
    cuerpo_total = tabla + datos
    tam = 128 + len(cuerpo_total)

    # --- 4. ENCABEZADO ICC v2.1, CLASE prtr, GRAY, PCS XYZ ---
    f = time.gmtime(0)
    enc = struct.pack('>I', tam) + b'\0'*4 + struct.pack('>I', 0x02100000) + b'prtr' + b'GRAY' + b'XYZ '
    enc += struct.pack('>6H', 2026, 12, 6, 0, 0, 0)   # FECHA FIJA: EL ARCHIVO SALE IGUAL CADA VEZ
    enc += b'acsp' + b'\0'*4 + b'\0'*4 + b'\0'*4 + b'\0'*4 + b'\0'*8 + struct.pack('>I', 0)
    enc += s15(0.9642) + s15(1.0) + s15(0.8249) + b'\0'*4
    enc += b'\0' * (128 - len(enc))
    open(salida, 'wb').write(enc + cuerpo_total)

if __name__ == '__main__':
    main()
