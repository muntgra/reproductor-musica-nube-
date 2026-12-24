<div align="center">

<img src="docs/banner.png" width="100%" alt="Música JB Nube: tu PC es tu nube de música y el celular la escucha desde ahí">

<br><br>

[![Descargar para la PC](https://img.shields.io/badge/Descargar_para_la_PC-Windows-2563EB?style=for-the-badge&logo=windows11&logoColor=white)](https://github.com/muntgra/reproductor-musica-nube-/releases/latest/download/MusicaNube-PC-Instalador.exe)
&nbsp;
[![Descargar para el celular](https://img.shields.io/badge/Descargar_para_el_celular-Android-1C1C1E?style=for-the-badge&logo=android&logoColor=white)](https://github.com/muntgra/reproductor-musica-nube-/releases/latest/download/MusicaNube-Celular.apk)

<sub>Los botones bajan siempre la <b>última versión</b>. Se instala al lado de Música JB: son dos apps distintas y no se pisan.</sub>

<br>

![Versión](https://img.shields.io/github/v/release/muntgra/reproductor-musica-nube-?label=versi%C3%B3n&color=2563EB&style=flat-square)
![Windows y Android](https://img.shields.io/badge/Windows_·_Android-gray?style=flat-square)
![Sin anuncios](https://img.shields.io/badge/sin_anuncios_ni_cuentas-gray?style=flat-square)

</div>

<br>

## ☁️ ¿Qué es?

**Música JB Nube** es el reproductor **Música JB** de siempre (el mismo inicio, carátulas, letras, listas,
ecualizador, temporizador, widgets…) con una idea nueva: **tu PC es tu propia nube de música.**

> **Las canciones se quedan en la PC. El celular las escucha desde ahí, por el Wi-Fi de tu casa.**

Es como una nube de las de internet, pero **en tu casa y sin cuentas**: no hay que copiar carpetas al celular ni
llenarle la memoria, y nada sale de tu Wi-Fi. Agregás un disco a la carpeta de música de la PC y, en un rato,
aparece solo en el celular, con su carátula y su letra.

<img src="docs/como-funciona.png" width="100%" alt="La PC comparte la música por el Wi-Fi de la casa y el celular la escucha canción a canción">

<br>

## ✨ Lo que hace

<table>
<tr>
<td width="50%" valign="top">

### 💻 En la PC
- Lee tu **carpeta de música**, como Música JB.
- La **comparte** con tus celulares, solo dentro de tu casa.
- Al cerrar la ventana con la **X** queda **en la bandeja** (junto al reloj) y sigue compartiendo.
  Para cerrarla del todo: clic derecho en el iconito → **Salir**.
- **Se abre sola** al prender la PC (escondida en la bandeja).
- **No deja que la PC se suspenda** mientras comparte.
- Muestra qué celulares están conectados y permite **desconectarlos**.

</td>
<td width="50%" valign="top">

### 📱 En el celular
- Ves **toda tu biblioteca** de la PC: canciones, álbumes, artistas, carátulas y letras.
- Cada canción suena **directo desde la PC**, sin descargarse.
- **No ocupa lugar**: solo se guardan las carátulas, chiquitas.
- Lo que agregás a la PC **aparece solo** (al abrir la app y cada 10 minutos).
- Podés **volver a tu música del celular** con un interruptor, cuando quieras.

</td>
</tr>
</table>

<br>

## 🎨 El diseño

Música JB Nube tiene **el mismo diseño y la misma estructura que [Música JB](https://github.com/muntgra/reproductor-musica)**
(dic 2026: se sacó el rediseño estilo Windows Phone / Apple Music para que las dos apps se usen igual):

- Las mismas pantallas, menús, reproductor, barrita del celular, atajos de teclado y ajustes que Música JB.
- **El color sigue a la música**: el azul del logo es el color de base y, con cada canción, la app toma el color de
  su carátula (se puede apagar en Ajustes).
- **Solo tema claro**: no hay Automático ni Oscuro.
- Lo único propio: el **logo blanco con la nube** (para no confundirla con Música JB en el celular) y todo lo de **compartir la música de la PC** (Ajustes → Compartir con el
  celular).
- Las imágenes de esta página muestran ese diseño, con **canciones y artistas inventados**. Se regeneran con
  `python docs/imagenes.py`.

<br>

## 🔌 Cómo se conectan (una sola vez)

<img src="docs/conectar.png" width="100%" alt="Paso 1: en la PC tocar Conectar un celular. Paso 2: aparece un QR. Paso 3: escanearlo con el celular">

| | Dónde | Qué hacer |
|:-:|---|---|
| **1** | 💻 PC | Instalá y abrí la app. En **Ajustes → Compartir con el celular**, encendé **«Compartir mi música con el celular»**. Si Windows pregunta por el firewall, tocá **«Permitir acceso»**. |
| **2** | 💻 PC | Tocá **«Conectar un celular»**: aparece un **QR** y, debajo, un **código de 6 números**. |
| **3** | 📱 Celular | Instalá y abrí la app. Tocá **«Escanear el QR de la PC»** y apuntá a la pantalla. **Listo: quedan conectados para siempre.** |

<details>
<summary><b>¿Y si la cámara no lee el QR?</b></summary>
<br>

En el celular tocá **«Buscar mi PC»**: aparece la PC en la lista, la elegís y escribís el **código de 6 números**
que se ve en la PC. Es lo mismo que el QR, a mano.

</details>

<details>
<summary><b>¿Y si el celular no encuentra la PC?</b></summary>
<br>

1. Fijate que los dos estén en el **mismo Wi-Fi** (no en «datos» ni en la red de invitados del router).
2. En la PC, tocá **«Firewall de Windows»** dentro de Ajustes → Compartir con el celular y dejá tildada
   **Musica JB Nube** en **«Privada»**.
3. Probá de nuevo con el QR.

</details>

<br>

<img src="docs/si-se-apaga.png" width="100%" alt="Si la PC se apaga, el celular pausa, espera y sigue solo cuando la PC vuelve">

<br>

## 🛡️ Seguridad

| | |
|---|---|
| 🏠 **Solo en tu casa** | La PC rechaza cualquier pedido que no venga de la red de tu casa. Nada pasa por internet. |
| 🔑 **Solo tus celulares** | Para conectar uno hace falta el QR o el código: vale **5 minutos**, sirve **una vez** y se anula con **5 intentos errados**. Cada celular recibe **su propia clave**, distinta de la de los demás. |
| 🎵 **Solo tu música** | La PC entrega únicamente las canciones, carátulas y letras de tu biblioteca. Nunca otro archivo de la PC. |
| ✂️ **Vos decidís** | Desde la PC ves los celulares conectados y podés **desconectar** cualquiera. |
| 🚫 **Sin rastreo** | Sin anuncios, sin cuentas y sin hablar con ningún servidor de afuera. |

<br>

## ❓ Preguntas frecuentes

<details>
<summary><b>¿Qué pasa si la PC se apaga o se suspende?</b></summary>
<br>

El celular no puede escuchar mientras la PC esté apagada, pero **no pasa nada malo**:

- La música se **pausa** en la canción donde estaba (no salta de tema en tema).
- Arriba aparece un aviso: **«La PC no responde»**, con un botón **Reintentar**.
- El celular busca la PC solo cada 15 segundos. **Cuando vuelve, la canción sigue donde se cortó.**
- La biblioteca se sigue viendo en el celular aunque la PC esté apagada.

Para que no pase: en la PC vienen encendidas **«Que la PC no se suspenda»** y **«Abrir con Windows»**
(al reiniciar, la app se abre sola en la bandeja y vuelve a compartir).

</details>

<details>
<summary><b>Cerré la ventana en la PC, ¿se cortó la música del celular?</b></summary>
<br>

No. La **X** solo esconde la ventana: la app sigue en la **bandeja** (al lado del reloj, a veces dentro de la
flechita **^**) y el celular sigue escuchando. Para cerrarla del todo: **clic derecho en el iconito → Salir**.

</details>

<details>
<summary><b>¿Si cambia la dirección de la PC en el Wi-Fi, hay que conectar todo de nuevo?</b></summary>
<br>

No. El celular recuerda todas las direcciones de la PC y, si ninguna responde, la vuelve a buscar sola en la red de
la casa.

</details>

<details>
<summary><b>¿Gasta mucho Wi-Fi o batería?</b></summary>
<br>

No. La lista de canciones viaja comprimida y solo cuando cambió algo; las carátulas se bajan una vez y quedan
guardadas. Cada canción se escucha como una radio de tu casa, con un colchón para que no se corte.

</details>

<details>
<summary><b>¿Puedo escucharla con datos, fuera de casa?</b></summary>
<br>

Por ahora funciona con el **Wi-Fi de la casa**. La app ya está preparada para sumar más adelante una forma de
escucharla desde afuera.

</details>

<details>
<summary><b>¿Puedo seguir usando la música que tengo en el celular?</b></summary>
<br>

Sí. En **Ajustes → Música de la PC**, apagá **«Escuchar la música de la PC»** y vuelve tu música propia, intacta.

</details>

<details>
<summary><b>¿Cómo instalo la app del celular?</b></summary>
<br>

Bajá **MusicaNube-Celular.apk** desde el celular (o pasalo por Google Drive), abrilo y tocá **Instalar**. Si Android
pregunta, permití instalar apps de ese origen.

</details>

<br>

<div align="center">
<img src="assets/logo/logo.svg" width="48" alt="">
<br>
<sub>Música JB Nube · hermana de <b>Música JB</b> · de Javier Boccanera</sub>
</div>
