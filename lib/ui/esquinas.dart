// ═══════════════════════════════════════════════════════════════════════════
//  ESQUINAS — rediseño «Metro» de Música JB Nube
// ═══════════════════════════════════════════════════════════════════════════
//
// Javier pidió que TODA la interfaz tenga puntas (esquinas rectas), como los
// mosaicos de Windows Phone. En vez de borrar los redondeos de cada widget, cada
// `BorderRadius.circular(r)` / `Radius.circular(r)` quedó escrito como
// `…circular(kRedondeo ? r : 0)`, y los círculos y "píldoras" (BoxShape.circle,
// CircleBorder, StadiumBorder) como `kRedondeo ? <redondo> : <cuadrado>`.
//
// Así el diseño anterior se conserva íntegro en el código: poner esta llave en
// `true` vuelve a redondear todo. Es `const`, así que se puede usar dentro de
// expresiones `const` y no cuesta nada en tiempo de ejecución.
//
// Excepciones a propósito: el logo (AppLogo, es el ícono de la app) y la intro.
const kRedondeo = false;
