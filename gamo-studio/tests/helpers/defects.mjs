// One defect for each game of Step 36, of a kind that a change of its numbers makes, and the check of its gate that has to name it.
export const GAMES = { windup: 'windup', 'popcorn-glory': 'popcorn-glory', momonium: 'momonium', 'momonium-experiments': 'momonium/experiments', 'bubble-wrap-empire': 'bubble-wrap-empire', 'snowball-relay': 'snowball-relay', 'quadrillion-corn': 'quadrillion-corn' };
export const DEFECTS = [
  { game: 'windup', file: 'windup/data/balance.json', from: '"cost": 160', to: '"cost": 50', check: 'data/data-valid', says: /costs must rise/ },
  { game: 'popcorn-glory', file: 'popcorn-glory/data/economy.json', from: '"base": 24, "growth": 1.7', to: '"base": 24, "growth": 1.0', check: 'data/data-valid', says: /growth > 1/ },
  { game: 'momonium', file: 'momonium/data/recipes.json', from: '"building": "smelter"', to: '"building": "farm"', check: 'data/data-valid', says: /does not list it/ },
  { game: 'momonium-experiments', file: 'momonium/experiments/experiments/rock_plus/rock_plus_levels.gd', from: 'const HITS := 36.0', to: 'const HITS := 3.0', check: 'unit/levels', says: /test_rock_plus_levels/ },
  { game: 'bubble-wrap-empire', file: 'bubble-wrap-empire/scripts/Sim.gd', from: 'const TRIGGER_REFRACTORY: float = 0.2', to: 'const TRIGGER_REFRACTORY: float = 0.0', check: 'unit/rules', says: /second touch/ },
  { game: 'snowball-relay', file: 'snowball-relay/scripts/Sim.gd', from: '= [8.0, 12.0', to: '= [9.0, 12.0', check: 'unit/rules', says: /first Mass costs 8/ },
  { game: 'quadrillion-corn', file: 'quadrillion-corn/scripts/Defs.gd', from: 'const CORN_UNIT_CENTS := 100', to: 'const CORN_UNIT_CENTS := 10', check: 'unit/economy', says: /\$1 a unit/ },
];
