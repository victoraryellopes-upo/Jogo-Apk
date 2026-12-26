class_name Data
# Dados reais (OpenStreetMap) e história, convertidos do projeto original.
const BAIRROS = [["Centro", "centro", -5.0898, -42.8131], ["Frei Serafim", "centro", -5.087, -42.7972], ["Cabral", "centro", -5.082, -42.8015], ["Marquês", "centro", -5.074, -42.8121], ["Jóquei", "leste", -5.0762, -42.7895], ["Fátima", "leste", -5.0681, -42.7926], ["São Cristóvão", "leste", -5.0781, -42.77], ["Noivos", "leste", -5.0844, -42.7853], ["Horto", "leste", -5.0661, -42.7774], ["Ininga", "leste", -5.0552, -42.7938], ["Planalto", "leste", -5.0578, -42.7766], ["Morros", "leste", -5.03, -42.7561], ["Mocambinho", "norte", -5.0253, -42.8128], ["Poty Velho", "poty", -5.0369, -42.8298], ["Mafrense", "norte", -5.0427, -42.832], ["São Joaquim", "norte", -5.0567, -42.8345], ["Matadouro", "norte", -5.066, -42.8324], ["Parque Alvorada", "norte", -5.0597, -42.8281], ["Santa Maria da Codipi", "norte", -5.022, -42.8336], ["Primavera", "norte", -5.0632, -42.813], ["Parque Piauí", "sul", -5.1434, -42.7862], ["Saci", "sul", -5.1378, -42.8004], ["Promorar", "sul", -5.1491, -42.7857], ["Angelim", "sul", -5.1575, -42.786], ["Lourival Parente", "sul", -5.1333, -42.7875], ["Tabuleta", "sul", -5.1227, -42.8037], ["Morada Nova", "sul", -5.1248, -42.7885], ["Santo Antônio", "sul", -5.1532, -42.7757], ["Vermelha", "sul", -5.1053, -42.8088], ["Dirceu", "sudeste", -5.1045, -42.756], ["Itararé", "sudeste", -5.11, -42.762], ["Renascença", "sudeste", -5.0995, -42.741], ["Novo Horizonte", "sudeste", -5.1121, -42.7492], ["Todos os Santos", "sudeste", -5.0892, -42.7223], ["Colorado", "sudeste", -5.0959, -42.7346], ["Parque Ideal", "sudeste", -5.0998, -42.7483], ["Centro de Timon", "timon", -5.094, -42.8345], ["Parque Piauí (Timon)", "timon", -5.0998, -42.8401], ["Formosa (Timon)", "timon", -5.109, -42.8406]]
# id, tipo, nome, lat, lon, preço, renda
const POIS = [["casa", "home", "Casa da Mãe (Dirceu)", -5.1028, -42.7553, 0, 0], ["lanche_dirceu", "food", "Lanchonete da Tia Socorro", -5.0992, -42.756, 0, 0], ["lanche_centro", "food", "Restaurante do Mercado Central", -5.0897, -42.8186, 0, 0], ["lanche_leste", "food", "Espetinho do Jóquei", -5.0745, -42.7905, 0, 0], ["lanche_timon", "food", "Peixaria da Beira (Timon)", -5.0935, -42.8335, 0, 0], ["armas_centro", "guns", "Fundos do Troca-Troca", -5.0931, -42.8183, 0, 0], ["armas_sul", "guns", "Depósito do Saci", -5.1378, -42.8004, 0, 0], ["roupa_centro", "clothes", "Modas Pedro II", -5.0926, -42.8112, 0, 0], ["roupa_shop", "clothes", "Loja no Teresina Shopping", -5.0856, -42.7885, 0, 0], ["oficina_dirceu", "garage", "Oficina do Deusimar", -5.107, -42.7595, 0, 0], ["oficina_norte", "garage", "Oficina Alvorada", -5.059, -42.827, 0, 0], ["oficina_sul", "garage", "Oficina Parque Piauí", -5.141, -42.787, 0, 0], ["oficina_leste", "garage", "Funilaria São Cristóvão", -5.078, -42.771, 0, 0], ["posto_frei", "fuel", "Posto Frei Serafim", -5.0868, -42.7995, 0, 0], ["posto_dirceu", "fuel", "Posto do Dirceu", -5.0975, -42.7618, 0, 0], ["posto_norte", "fuel", "Posto Mocambinho", -5.03, -42.8135, 0, 0], ["posto_sul", "fuel", "Posto Tabuleta", -5.122, -42.803, 0, 0], ["posto_timon", "fuel", "Posto Timon", -5.097, -42.837, 0, 0], ["ap_joquei", "property", "Apartamento no Jóquei", -5.0772, -42.787, 12000, 250], ["box_mercado", "property", "Box no Mercado Central", -5.0905, -42.8178, 3500, 120], ["bar_raul", "property", "Bar na Raul Lopes", -5.0772, -42.7955, 25000, 700], ["loja_poty", "property", "Ateliê no Poty Velho", -5.0366, -42.831, 8000, 200], ["estaiada", "landmark", "Ponte Estaiada", -5.0698, -42.8027, 0, 0], ["mirante", "mirante", "Mirante da Ponte Estaiada", -5.0696, -42.802, 0, 0], ["metalica", "landmark", "Ponte Metálica", -5.0869, -42.8247, 0, 0], ["encontro", "landmark", "Encontro dos Rios", -5.0365, -42.8382, 0, 0], ["poty", "landmark", "Polo Cerâmico do Poty Velho", -5.0365, -42.8322, 0, 0], ["karnak", "landmark", "Palácio de Karnak", -5.0913, -42.8115, 0, 0], ["benedito", "landmark", "Igreja São Benedito", -5.0903, -42.8109, 0, 0], ["theatro", "landmark", "Theatro 4 de Setembro", -5.0922, -42.8138, 0, 0], ["pedro2", "landmark", "Praça Pedro II", -5.0919, -42.8129, 0, 0], ["mercado", "landmark", "Mercado Central", -5.0901, -42.8188, 0, 0], ["troca", "landmark", "Troca-Troca", -5.0924, -42.8189, 0, 0], ["estacao", "landmark", "Estação Ferroviária", -5.0862, -42.8017, 0, 0], ["potycabana", "landmark", "Parque Potycabana", -5.0847, -42.7921, 0, 0], ["cidadania", "landmark", "Parque da Cidadania", -5.0834, -42.8042, 0, 0], ["lagoas", "landmark", "Parque Lagoas do Norte", -5.0643, -42.8344, 0, 0], ["zoo", "landmark", "Parque Zoobotânico", -5.0399, -42.7759, 0, 0], ["albertao", "landmark", "Estádio Albertão", -5.1161, -42.7929, 0, 0], ["tshopping", "landmark", "Teresina Shopping", -5.0848, -42.7897, 0, 0], ["riverside", "landmark", "Riverside Shopping", -5.0786, -42.795, 0, 0], ["ufpi", "landmark", "UFPI - Campus Petrônio Portella", -5.0476, -42.78, 0, 0], ["aero", "landmark", "Aeroporto Petrônio Portella", -5.0598, -42.8232, 0, 0]]
const JOBS = [["Praça Pedro II", -5.092, -42.813], ["Teresina Shopping", -5.0856, -42.788], ["Mercado do Dirceu", -5.0993, -42.7562], ["UFPI", -5.051, -42.782], ["Poty Velho", -5.0375, -42.831], ["Mocambinho", -5.027, -42.813], ["Parque Piauí", -5.1434, -42.7862], ["Promorar", -5.149, -42.786], ["Renascença", -5.1, -42.741], ["Frei Serafim", -5.087, -42.798], ["Itararé", -5.11, -42.762], ["Saci", -5.1375, -42.8], ["Jóquei", -5.0762, -42.79], ["Centro de Timon", -5.094, -42.8348]]
const TERRITORIES = [["carcaras","Área dos Carcarás (Vermelha)",-5.1053,-42.8088,5],["cais","Turma do Cais (Matadouro)",-5.066,-42.8305,5],["morros","Os Sombras (São Cristóvão)",-5.079,-42.767,6]]
const STORY = [
 {
  "title": "1. De volta pra casa",
  "giver": "Mãe (Dona Lourdes)",
  "at": [
   -5.1028,
   -42.7553
  ],
  "reward": 80,
  "rep": 2,
  "steps": [
   {
    "t": "say",
    "lines": [
     [
      "Dona Lourdes",
      "Davi, meu filho! Seis anos em São Paulo e tu volta só com uma mochila?"
     ],
     [
      "Davi",
      "A firma fechou, mãe. Voltei sem um tostão, mas voltei."
     ],
     [
      "Dona Lourdes",
      "Então vai falar com a Socorro na lanchonete. Ela disse que tem serviço. E come alguma coisa, tu tá só o osso."
     ]
    ]
   },
   {
    "t": "go",
    "at": [
     -5.0992,
     -42.756
    ],
    "text": "Vá até a Lanchonete da Tia Socorro, no Dirceu"
   },
   {
    "t": "say",
    "lines": [
     [
      "Tia Socorro",
      "Olha quem apareceu! Senta que tem Maria Isabel no fogo."
     ],
     [
      "Tia Socorro",
      "Serviço eu tenho: o Cição precisa de gente pra rodar de mototáxi. Ele tá esperando ali na oficina do Deusimar."
     ],
     [
      "Davi",
      "Moto eu sei pilotar. Bora."
     ]
    ]
   },
   {
    "t": "go",
    "at": [
     -5.107,
     -42.7595
    ],
    "text": "Encontre o Cição na Oficina do Deusimar"
   },
   {
    "t": "say",
    "lines": [
     [
      "Cição",
      "Fala, Davi! Pega aquela moto ali. Mas devagar na curva, que o asfalto aqui não perdoa."
     ]
    ]
   }
  ]
 },
 {
  "title": "2. Corrida pro Centro",
  "giver": "Cição",
  "at": [
   -5.107,
   -42.7595
  ],
  "reward": 180,
  "rep": 3,
  "steps": [
   {
    "t": "say",
    "lines": [
     [
      "Cição",
      "Tem passageira na feira do Dirceu com pressa pra chegar na Frei Serafim. Vai de moto."
     ]
    ]
   },
   {
    "t": "go",
    "at": [
     -5.1103,
     -42.7612
    ],
    "need": "moto",
    "text": "Pegue a passageira na feira do Dirceu (de moto)"
   },
   {
    "t": "say",
    "lines": [
     [
      "Lia",
      "Moço, é pra Avenida Frei Serafim. Sou jornalista e tô atrasada pra uma entrevista que vai dar o que falar."
     ]
    ]
   },
   {
    "t": "go",
    "at": [
     -5.0883,
     -42.8035
    ],
    "need": "moto",
    "time": 200,
    "text": "Leve a Lia até a Av. Frei Serafim"
   },
   {
    "t": "say",
    "lines": [
     [
      "Lia",
      "Chegamos! Meu nome é Lia Carvalho. Tô investigando um empresário, Valdir Brandão."
     ],
     [
      "Lia",
      "Metade das obras dessa cidade passa pela mão dele... e some. Guarda meu nome."
     ]
    ]
   }
  ]
 },
 {
  "title": "3. Taxa no Mercado",
  "giver": "Tia Socorro",
  "at": [
   -5.0992,
   -42.756
  ],
  "reward": 350,
  "rep": 6,
  "steps": [
   {
    "t": "say",
    "lines": [
     [
      "Tia Socorro",
      "Minha comadre tem um box no Mercado Central. Uns cabras dos Carcarás tão cobrando 'taxa'. Vai lá resolver."
     ]
    ]
   },
   {
    "t": "go",
    "at": [
     -5.0901,
     -42.8188
    ],
    "text": "Vá ao Mercado Central, no Centro"
   },
   {
    "t": "say",
    "lines": [
     [
      "Cobrador",
      "Quem é tu? Aqui quem manda é o Nonato Carcará. Vai levar também!"
     ]
    ]
   },
   {
    "t": "fight",
    "at": [
     -5.0906,
     -42.8184
    ],
    "n": 3,
    "text": "Enfrente os cobradores dos Carcarás"
   },
   {
    "t": "say",
    "lines": [
     [
      "Davi",
      "Avisa pro teu patrão que no mercado ninguém paga mais nada."
     ]
    ]
   }
  ]
 },
 {
  "title": "4. Barro e brasa",
  "giver": "Dona Raimunda",
  "at": [
   -5.0365,
   -42.8322
  ],
  "reward": 600,
  "rep": 8,
  "steps": [
   {
    "t": "say",
    "lines": [
     [
      "Dona Raimunda",
      "Meu filho, há quarenta anos eu tiro peça desse barro. Agora querem o terreno das oficinas."
     ],
     [
      "Dona Raimunda",
      "Disseram que se a gente não sair, quebram os fornos tudim. Eles vêm hoje."
     ]
    ]
   },
   {
    "t": "fight",
    "at": [
     -5.0372,
     -42.8318
    ],
    "n": 4,
    "armed": true,
    "text": "Defenda o Polo Cerâmico do Poty Velho"
   },
   {
    "t": "go",
    "at": [
     -5.0365,
     -42.8382
    ],
    "text": "Siga o capanga até o Encontro dos Rios"
   },
   {
    "t": "say",
    "lines": [
     [
      "Capanga",
      "Calma, calma! Quem paga a gente é o Brandão! Os papéis tão num caminhão lá em Timon!"
     ],
     [
      "Davi",
      "Some daqui antes que o Cabeça de Cuia te leve."
     ]
    ]
   }
  ]
 },
 {
  "title": "5. Do outro lado do rio",
  "giver": "Cição",
  "at": [
   -5.107,
   -42.7595
  ],
  "reward": 900,
  "rep": 8,
  "steps": [
   {
    "t": "say",
    "lines": [
     [
      "Cição",
      "O caminhão tá em Timon. Atravessa o Parnaíba, pega ele e traz pro depósito lá na Tabuleta."
     ]
    ]
   },
   {
    "t": "steal",
    "at": [
     -5.0958,
     -42.8362
    ],
    "car": "caminhao",
    "text": "Pegue o caminhão de Brandão em Timon"
   },
   {
    "t": "bring",
    "to": [
     -5.1222,
     -42.8035
    ],
    "text": "Traga o caminhão até a Tabuleta (use as pontes)"
   },
   {
    "t": "say",
    "lines": [
     [
      "Cição",
      "Égua, Davi... isso aqui não é carga. É pasta de contrato falso com obra que nunca saiu do chão."
     ]
    ]
   }
  ]
 },
 {
  "title": "6. Vista de cima",
  "giver": "Lia",
  "at": [
   -5.0883,
   -42.8035
  ],
  "reward": 1200,
  "rep": 10,
  "steps": [
   {
    "t": "say",
    "lines": [
     [
      "Lia",
      "O Brandão vai receber o Carcará num terreno da Raul Lopes. Do mirante da Estaiada dá pra fotografar tudo."
     ]
    ]
   },
   {
    "t": "go",
    "at": [
     -5.0696,
     -42.802
    ],
    "r": 5,
    "foot": true,
    "text": "Suba ao mirante da Ponte Estaiada (botão AÇÃO no pé do mastro)"
   },
   {
    "t": "say",
    "lines": [
     [
      "Davi",
      "Peguei. Brandão, Carcará e a mala de dinheiro, tudo na mesma foto."
     ],
     [
      "Lia",
      "Davi, sai daí! Tem viatura comprada por ele indo pro mirante!"
     ]
    ]
   },
   {
    "t": "escape",
    "stars": 3,
    "text": "Desça e despiste a polícia"
   },
   {
    "t": "go",
    "at": [
     -5.0772,
     -42.787
    ],
    "text": "Esconda-se no Jóquei"
   }
  ]
 },
 {
  "title": "7. O endereço do crime",
  "giver": "Lia",
  "at": [
   -5.0772,
   -42.787
  ],
  "reward": 2500,
  "rep": 15,
  "steps": [
   {
    "t": "choice",
    "who": "Valdir Brandão (telefone)",
    "text": "Garoto, eu sei onde tua mãe mora. Me vende essas fotos por vinte mil e todo mundo dorme em paz. Ou vai querer ser herói?",
    "options": [
     [
      "Entregar tudo para a Lia publicar",
      "lia"
     ],
     [
      "Vender o dossiê para Valdir",
      "valdir"
     ]
    ]
   }
  ]
 },
 {
  "title": "8. Acerto de contas",
  "giver": "Cição",
  "at": [
   -5.107,
   -42.7595
  ],
  "reward": 4000,
  "rep": 20,
  "steps": {
   "valdir": [
    {
     "t": "say",
     "lines": [
      [
       "Cição",
       "Tu vendeu?! A Lia sumiu do mapa e o Carcará acha que tu ficou com cópia. Tão vindo pro Dirceu!"
      ]
     ]
    },
    {
     "t": "fight",
     "at": [
      -5.1055,
      -42.7572
     ],
     "n": 6,
     "armed": true,
     "text": "Defenda a sua rua no Dirceu"
    },
    {
     "t": "escape",
     "stars": 4,
     "text": "Fuja da polícia"
    },
    {
     "t": "say",
     "lines": [
      [
       "Valdir",
       "Negócio bom o nosso, Davi. Agora tu trabalha pra mim."
      ],
      [
       "Narrador",
       "FIM — O dinheiro veio. O sossego, não. A cidade continua aberta."
      ]
     ]
    }
   ],
   "lia": [
    {
     "t": "say",
     "lines": [
      [
       "Cição",
       "A matéria saiu! O Carcará tá doido, se entocou com o bando no Albertão. É agora."
      ]
     ]
    },
    {
     "t": "go",
     "at": [
      -5.1161,
      -42.7929
     ],
     "text": "Vá ao Estádio Albertão"
    },
    {
     "t": "fight",
     "at": [
      -5.1161,
      -42.7929
     ],
     "n": 6,
     "armed": true,
     "text": "Derrube o bando de Nonato Carcará"
    },
    {
     "t": "escape",
     "stars": 3,
     "text": "Saia antes que a poeira assente"
    },
    {
     "t": "say",
     "lines": [
      [
       "Lia",
       "Brandão foi preso no aeroporto. Tu devolveu um pedaço dessa cidade pra ela mesma."
      ],
      [
       "Narrador",
       "FIM — Teresina lembra quem ficou do lado dela. A cidade continua aberta."
      ]
     ]
    }
   ]
  }
 }
]
