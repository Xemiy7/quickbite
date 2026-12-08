/**
 * Fictional demo catalogue. Restaurants, people and addresses are invented; prices are in NGN.
 * Images are openly licensed photographs (see server/public/food/CREDITS.md).
 */

export interface SeedChoice {
  name: string;
  delta?: string;
  isDefault?: boolean;
  available?: boolean;
}
export interface SeedGroup {
  name: string;
  type: 'single' | 'multiple';
  required?: boolean;
  min?: number;
  max?: number;
  choices: SeedChoice[];
}
export interface SeedItem {
  name: string;
  description: string;
  image: string;
  price: string;
  popular?: boolean;
  available?: boolean;
  groups?: SeedGroup[];
}
export interface SeedRestaurant {
  slug: string;
  name: string;
  description: string;
  image: string;
  cuisines: string[];
  area: string;
  deliveryFee: string;
  minOrder: string;
  eta: [number, number];
  status?: 'open' | 'busy' | 'closed';
  featured?: boolean;
  categories: Array<{ name: string; items: SeedItem[] }>;
}

export const CUISINES: Array<{ slug: string; name: string }> = [
  { slug: 'nigerian', name: 'Nigerian' },
  { slug: 'grill', name: 'Grill' },
  { slug: 'burgers', name: 'Burgers' },
  { slug: 'pizza', name: 'Pizza' },
  { slug: 'japanese', name: 'Japanese' },
  { slug: 'healthy', name: 'Healthy' },
  { slug: 'desserts', name: 'Desserts' },
  { slug: 'middle-eastern', name: 'Middle Eastern' },
  { slug: 'drinks', name: 'Drinks' },
];

const img = (slug: string) => `/static/food/${slug}.jpg`;

const spice: SeedGroup = {
  name: 'Spice level',
  type: 'single',
  required: true,
  choices: [{ name: 'Mild' }, { name: 'Medium', isDefault: true }, { name: 'Hot' }],
};

export const RESTAURANTS: SeedRestaurant[] = [
  {
    slug: 'mama-tolus-kitchen',
    name: "Mama Tolu's Kitchen",
    description: 'Smoky party jollof, slow-cooked soups and Lagos street favourites, made fresh every morning.',
    image: img('jollof-rice'),
    cuisines: ['nigerian'],
    area: 'Yaba',
    deliveryFee: '1000.00',
    minOrder: '3000.00',
    eta: [30, 45],
    featured: true,
    categories: [
      {
        name: 'Rice dishes',
        items: [
          {
            name: 'Party Jollof & Chicken',
            description: 'Firewood-style jollof rice with a quarter chicken, fried plantain and coleslaw.',
            image: img('jollof-rice'),
            price: '4500.00',
            popular: true,
            groups: [
              {
                name: 'Protein',
                type: 'single',
                required: true,
                choices: [
                  { name: 'Chicken', isDefault: true },
                  { name: 'Beef' },
                  { name: 'Grilled fish', delta: '1000.00' },
                  { name: 'Turkey wings', delta: '1500.00' },
                ],
              },
              {
                name: 'Extras',
                type: 'multiple',
                max: 3,
                choices: [
                  { name: 'Extra dodo', delta: '800.00' },
                  { name: 'Moi moi', delta: '900.00', available: false },
                  { name: 'Boiled egg', delta: '400.00' },
                ],
              },
            ],
          },
          {
            name: 'Nigerian Fried Rice',
            description: 'Wok-tossed rice with liver, prawns, carrots and green beans.',
            image: img('fried-rice'),
            price: '4800.00',
            groups: [
              {
                name: 'Protein',
                type: 'single',
                required: true,
                choices: [
                  { name: 'Chicken', isDefault: true },
                  { name: 'Beef' },
                  { name: 'Turkey wings', delta: '1500.00' },
                ],
              },
            ],
          },
        ],
      },
      {
        name: 'Soups & swallows',
        items: [
          {
            name: 'Egusi & Pounded Yam',
            description: 'Melon-seed soup with spinach, assorted meat and stockfish, served with pounded yam.',
            image: img('egusi-soup'),
            price: '5500.00',
            popular: true,
            groups: [
              {
                name: 'Swallow',
                type: 'single',
                required: true,
                choices: [
                  { name: 'Pounded yam', isDefault: true },
                  { name: 'Eba' },
                  { name: 'Amala' },
                  { name: 'Wheat', delta: '300.00' },
                ],
              },
            ],
          },
        ],
      },
      {
        name: 'Small chops & sides',
        items: [
          {
            name: 'Beef Suya',
            description: 'Thin-sliced beef with yaji spice, onions, tomatoes and cabbage.',
            image: img('suya'),
            price: '3500.00',
            popular: true,
            groups: [spice],
          },
          { name: 'Dodo', description: 'Sweet ripe plantain, fried golden.', image: img('dodo'), price: '1500.00' },
          {
            name: 'Moi Moi',
            description: 'Steamed bean pudding with egg and fish.',
            image: img('moi-moi'),
            price: '1200.00',
            available: false,
          },
        ],
      },
      {
        name: 'Drinks',
        items: [
          {
            name: 'Chilled Zobo',
            description: 'Hibiscus with ginger, pineapple and cloves. 50cl.',
            image: img('zobo'),
            price: '1200.00',
          },
        ],
      },
    ],
  },
  {
    slug: 'ember-and-salt',
    name: 'Ember & Salt Grill',
    description: 'Smash burgers, flame-grilled chicken and loaded fries from the charcoal grill.',
    image: img('smash-burger'),
    cuisines: ['grill', 'burgers'],
    area: 'Lekki Phase 1',
    deliveryFee: '1500.00',
    minOrder: '5000.00',
    eta: [35, 50],
    featured: true,
    categories: [
      {
        name: 'Burgers',
        items: [
          {
            name: 'Classic Smash Burger',
            description: 'Two smashed beef patties, cheddar, pickles and house sauce on a brioche bun.',
            image: img('smash-burger'),
            price: '6500.00',
            popular: true,
            groups: [
              {
                name: 'Size',
                type: 'single',
                required: true,
                choices: [
                  { name: 'Double', isDefault: true },
                  { name: 'Triple', delta: '2500.00' },
                ],
              },
              {
                name: 'Add-ons',
                type: 'multiple',
                max: 3,
                choices: [
                  { name: 'Extra cheese', delta: '600.00' },
                  { name: 'Turkey bacon', delta: '1200.00' },
                  { name: 'Jalapeños', delta: '400.00' },
                ],
              },
            ],
          },
        ],
      },
      {
        name: 'From the grill',
        items: [
          {
            name: 'Peri-Peri Half Chicken',
            description: 'Marinated for 24 hours and flame-grilled, with a side of your choice.',
            image: img('peri-peri-chicken'),
            price: '8500.00',
            popular: true,
            groups: [
              spice,
              {
                name: 'Side',
                type: 'single',
                required: true,
                choices: [{ name: 'Fries', isDefault: true }, { name: 'Grilled corn' }, { name: 'Side salad' }],
              },
            ],
          },
          {
            name: 'Grilled Corn',
            description: 'Charred sweetcorn with chilli-lime butter.',
            image: img('grilled-corn'),
            price: '1800.00',
          },
        ],
      },
      {
        name: 'Sides & drinks',
        items: [
          {
            name: 'Loaded Fries',
            description: 'Crispy fries with cheese sauce, beef bits and spring onion.',
            image: img('loaded-fries'),
            price: '3800.00',
          },
          {
            name: 'Fresh Lemonade',
            description: 'Squeezed to order, lightly sweetened. 40cl.',
            image: img('lemonade'),
            price: '1500.00',
          },
        ],
      },
    ],
  },
  {
    slug: 'nonna-lagos',
    name: 'Nonna Lagos Pizzeria',
    description: 'Stone-baked pizzas and fresh pasta, the way an Italian grandmother would insist.',
    image: img('margherita-pizza'),
    cuisines: ['pizza'],
    area: 'Victoria Island',
    deliveryFee: '1500.00',
    minOrder: '6000.00',
    eta: [40, 55],
    featured: true,
    categories: [
      {
        name: 'Pizza',
        items: [
          {
            name: 'Margherita',
            description: 'San Marzano tomato, fior di latte and fresh basil.',
            image: img('margherita-pizza'),
            price: '9000.00',
            popular: true,
            groups: [
              {
                name: 'Size',
                type: 'single',
                required: true,
                choices: [
                  { name: '10-inch', isDefault: true },
                  { name: '14-inch', delta: '3500.00' },
                ],
              },
              {
                name: 'Extra toppings',
                type: 'multiple',
                max: 4,
                choices: [
                  { name: 'Mushrooms', delta: '800.00' },
                  { name: 'Olives', delta: '800.00' },
                  { name: 'Extra mozzarella', delta: '1200.00' },
                  { name: 'Chilli flakes' },
                ],
              },
            ],
          },
          {
            name: 'Pepperoni',
            description: 'Beef pepperoni, mozzarella and oregano.',
            image: img('pepperoni-pizza'),
            price: '10500.00',
            groups: [
              {
                name: 'Size',
                type: 'single',
                required: true,
                choices: [
                  { name: '10-inch', isDefault: true },
                  { name: '14-inch', delta: '3500.00' },
                ],
              },
            ],
          },
        ],
      },
      {
        name: 'Pasta & sides',
        items: [
          {
            name: 'Spaghetti Bolognese',
            description: 'Slow-simmered beef ragù with parmesan.',
            image: img('spaghetti-bolognese'),
            price: '8000.00',
          },
          {
            name: 'Garlic Bread',
            description: 'Wood-fired focaccia with garlic butter and parsley.',
            image: img('garlic-bread'),
            price: '2500.00',
          },
        ],
      },
    ],
  },
  {
    slug: 'tokyo-bowl',
    name: 'Tokyo Bowl',
    description: 'Rice bowls, ramen and sushi from a small open kitchen.',
    image: img('ramen'),
    cuisines: ['japanese', 'healthy'],
    area: 'Ikoyi',
    deliveryFee: '1800.00',
    minOrder: '6000.00',
    eta: [45, 60],
    status: 'busy',
    categories: [
      {
        name: 'Bowls & ramen',
        items: [
          {
            name: 'Chicken Teriyaki Bowl',
            description: 'Glazed chicken thigh, sticky rice, pickled cucumber and sesame.',
            image: img('teriyaki-bowl'),
            price: '7500.00',
            popular: true,
          },
          {
            name: 'Shoyu Ramen',
            description: 'Soy broth, wheat noodles, soft egg, chashu chicken and nori.',
            image: img('ramen'),
            price: '8500.00',
            groups: [spice],
          },
        ],
      },
      {
        name: 'Sushi & small plates',
        items: [
          {
            name: 'Salmon Sushi Set',
            description: 'Eight pieces of salmon nigiri and maki with pickled ginger.',
            image: img('salmon-sushi'),
            price: '12000.00',
          },
          {
            name: 'Pan-fried Gyoza',
            description: 'Six chicken and cabbage dumplings with dipping sauce.',
            image: img('gyoza'),
            price: '4000.00',
          },
        ],
      },
    ],
  },
  {
    slug: 'green-fork',
    name: 'Green Fork',
    description: 'Big salads, bright smoothies and properly filling healthy food.',
    image: img('caesar-salad'),
    cuisines: ['healthy', 'drinks'],
    area: 'Surulere',
    deliveryFee: '1000.00',
    minOrder: '3500.00',
    eta: [25, 40],
    categories: [
      {
        name: 'Salads & toasts',
        items: [
          {
            name: 'Chicken Caesar Salad',
            description: 'Romaine, grilled chicken, parmesan, croutons and Caesar dressing.',
            image: img('caesar-salad'),
            price: '6000.00',
            popular: true,
            groups: [
              {
                name: 'Dressing',
                type: 'single',
                required: true,
                choices: [{ name: 'On the salad', isDefault: true }, { name: 'On the side' }],
              },
            ],
          },
          {
            name: 'Avocado Toast',
            description: 'Sourdough, smashed avocado, chilli, lime and a poached egg.',
            image: img('avocado-toast'),
            price: '4500.00',
          },
        ],
      },
      {
        name: 'Bowls & smoothies',
        items: [
          {
            name: 'Tropical Fruit Bowl',
            description: 'Pineapple, mango, pawpaw, watermelon and mint.',
            image: img('fruit-bowl'),
            price: '3500.00',
          },
          {
            name: 'Green Smoothie',
            description: 'Spinach, banana, pineapple and ginger. 50cl.',
            image: img('green-smoothie'),
            price: '3000.00',
            groups: [
              {
                name: 'Boost',
                type: 'multiple',
                max: 2,
                choices: [
                  { name: 'Chia seeds', delta: '500.00' },
                  { name: 'Protein scoop', delta: '1000.00' },
                ],
              },
            ],
          },
        ],
      },
    ],
  },
  {
    slug: 'sugar-and-crumb',
    name: 'Sugar & Crumb',
    description: 'A neighbourhood bakery for cakes, pastries and late-night sweet cravings.',
    image: img('chocolate-cake'),
    cuisines: ['desserts'],
    area: 'Gbagada',
    deliveryFee: '1200.00',
    minOrder: '2500.00',
    eta: [25, 40],
    featured: true,
    categories: [
      {
        name: 'Cakes & pastries',
        items: [
          {
            name: 'Triple Chocolate Cake',
            description: 'A generous slice of dark chocolate sponge with ganache.',
            image: img('chocolate-cake'),
            price: '3500.00',
            popular: true,
          },
          {
            name: 'Butter Croissant',
            description: 'Flaky, all-butter, baked this morning.',
            image: img('croissant'),
            price: '1800.00',
          },
        ],
      },
      {
        name: 'Breakfast & ice cream',
        items: [
          {
            name: 'Buttermilk Pancakes',
            description: 'Three fluffy pancakes with maple syrup and berries.',
            image: img('pancakes'),
            price: '4000.00',
          },
          {
            name: 'Two-Scoop Ice Cream',
            description: 'Pick two flavours from the freezer.',
            image: img('ice-cream'),
            price: '3000.00',
            groups: [
              {
                name: 'Flavours',
                type: 'multiple',
                required: true,
                min: 2,
                max: 2,
                choices: [
                  { name: 'Vanilla' },
                  { name: 'Chocolate' },
                  { name: 'Strawberry' },
                  { name: 'Salted caramel' },
                ],
              },
            ],
          },
        ],
      },
    ],
  },
  {
    slug: 'shawarma-spot',
    name: 'The Shawarma Spot',
    description: 'Charcoal shawarma, falafel and creamy hummus. Closed today for refurbishment (demo).',
    image: img('chicken-shawarma'),
    cuisines: ['middle-eastern'],
    area: 'Ikeja GRA',
    deliveryFee: '1000.00',
    minOrder: '3000.00',
    eta: [30, 45],
    status: 'closed',
    categories: [
      {
        name: 'Wraps & plates',
        items: [
          {
            name: 'Chicken Shawarma',
            description: 'Charcoal chicken, garlic sauce, pickles and fries in a toasted wrap.',
            image: img('chicken-shawarma'),
            price: '4000.00',
            popular: true,
          },
          {
            name: 'Falafel Wrap',
            description: 'Crispy chickpea falafel, tahini, salad and pickled turnip.',
            image: img('falafel-wrap'),
            price: '3800.00',
          },
          {
            name: 'Hummus & Pita',
            description: 'Silky hummus with olive oil, paprika and warm pita.',
            image: img('hummus'),
            price: '2800.00',
          },
        ],
      },
    ],
  },
];

export const PROMO = {
  code: 'WELCOME10',
  description: '10% off orders over NGN 5,000 (up to NGN 2,000). Demo offer.',
  percentOffBps: 1000,
  maxDiscount: '2000.00',
  minSubtotal: '5000.00',
};

export const DEMO_CUSTOMER = {
  name: 'Tobi Adeyemi',
  email: 'demo@quickbite.test',
  phone: '+234 800 000 0000',
  addresses: [
    {
      label: 'Home',
      recipient: 'Tobi Adeyemi',
      phone: '+234 800 000 0000',
      addressLine: '12 Palmgrove Close, Flat 3',
      city: 'Lagos',
      instructions: 'Blue gate. Call on arrival.',
      isDefault: true,
    },
    {
      label: 'Work',
      recipient: 'Tobi Adeyemi',
      phone: '+234 800 000 0000',
      addressLine: '5 Marina Plaza, 4th floor',
      city: 'Lagos',
      instructions: null,
      isDefault: false,
    },
  ],
};
