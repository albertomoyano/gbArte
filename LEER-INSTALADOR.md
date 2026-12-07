# Instalar gbArte

gbArte funciona en **Linux Mint 22 con Cinnamon**, en computadoras de 64 bits.

## 1. La línea para pegar

Abra una terminal (Ctrl+Alt+T), pegue esta línea y pulse Enter:

```
curl -fsSLo instalador.sh https://github.com/albertomoyano/gbArte/releases/latest/download/instalador.sh && bash instalador.sh
```

No use `sudo`: el instalador pide la contraseña una sola vez, en una ventana.

## 2. Qué hace

1. **Controla** el sistema, que gbArte esté cerrado y que respondan los sitios
   de descarga. No cambia nada todavía.
2. **Baja** dos archivos a `~/gbarte-instalacion/` y verifica la huella de cada uno:
   - el paquete de gbArte, de GitHub;
   - el paquete de perfiles de color de la ECI (European Color Initiative),
     de eci.org.
3. **Con su contraseña:**
   - agrega el repositorio de Gambas, si no está (si ya instaló gbpublisher,
     es el mismo y queda igual);
   - instala gbArte con lo que necesita del sistema: Gambas, ImageMagick,
     Ghostscript, Pillow y la tipografía IBM Plex;
   - arma los perfiles de color en `/usr/share/gbarte/perfiles`.
4. **Controla** que todo haya quedado en su lugar.

Si gbArte ya está instalado, el mismo instalador lo actualiza a la versión
nueva, o lo verifica y repara si es la misma versión.

## 3. Por qué los perfiles se bajan aparte

Los perfiles CMYK de imprenta (FOGRA) los publica la ECI. Dos de ellos no
traen permiso para redistribuirlos, así que gbArte no los incluye: el
instalador los baja de eci.org en cada computadora. Si la ECI cambiara ese
archivo, el instalador lo detecta por la huella y se detiene sin instalar nada.

## 4. Sitios que tienen que responder

En una red institucional, pase esta lista al área de sistemas:

- github.com
- release-assets.githubusercontent.com
- download.opensuse.org
- eci.org

## 5. Desinstalar

```
bash instalador.sh --desinstalar
```

Quita el programa y los perfiles de color. Quedan el repositorio de Gambas (lo
puede usar gbpublisher) y la carpeta `~/.gbarte`, que puede borrar a mano.

## 6. Si algo falla

El instalador muestra qué falló y dónde quedó el registro. Volver a
ejecutarlo retoma desde donde quedó. Si el problema sigue, repórtelo en
https://github.com/albertomoyano/gbArte/issues y adjunte el registro.
