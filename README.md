<p align="center">
  <img src="docs/icon.png" width="160" alt="Icono de Cafeína">
</p>

<h1 align="center">Cafeína</h1>

<p align="center">
  Mantén tu Mac despierto con un interruptor.<br>
  Sin tocar tus ajustes de energía: los pone en pausa y los devuelve tal cual.
</p>

<p align="center">
  <a href="../../releases/latest"><b>⬇︎ Descargar la última versión</b></a>
</p>

---

## Qué hace

Mientras Cafeína está **activa**, tu Mac:

- no entra en reposo,
- no apaga la pantalla,
- no lanza el salvapantallas ni se bloquea por inactividad,
- no pone los discos en reposo.

Cuando la **desactivas**, vuelven a mandar tus propios ajustes de macOS. Cafeína no cambia ninguna configuración del sistema: usa la herramienta oficial de Apple (`caffeinate`) mientras está activa y la detiene al apagarla. Si cierras la app, también queda inactiva.

<p align="center">
  <img src="docs/panel.png" width="420" alt="Panel de Cafeína">
</p>

- **Interruptor**: activa o desactiva Cafeína.
- **Punto verde en el icono del Dock** mientras está activa. Inactiva, el icono sale solo, sin punto.
- **Lista de ajustes**: muestra en vivo el valor real de cada ajuste de tu Mac. Al hacer clic en uno, se abre directamente su sitio en Ajustes del Sistema para cambiarlo.

## Requisitos

- macOS 13 Ventura o posterior.
- Mac con Apple silicon o Intel.

## Instalación

1. Descarga `Cafeina-<versión>.dmg` desde [Releases](../../releases/latest).
2. Ábrelo con doble clic.
3. Arrastra **Cafeína** a la carpeta **Aplicaciones**.
4. Ábrela. La primera vez, macOS te avisará de que no puede verificar la app (ver abajo).
5. Opcional: deja su icono en el Dock (clic derecho en el icono › Opciones › Mantener en el Dock).

### Primera apertura: aviso de macOS

Cafeína todavía no está firmada con un certificado de desarrollador de Apple, así que macOS la bloquea la primera vez. Para abrirla:

1. Intenta abrir Cafeína y cierra el aviso.
2. Ve a **Ajustes del Sistema › Privacidad y seguridad**.
3. Baja hasta el mensaje sobre «Cafeína» y pulsa **Abrir igualmente**.
4. Confirma con tu contraseña. A partir de ahí se abre con normalidad.

### Actualizaciones

Cafeína busca una versión nueva al abrirse y una vez al día. Si la hay, te la enseña y, si aceptas, se sustituye y se vuelve a abrir; al volver queda inactiva. También a mano, con **Buscar actualizaciones…** en el menú **Cafeína**, que dice además qué versión tienes y donde se desactiva la búsqueda automática. De esto se encarga [Sparkle](https://sparkle-project.org) (licencia MIT), que comprueba la firma de cada versión.

## Uso

- **Clic en el icono del Dock**: abre el panel. El clic no activa ni desactiva nada.
- **Interruptor del panel**: activa o desactiva Cafeína.
- **Clic en una fila**: abre ese ajuste en Ajustes del Sistema. El panel queda delante para tenerlos uno al lado del otro.
- **Clic derecho en el icono del Dock**: estado actual y opción de activar o desactivar.

## Desinstalar

Cierra Cafeína y arrastra `Aplicaciones/Cafeína.app` a la Papelera. No deja nada más en tu Mac.

## Novedades

Consulta el [registro de cambios](CHANGELOG.md).

## Licencia

© 2026 Jordi Pàmies. Todos los derechos reservados. Ver [LICENSE](LICENSE).

---

<details>
<summary><b>Para desarrolladores</b></summary>

Swift sin Xcode (AppKit + SwiftUI) y Sparkle 2.11.0 (licencia MIT), que `scripts/sparkle.sh` descarga la primera vez. Solo hacen falta las Command Line Tools de Xcode.

```
src/main.swift      App, punto del Dock y panel
src/icon.svg        Dibujo del icono; src/AppIcon.icns es el que lleva la app
src/Info.plist      Versión y metadatos
scripts/build.sh    Compila e instala en /Applications (desarrollo)
scripts/release.sh  Compila la versión universal y crea la imagen de disco y appcast.xml en dist/
```

`scripts/build.sh` firma con el certificado que indiques en `CODESIGN_IDENTITY`; sin él, firma ad hoc. Con `--no-install` solo compila, y `Cafeina --snapshot salida.png [--active]` saca una captura del panel con datos inventados.

Publicar una versión:

1. Sube la versión en `src/Info.plist` (`CFBundleShortVersionString` y `CFBundleVersion`, iguales) y anótala en `CHANGELOG.md`.
2. `scripts/release.sh`
3. `gh release create v<versión> dist/Cafeina-<versión>.dmg dist/Cafeina-<versión>.dmg.sha256 dist/appcast.xml --title "Cafeína <versión>" --notes-file <notas>`

</details>
