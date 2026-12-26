// Coordenadas reais (OpenStreetMap) projetadas na escala condensada do jogo.
export const SCALE = 0.3;
const LAT0 = -5.09;
const LON0 = -42.782;

export type V2 = { x: number; z: number };
export const geo = (lat: number, lon: number): V2 => ({
  x: (lon - LON0) * 110900 * SCALE,
  z: -(lat - LAT0) * 110570 * SCALE,
});

export const BOUNDS = { minX: -2450, maxX: 2300, minZ: -2350, maxZ: 2350 };

export type Style = "centro" | "leste" | "norte" | "sul" | "sudeste" | "poty" | "timon";

const B = (name: string, style: Style, lat: number, lon: number) => ({ name, style, ...geo(lat, lon) });

export const BAIRROS = [
  // Centro
  B("Centro", "centro", -5.0898, -42.8131),
  B("Frei Serafim", "centro", -5.087, -42.7972),
  B("Cabral", "centro", -5.082, -42.8015),
  B("Marquês", "centro", -5.074, -42.8121),
  // Leste
  B("Jóquei", "leste", -5.0762, -42.7895),
  B("Fátima", "leste", -5.0681, -42.7926),
  B("São Cristóvão", "leste", -5.0781, -42.77),
  B("Noivos", "leste", -5.0844, -42.7853),
  B("Horto", "leste", -5.0661, -42.7774),
  B("Ininga", "leste", -5.0552, -42.7938),
  B("Planalto", "leste", -5.0578, -42.7766),
  B("Morros", "leste", -5.03, -42.7561),
  // Norte
  B("Mocambinho", "norte", -5.0253, -42.8128),
  B("Poty Velho", "poty", -5.0369, -42.8298),
  B("Mafrense", "norte", -5.0427, -42.832),
  B("São Joaquim", "norte", -5.0567, -42.8345),
  B("Matadouro", "norte", -5.066, -42.8324),
  B("Parque Alvorada", "norte", -5.0597, -42.8281),
  B("Santa Maria da Codipi", "norte", -5.022, -42.8336),
  B("Primavera", "norte", -5.0632, -42.813),
  // Sul
  B("Parque Piauí", "sul", -5.1434, -42.7862),
  B("Saci", "sul", -5.1378, -42.8004),
  B("Promorar", "sul", -5.1491, -42.7857),
  B("Angelim", "sul", -5.1575, -42.786),
  B("Lourival Parente", "sul", -5.1333, -42.7875),
  B("Tabuleta", "sul", -5.1227, -42.8037),
  B("Morada Nova", "sul", -5.1248, -42.7885),
  B("Santo Antônio", "sul", -5.1532, -42.7757),
  B("Vermelha", "sul", -5.1053, -42.8088),
  // Sudeste
  B("Dirceu", "sudeste", -5.1045, -42.756),
  B("Itararé", "sudeste", -5.11, -42.762),
  B("Renascença", "sudeste", -5.0995, -42.741),
  B("Novo Horizonte", "sudeste", -5.1121, -42.7492),
  B("Todos os Santos", "sudeste", -5.0892, -42.7223),
  B("Colorado", "sudeste", -5.0959, -42.7346),
  B("Parque Ideal", "sudeste", -5.0998, -42.7483),
  // Timon (MA)
  B("Centro de Timon", "timon", -5.094, -42.8345),
  B("Parque Piauí (Timon)", "timon", -5.0998, -42.8401),
  B("Formosa (Timon)", "timon", -5.109, -42.8406),
];

export function bairroAt(x: number, z: number) {
  let best = BAIRROS[0];
  let d = Infinity;
  for (const b of BAIRROS) {
    const e = (b.x - x) ** 2 + (b.z - z) ** 2;
    if (e < d) {
      d = e;
      best = b;
    }
  }
  return best;
}

export type PoiKind = "home" | "food" | "guns" | "clothes" | "garage" | "fuel" | "property" | "landmark" | "mirante";
export type Poi = { id: string; kind: PoiKind; name: string; x: number; z: number; price?: number; income?: number };
const P = (id: string, kind: PoiKind, name: string, lat: number, lon: number, price?: number, income?: number): Poi => ({
  id, kind, name, price, income, ...geo(lat, lon),
});

export const POIS: Poi[] = [
  P("casa", "home", "Casa da Mãe (Dirceu)", -5.1028, -42.7553),
  P("lanche_dirceu", "food", "Lanchonete da Tia Socorro", -5.0992, -42.756),
  P("lanche_centro", "food", "Restaurante do Mercado Central", -5.0897, -42.8186),
  P("lanche_leste", "food", "Espetinho do Jóquei", -5.0745, -42.7905),
  P("lanche_timon", "food", "Peixaria da Beira (Timon)", -5.0935, -42.8335),
  P("armas_centro", "guns", "Fundos do Troca-Troca", -5.0931, -42.8183),
  P("armas_sul", "guns", "Depósito do Saci", -5.1378, -42.8004),
  P("roupa_centro", "clothes", "Modas Pedro II", -5.0926, -42.8112),
  P("roupa_shop", "clothes", "Loja no Teresina Shopping", -5.0856, -42.7885),
  P("oficina_dirceu", "garage", "Oficina do Deusimar", -5.107, -42.7595),
  P("oficina_norte", "garage", "Oficina Alvorada", -5.059, -42.827),
  P("oficina_sul", "garage", "Oficina Parque Piauí", -5.141, -42.787),
  P("oficina_leste", "garage", "Funilaria São Cristóvão", -5.078, -42.771),
  P("posto_frei", "fuel", "Posto Frei Serafim", -5.0868, -42.7995),
  P("posto_dirceu", "fuel", "Posto do Dirceu", -5.0975, -42.7618),
  P("posto_norte", "fuel", "Posto Mocambinho", -5.03, -42.8135),
  P("posto_sul", "fuel", "Posto Tabuleta", -5.122, -42.803),
  P("posto_timon", "fuel", "Posto Timon", -5.097, -42.837),
  P("ap_joquei", "property", "Apartamento no Jóquei", -5.0772, -42.787, 12000, 250),
  P("box_mercado", "property", "Box no Mercado Central", -5.0905, -42.8178, 3500, 120),
  P("bar_raul", "property", "Bar na Raul Lopes", -5.0772, -42.7955, 25000, 700),
  P("loja_poty", "property", "Ateliê no Poty Velho", -5.0366, -42.831, 8000, 200),
  P("estaiada", "landmark", "Ponte Estaiada", -5.0698, -42.8027),
  P("mirante", "mirante", "Mirante da Ponte Estaiada", -5.0696, -42.802),
  P("metalica", "landmark", "Ponte Metálica", -5.0869, -42.8247),
  P("encontro", "landmark", "Encontro dos Rios", -5.0365, -42.8382),
  P("poty", "landmark", "Polo Cerâmico do Poty Velho", -5.0365, -42.8322),
  P("karnak", "landmark", "Palácio de Karnak", -5.0913, -42.8115),
  P("benedito", "landmark", "Igreja São Benedito", -5.0903, -42.8109),
  P("theatro", "landmark", "Theatro 4 de Setembro", -5.0922, -42.8138),
  P("pedro2", "landmark", "Praça Pedro II", -5.0919, -42.8129),
  P("mercado", "landmark", "Mercado Central", -5.0901, -42.8188),
  P("troca", "landmark", "Troca-Troca", -5.0924, -42.8189),
  P("estacao", "landmark", "Estação Ferroviária", -5.0862, -42.8017),
  P("potycabana", "landmark", "Parque Potycabana", -5.0847, -42.7921),
  P("cidadania", "landmark", "Parque da Cidadania", -5.0834, -42.8042),
  P("lagoas", "landmark", "Parque Lagoas do Norte", -5.0643, -42.8344),
  P("zoo", "landmark", "Parque Zoobotânico", -5.0399, -42.7759),
  P("albertao", "landmark", "Estádio Albertão", -5.1161, -42.7929),
  P("tshopping", "landmark", "Teresina Shopping", -5.0848, -42.7897),
  P("riverside", "landmark", "Riverside Shopping", -5.0786, -42.795),
  P("ufpi", "landmark", "UFPI - Campus Petrônio Portella", -5.0476, -42.78),
  P("aero", "landmark", "Aeroporto Petrônio Portella", -5.0598, -42.8232),
];
export const poi = (id: string) => POIS.find((p) => p.id === id)!;
