#!/usr/bin/env python3
# ============================================================================
# Archivo   : perfil_rgb_prueba.py
# Propósito : PARA EL ARNÉS. ESCRIBE UN PERFIL RGB DE MATRIZ QUE NO ES sRGB
#             (PRIMARIOS DE GAMA ANCHA, GAMMA 2,2), PARA PROBAR UN ORIGINAL RGB
#             CON OTRO PERFIL SIN USAR PERFILES DE TERCEROS.
# Uso       : python3 -I perfil_rgb_prueba.py <salida.icc>
# ============================================================================
import sys, struct

def s15(v):
    return struct.pack('>i', round(v * 65536))

def xyz(x, y, z):
    return b'XYZ ' + b'\0' * 4 + s15(x) + s15(y) + s15(z)

def curva_gamma(g):
    # curv CON UNA ENTRADA: GAMMA EN u8Fixed8
    return b'curv' + b'\0' * 4 + struct.pack('>I', 1) + struct.pack('>H', round(g * 256)) + b'\0' * 2

def desc(texto):
    a = texto.encode('ascii') + b'\0'
    return b'desc' + b'\0' * 4 + struct.pack('>I', len(a)) + a + b'\0' * 4 + b'\0' * 4 + b'\0' * 2 + b'\0' + b'\0' * 67

def text(texto):
    return b'text' + b'\0' * 4 + texto.encode('ascii') + b'\0'

def rellenar(b):
    return b + b'\0' * ((4 - len(b) % 4) % 4)

# PRIMARIOS DE GAMA ANCHA ADAPTADOS A D50 (COLUMNAS DE LA MATRIZ RGB -> XYZ)
etiquetas = [
    (b'desc', desc('Prueba RGB gama ancha (gbArte)')),
    (b'cprt', text('Perfil de prueba del arnes de gbArte. Sin restricciones.')),
    (b'wtpt', xyz(0.9642, 1.0, 0.8249)),
    (b'rXYZ', xyz(0.6097, 0.3111, 0.0195)),
    (b'gXYZ', xyz(0.2053, 0.6257, 0.0609)),
    (b'bXYZ', xyz(0.1492, 0.0632, 0.7446)),
    (b'rTRC', curva_gamma(2.2)),
    (b'gTRC', curva_gamma(2.2)),
    (b'bTRC', curva_gamma(2.2)),
]
tabla = struct.pack('>I', len(etiquetas))
datos = b''
base = 128 + 4 + 12 * len(etiquetas)
for firma, cuerpo in etiquetas:
    tabla += firma + struct.pack('>II', base + len(datos), len(cuerpo))
    datos += rellenar(cuerpo)
cuerpo = tabla + datos
enc = struct.pack('>I', 128 + len(cuerpo)) + b'\0' * 4 + struct.pack('>I', 0x02100000) + b'mntr' + b'RGB ' + b'XYZ '
enc += struct.pack('>6H', 2026, 12, 6, 0, 0, 0) + b'acsp' + b'\0' * 24 + struct.pack('>I', 0)
enc += s15(0.9642) + s15(1.0) + s15(0.8249) + b'\0' * 4
enc += b'\0' * (128 - len(enc))
open(sys.argv[1], 'wb').write(enc + cuerpo)
