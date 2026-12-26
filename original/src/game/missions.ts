import { geo, poi, type V2 } from "./geo";
import type { VType } from "./models";

export type Line = [who: string, text: string];
export type Step =
  | { t: "say"; lines: Line[] }
  | { t: "go"; at: () => V2; text: string; need?: "moto" | "car"; foot?: boolean; time?: number; r?: number }
  | { t: "fight"; at: () => V2; n: number; armed?: boolean; text: string }
  | { t: "steal"; at: () => V2; car: VType; text: string }
  | { t: "bring"; to: () => V2; text: string }
  | { t: "escape"; stars: number; text: string }
  | { t: "choice"; who: string; text: string; options: [label: string, value: "lia" | "valdir"][] };

export type Mission = { title: string; giver: string; at: () => V2; reward: number; rep: number; steps: Step[] | ((choice: string) => Step[]) };

const at = (id: string) => () => poi(id);
const g = (lat: number, lon: number) => () => geo(lat, lon);

export const STORY: Mission[] = [
  {
    title: "1. De volta pra casa",
    giver: "Mãe (Dona Lourdes)",
    at: at("casa"),
    reward: 80,
    rep: 2,
    steps: [
      { t: "say", lines: [
        ["Dona Lourdes", "Davi, meu filho! Seis anos em São Paulo e tu volta só com uma mochila?"],
        ["Davi", "A firma fechou, mãe. Voltei sem um tostão, mas voltei."],
        ["Dona Lourdes", "Então vai falar com a Socorro na lanchonete. Ela disse que tem serviço. E come alguma coisa, tu tá só o osso."],
      ] },
      { t: "go", at: at("lanche_dirceu"), text: "Vá até a Lanchonete da Tia Socorro, no Dirceu" },
      { t: "say", lines: [
        ["Tia Socorro", "Olha quem apareceu! Senta que tem Maria Isabel no fogo."],
        ["Tia Socorro", "Serviço eu tenho: o Cição precisa de gente pra rodar de mototáxi. Ele tá esperando ali na oficina do Deusimar."],
        ["Davi", "Moto eu sei pilotar. Bora."],
      ] },
      { t: "go", at: at("oficina_dirceu"), text: "Encontre o Cição na Oficina do Deusimar" },
      { t: "say", lines: [["Cição", "Fala, Davi! Pega aquela moto ali. Mas devagar na curva, que o asfalto aqui não perdoa."]] },
    ],
  },
  {
    title: "2. Corrida pro Centro",
    giver: "Cição",
    at: at("oficina_dirceu"),
    reward: 180,
    rep: 3,
    steps: [
      { t: "say", lines: [["Cição", "Tem passageira na feira do Dirceu com pressa pra chegar na Frei Serafim. Vai de moto."]] },
      { t: "go", at: g(-5.1103, -42.7612), need: "moto", text: "Pegue a passageira na feira do Dirceu (de moto)" },
      { t: "say", lines: [["Lia", "Moço, é pra Avenida Frei Serafim. Sou jornalista e tô atrasada pra uma entrevista que vai dar o que falar."]] },
      { t: "go", at: g(-5.0883, -42.8035), need: "moto", time: 200, text: "Leve a Lia até a Av. Frei Serafim" },
      { t: "say", lines: [
        ["Lia", "Chegamos! Meu nome é Lia Carvalho. Tô investigando um empresário, Valdir Brandão."],
        ["Lia", "Metade das obras dessa cidade passa pela mão dele... e some. Guarda meu nome."],
      ] },
    ],
  },
  {
    title: "3. Taxa no Mercado",
    giver: "Tia Socorro",
    at: at("lanche_dirceu"),
    reward: 350,
    rep: 6,
    steps: [
      { t: "say", lines: [["Tia Socorro", "Minha comadre tem um box no Mercado Central. Uns cabras dos Carcarás tão cobrando 'taxa'. Vai lá resolver."]] },
      { t: "go", at: at("mercado"), text: "Vá ao Mercado Central, no Centro" },
      { t: "say", lines: [["Cobrador", "Quem é tu? Aqui quem manda é o Nonato Carcará. Vai levar também!"]] },
      { t: "fight", at: g(-5.0906, -42.8184), n: 3, text: "Enfrente os cobradores dos Carcarás" },
      { t: "say", lines: [["Davi", "Avisa pro teu patrão que no mercado ninguém paga mais nada."]] },
    ],
  },
  {
    title: "4. Barro e brasa",
    giver: "Dona Raimunda",
    at: at("poty"),
    reward: 600,
    rep: 8,
    steps: [
      { t: "say", lines: [
        ["Dona Raimunda", "Meu filho, há quarenta anos eu tiro peça desse barro. Agora querem o terreno das oficinas."],
        ["Dona Raimunda", "Disseram que se a gente não sair, quebram os fornos tudim. Eles vêm hoje."],
      ] },
      { t: "fight", at: g(-5.0372, -42.8318), n: 4, armed: true, text: "Defenda o Polo Cerâmico do Poty Velho" },
      { t: "go", at: at("encontro"), text: "Siga o capanga até o Encontro dos Rios" },
      { t: "say", lines: [
        ["Capanga", "Calma, calma! Quem paga a gente é o Brandão! Os papéis tão num caminhão lá em Timon!"],
        ["Davi", "Some daqui antes que o Cabeça de Cuia te leve."],
      ] },
    ],
  },
  {
    title: "5. Do outro lado do rio",
    giver: "Cição",
    at: at("oficina_dirceu"),
    reward: 900,
    rep: 8,
    steps: [
      { t: "say", lines: [["Cição", "O caminhão tá em Timon. Atravessa o Parnaíba, pega ele e traz pro depósito lá na Tabuleta."]] },
      { t: "steal", at: g(-5.0958, -42.8362), car: "caminhao", text: "Pegue o caminhão de Brandão em Timon" },
      { t: "bring", to: g(-5.1222, -42.8035), text: "Traga o caminhão até a Tabuleta (use as pontes)" },
      { t: "say", lines: [["Cição", "Égua, Davi... isso aqui não é carga. É pasta de contrato falso com obra que nunca saiu do chão."]] },
    ],
  },
  {
    title: "6. Vista de cima",
    giver: "Lia",
    at: g(-5.0883, -42.8035),
    reward: 1200,
    rep: 10,
    steps: [
      { t: "say", lines: [["Lia", "O Brandão vai receber o Carcará num terreno da Raul Lopes. Do mirante da Estaiada dá pra fotografar tudo."]] },
      { t: "go", at: at("mirante"), r: 5, foot: true, text: "Suba ao mirante da Ponte Estaiada (botão AÇÃO no pé do mastro)" },
      { t: "say", lines: [
        ["Davi", "Peguei. Brandão, Carcará e a mala de dinheiro, tudo na mesma foto."],
        ["Lia", "Davi, sai daí! Tem viatura comprada por ele indo pro mirante!"],
      ] },
      { t: "escape", stars: 3, text: "Desça e despiste a polícia" },
      { t: "go", at: at("ap_joquei"), text: "Esconda-se no Jóquei" },
    ],
  },
  {
    title: "7. O endereço do crime",
    giver: "Lia",
    at: at("ap_joquei"),
    reward: 2500,
    rep: 15,
    steps: [
      { t: "choice", who: "Valdir Brandão (telefone)", text: "Garoto, eu sei onde tua mãe mora. Me vende essas fotos por vinte mil e todo mundo dorme em paz. Ou vai querer ser herói?", options: [
        ["Entregar tudo para a Lia publicar", "lia"],
        ["Vender o dossiê para Valdir", "valdir"],
      ] },
    ],
  },
  {
    title: "8. Acerto de contas",
    giver: "Cição",
    at: at("oficina_dirceu"),
    reward: 4000,
    rep: 20,
    steps: (choice) =>
      choice === "valdir"
        ? [
            { t: "say", lines: [["Cição", "Tu vendeu?! A Lia sumiu do mapa e o Carcará acha que tu ficou com cópia. Tão vindo pro Dirceu!"]] },
            { t: "fight", at: g(-5.1055, -42.7572), n: 6, armed: true, text: "Defenda a sua rua no Dirceu" },
            { t: "escape", stars: 4, text: "Fuja da polícia" },
            { t: "say", lines: [["Valdir", "Negócio bom o nosso, Davi. Agora tu trabalha pra mim."], ["Narrador", "FIM — O dinheiro veio. O sossego, não. A cidade continua aberta."]] },
          ]
        : [
            { t: "say", lines: [["Cição", "A matéria saiu! O Carcará tá doido, se entocou com o bando no Albertão. É agora."]] },
            { t: "go", at: at("albertao"), text: "Vá ao Estádio Albertão" },
            { t: "fight", at: g(-5.1161, -42.7929), n: 6, armed: true, text: "Derrube o bando de Nonato Carcará" },
            { t: "escape", stars: 3, text: "Saia antes que a poeira assente" },
            { t: "say", lines: [["Lia", "Brandão foi preso no aeroporto. Tu devolveu um pedaço dessa cidade pra ela mesma."], ["Narrador", "FIM — Teresina lembra quem ficou do lado dela. A cidade continua aberta."]] },
          ],
  },
];

export const JOB_SPOTS: [string, number, number][] = [
  ["Praça Pedro II", -5.092, -42.813], ["Teresina Shopping", -5.0856, -42.788], ["Mercado do Dirceu", -5.0993, -42.7562],
  ["UFPI", -5.051, -42.782], ["Poty Velho", -5.0375, -42.831], ["Mocambinho", -5.027, -42.813], ["Parque Piauí", -5.1434, -42.7862],
  ["Promorar", -5.149, -42.786], ["Renascença", -5.1, -42.741], ["Frei Serafim", -5.087, -42.798], ["Itararé", -5.11, -42.762],
  ["Saci", -5.1375, -42.8], ["Jóquei", -5.0762, -42.79], ["Centro de Timon", -5.094, -42.8348],
];

export const TERRITORIES = [
  { id: "carcaras", name: "Área dos Carcarás (Vermelha)", ...geo(-5.1053, -42.8088), n: 5 },
  { id: "cais", name: "Turma do Cais (Matadouro)", ...geo(-5.066, -42.8305), n: 5 },
  { id: "morros", name: "Os Sombras (São Cristóvão)", ...geo(-5.079, -42.767), n: 6 },
];
