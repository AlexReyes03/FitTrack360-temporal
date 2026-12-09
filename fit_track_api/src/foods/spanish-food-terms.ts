/**
 * Traducción mínima de búsquedas en español al inglés de USDA FoodData Central.
 *
 * USDA solo tiene descripciones en inglés: «pollo» devuelve marinadas y
 * sazonadores de marca, «huevo» solo huevos rancheros y «manzana» refrescos.
 * Si TODAS las palabras significativas del término están en este glosario, se
 * busca la traducción («pechuga de pollo» → «breast chicken»). Si alguna no
 * está («tinga de pollo»), se busca el texto original para no perder platillos
 * o marcas que USDA sí registra en español.
 */

/** Palabras de enlace que no cuentan para decidir si se traduce. */
const STOPWORDS = new Set([
  'de',
  'del',
  'con',
  'y',
  'en',
  'a',
  'al',
  'el',
  'la',
  'los',
  'las',
  'un',
  'una',
]);

/** Claves sin acentos ni diéresis (ver [normalizeWord]). */
const GLOSSARY: Readonly<Record<string, string>> = {
  // Proteínas
  pollo: 'chicken',
  pechuga: 'breast',
  muslo: 'thigh',
  pierna: 'drumstick',
  res: 'beef',
  carne: 'beef',
  bistec: 'beef steak',
  cerdo: 'pork',
  puerco: 'pork',
  jamon: 'ham',
  tocino: 'bacon',
  chorizo: 'chorizo',
  salchicha: 'sausage',
  pavo: 'turkey',
  pescado: 'fish',
  atun: 'tuna',
  salmon: 'salmon',
  tilapia: 'tilapia',
  camaron: 'shrimp',
  camarones: 'shrimp',
  huevo: 'egg',
  huevos: 'egg',
  clara: 'egg white',
  claras: 'egg white',
  yema: 'egg yolk',
  // Lácteos
  leche: 'milk',
  queso: 'cheese',
  yogur: 'yogurt',
  yogurt: 'yogurt',
  mantequilla: 'butter',
  crema: 'cream',
  // Cereales y harinas
  arroz: 'rice',
  avena: 'oats',
  pan: 'bread',
  tortilla: 'tortilla',
  tortillas: 'tortilla',
  maiz: 'corn',
  elote: 'corn',
  trigo: 'wheat',
  pasta: 'pasta',
  espagueti: 'spaghetti',
  cereal: 'cereal',
  granola: 'granola',
  harina: 'flour',
  integral: 'whole wheat',
  // Leguminosas y semillas
  frijol: 'beans',
  frijoles: 'beans',
  lenteja: 'lentils',
  lentejas: 'lentils',
  garbanzo: 'chickpeas',
  garbanzos: 'chickpeas',
  cacahuate: 'peanuts',
  cacahuates: 'peanuts',
  mani: 'peanuts',
  almendra: 'almonds',
  almendras: 'almonds',
  nuez: 'walnuts',
  nueces: 'walnuts',
  chia: 'chia seeds',
  // Frutas
  manzana: 'apple',
  platano: 'banana',
  banana: 'banana',
  naranja: 'orange',
  mandarina: 'tangerine',
  limon: 'lime',
  fresa: 'strawberries',
  fresas: 'strawberries',
  uva: 'grapes',
  uvas: 'grapes',
  sandia: 'watermelon',
  melon: 'melon',
  pina: 'pineapple',
  papaya: 'papaya',
  mango: 'mango',
  pera: 'pear',
  durazno: 'peach',
  guayaba: 'guava',
  kiwi: 'kiwi',
  aguacate: 'avocado',
  // Verduras
  papa: 'potato',
  papas: 'potato',
  camote: 'sweet potato',
  zanahoria: 'carrot',
  jitomate: 'tomato',
  tomate: 'tomato',
  cebolla: 'onion',
  ajo: 'garlic',
  lechuga: 'lettuce',
  espinaca: 'spinach',
  espinacas: 'spinach',
  brocoli: 'broccoli',
  calabaza: 'squash',
  calabacita: 'zucchini',
  pepino: 'cucumber',
  chile: 'chili pepper',
  pimiento: 'bell pepper',
  nopal: 'nopales',
  nopales: 'nopales',
  champinon: 'mushrooms',
  champinones: 'mushrooms',
  ensalada: 'salad',
  // Otros
  aceite: 'oil',
  oliva: 'olive',
  azucar: 'sugar',
  miel: 'honey',
  cafe: 'coffee',
  te: 'tea',
  jugo: 'juice',
  agua: 'water',
  chocolate: 'chocolate',
  galleta: 'cookie',
  galletas: 'cookies',
  sopa: 'soup',
  // Preparación
  cocido: 'cooked',
  cocida: 'cooked',
  hervido: 'boiled',
  hervida: 'boiled',
  frito: 'fried',
  frita: 'fried',
  asado: 'roasted',
  asada: 'roasted',
  crudo: 'raw',
  cruda: 'raw',
  entero: 'whole',
  entera: 'whole',
  descremada: 'skim',
  deslactosada: 'lactose free',
  blanco: 'white',
  blanca: 'white',
  negro: 'black',
  negros: 'black',
  verde: 'green',
  rojo: 'red',
};

function normalizeWord(word: string): string {
  return word.toLowerCase().normalize('NFD').replace(/[̀-ͯ]/g, '');
}

/**
 * Devuelve el término que se manda a USDA: la traducción al inglés si todas
 * las palabras significativas están en el glosario; si no, [query] tal cual.
 */
export function toUsdaQuery(query: string): string {
  const trimmed = query.trim();
  const words = trimmed
    .split(/[\s,]+/)
    .map(normalizeWord)
    .filter((word) => word && !STOPWORDS.has(word));
  if (words.length === 0) return trimmed;

  const translated: string[] = [];
  for (const word of words) {
    const english = GLOSSARY[word];
    if (!english) return trimmed;
    translated.push(english);
  }
  return [...new Set(translated)].join(' ');
}
