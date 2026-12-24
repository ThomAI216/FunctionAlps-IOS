#!/usr/bin/env python3
"""The drinks' pictures → Sources/Resources/Drinks: `drink-<look>-<n>.webp` and `drink-looks.json` (read by DrinkLooks.swift).

  python3 Scripts/drink_looks.py mock <folder with the mockup's sprites and meta.json>
  python3 Scripts/drink_looks.py app  <folder with the final renders and looks.json>

A look that is not in the folder keeps the pictures it has. What each catalogue key looks like stands in KEYS below."""
import glob, json, os, sys
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, '..', 'Sources', 'Resources', 'Drinks')
MAX = 20 * 1024 * 1024

# The catalogue's key → a look; the second word is used while the first has no picture yet.
KEYS = {
    'water': 'water', 'sparkling_water': 'sparkling water',
    'espresso': 'espresso', 'cafe_creme': 'cafe-creme espresso', 'americano': 'filter', 'cappuccino': 'cappuccino', 'flat_white': 'flat-white cappuccino',
    'latte': 'latte', 'macchiato': 'macchiato espresso', 'cortado': 'cortado latte', 'latte_macchiato': 'latte-macchiato latte', 'mocha': 'mocha cappuccino',
    'filter_coffee': 'filter', 'instant_coffee': 'filter', 'decaf_coffee': 'filter', 'iced_latte': 'iced-latte latte', 'iced_americano': 'iced-coffee filter',
    'cold_brew': 'iced-coffee filter', 'iced_coffee': 'iced-latte latte',
    'mate': 'green-tea', 'black_tea': 'black-tea green-tea', 'green_tea': 'green-tea', 'matcha': 'matcha green-tea', 'matcha_latte': 'matcha-latte matcha green-tea',
    'herbal_tea': 'herbal-tea green-tea', 'iced_tea': 'iced-tea black-tea green-tea',
    'energy_drink': 'energy white-wine water', 'energy_drink_zero': 'energy white-wine water', 'cola': 'cola filter', 'cola_zero': 'cola filter', 'soft_drink': 'sparkling water',
    'syrup': 'syrup water', 'tonic': 'sparkling water', 'virgin_mojito': 'mojito water',
    'orange_juice': 'orange-juice juice beer', 'apple_juice': 'apple-juice juice whisky beer', 'fruit_juice': 'juice orange-juice beer', 'juice_spritzer': 'apple-juice juice beer',
    'vegetable_juice': 'vegetable-juice juice orange-juice beer', 'smoothie': 'smoothie juice orange-juice milk',
    'milk': 'milk', 'oat_drink': 'oat milk', 'soy_drink': 'oat milk', 'almond_drink': 'oat milk', 'hot_chocolate': 'hot-chocolate cappuccino',
    'beer': 'beer', 'beer_free': 'beer', 'shandy': 'beer', 'red_wine': 'red-wine', 'white_wine': 'white-wine red-wine', 'rose_wine': 'rose-wine white-wine red-wine',
    'sparkling_wine': 'sparkling-wine champagne white-wine red-wine', 'wine_spritzer': 'white-wine water', 'cider': 'cider beer',
    'spritz': 'spritz red-wine', 'gin_tonic': 'gin-tonic mojito water', 'mojito': 'mojito water', 'moscow_mule': 'moscow-mule mojito water', 'margarita': 'margarita white-wine water',
    'negroni': 'negroni whisky', 'espresso_martini': 'espresso-martini espresso', 'cocktail': 'cocktail spritz red-wine', 'aperitif_wine': 'vermouth red-wine',
    'whisky': 'whisky', 'vodka': 'vodka whisky', 'spirits': 'spirits whisky',
    'sports_drink': 'energy water', 'coconut_water': 'coconut milk', 'kombucha': 'kombucha iced-tea black-tea green-tea',
}
GROUPS = {'water': 'water', 'coffee': 'filter', 'tea': 'green-tea', 'mate': 'green-tea', 'energy': 'water', 'soft': 'water', 'juice': 'beer', 'milk': 'milk',
          'alcohol': 'red-wine', 'other': 'water', 'own': 'water'}
GROUND = {
    'water': ('#123A5C', '#2A6C94', '#5C9CBC'), 'green-tea': ('#26402A', '#4C6C40', '#86A068'), 'black-tea': ('#4A2616', '#7E4626', '#B4794A'),
    'espresso': ('#3A2116', '#6B4029', '#A2714C'), 'filter': ('#33190B', '#5E3820', '#946544'), 'cappuccino': ('#4A2C1E', '#835539', '#BA8B67'),
    'latte': ('#4A2C1E', '#835539', '#BA8B67'), 'milk': ('#363A5E', '#62688F', '#9BA1BF'), 'beer': ('#4C3110', '#85601F', '#BE9748'),
    'red-wine': ('#451A2A', '#7A3547', '#AF6B76'), 'whisky': ('#46260F', '#7D4B21', '#B68049'),
}


def save(looks):
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, 'drink-looks.json')
    old = json.load(open(path))['looks'] if os.path.exists(path) else {}
    whole = {**old, **looks}
    keys = {}
    for key, wish in KEYS.items():
        keys[key] = next((name for name in wish.split() if name in whole), None) or 'water'
    # A look nobody uses any more takes its pictures with it.
    used = set(keys.values()) | set(GROUPS.values())
    whole = {name: look for name, look in whole.items() if name in used}
    json.dump({'looks': whole, 'keys': keys, 'groups': GROUPS}, open(path, 'w'), indent=1, sort_keys=True)
    files = {p['file'] + '.webp' for look in whole.values() for p in look['pictures']}
    stale = [f for f in os.listdir(OUT) if f.endswith('.webp') and f not in files]
    for f in stale:
        os.remove(os.path.join(OUT, f))
    missing = [f for f in files if not os.path.exists(os.path.join(OUT, f))]
    size = sum(os.path.getsize(os.path.join(OUT, f)) for f in files if f not in missing)
    print(f'{len(whole)} looks, {len(files)} pictures, {size / 1e6:.1f} MB, removed {len(stale)}, missing {missing}')
    assert not missing and size < MAX


def mock(folder):
    meta = json.load(open(os.path.join(folder, 'meta.json')))
    # look: (sprites from the lowest level up with their ml, height in points, a handle)
    series = {
        'water': ([(f'f_3_water{m}', m) for m in (50, 100, 150, 200)] + [('f_3_water', 250)], 232, False),
        'espresso': ([(f'a_3_espresso{m}', m) for m in (25, 31, 40)] + [('f_3_double', 80)], 178, True),
        'beer': ([(f'f_3_beer{m}', m) for m in (100, 200)] + [('f_3_beer', 330), ('f_3_beer500', 500)], 250, False),
        'cappuccino': ([('f_3_cappuccino', 0)], 164, True), 'latte': ([('f_3_latte', 0)], 222, False), 'filter': ([('f_3_filtre', 0)], 205, True),
        'green-tea': ([('f_3_tea', 0)], 160, True), 'milk': ([('f_3_lait', 0)], 232, False), 'red-wine': ([('f_3_wine', 0)], 248, False), 'whisky': ([('f_3_fort', 0)], 186, False),
    }
    looks = {}
    for name, (sprites, height, handled) in series.items():
        pictures = []
        for n, (sprite, ml) in enumerate(sprites):
            m = meta[sprite]
            im = Image.open(os.path.join(folder, sprite + '.webp')).convert('RGBA')
            file = f'drink-{name}-{n}'
            os.makedirs(OUT, exist_ok=True)
            im.save(os.path.join(OUT, file + '.webp'), quality=88, method=6)
            surface = m['lv'][str(ml)] if ml and str(ml) in m.get('lv', {}) else None
            if surface is None and ml:  # between two known levels
                known = sorted((int(k), v) for k, v in m['lv'].items())
                a = max(p for p in known if p[0] <= ml); b = min(p for p in known if p[0] >= ml)
                surface = a[1] + (b[1] - a[1]) * (0 if a[0] == b[0] else (ml - a[0]) / (b[0] - a[0]))
            pictures.append({'file': file, 'place': n / (len(sprites) - 1) if len(sprites) > 1 else 0.6,
                             'surface': round((surface if surface is not None else (m['top'] + m['base']) / 2) / m['h'], 4)})
        m = meta[sprites[-1][0]]
        looks[name] = {'aspect': m['w'] / m['h'], 'top': round(m['top'] / m['h'], 4), 'base': round(m['base'] / m['h'], 4), 'half': round(m.get('rx', 140) / m['h'], 4),
                       'height': height, 'handled': handled, 'ground': list(GROUND[name]), 'pictures': pictures}
    save(looks)


def app(folder):
    raise SystemExit('the final looks.json is not there yet: write this part from its own words')


{'mock': mock, 'app': app}[sys.argv[1]](sys.argv[2])
