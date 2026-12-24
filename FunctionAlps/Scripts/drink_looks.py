#!/usr/bin/env python3
"""The drinks' pictures → Sources/Resources/Drinks: `drink-<look>-<n>.webp` and `drink-looks.json` (read by DrinkLooks.swift).

  python3 Scripts/drink_looks.py mock <folder with the mockup's sprites and meta.json>
  python3 Scripts/drink_looks.py app  <folder with the final renders and looks.json>
  python3 Scripts/drink_looks.py keys                                    only KEYS changed

What `app` expects: <look>-<n>.webp or .png, n = 0 for the lowest level, all of one size, and in looks.json for each look
  {"low": 0.72, "high": 0.25,      where the surface stands in the lowest and the highest picture, as parts of the height from the top
                                   (or "surfaces": [...] with one for each picture),
   "top": 0.16, "base": 0.80,      the vessel's rim and foot, "half": half its width as part of the picture's height,
   "ground": ["#deep", "#middle", "#light"], "handled": true for a cup, "opaque": true for a gourd or a metal
                                   mug (one picture, no surface), "height": points on the phone (left out: worked out from the vessel)}
`volume` and anything else is let go: the natural sizes stand at even distances in the vessel, whatever it holds.

A look that is not in the folder keeps the pictures it has. What each catalogue key looks like stands in KEYS below."""
import glob, json, os, re, sys
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, '..', 'Sources', 'Resources', 'Drinks')
MAX = 20 * 1024 * 1024

# The catalogue's key → a look; the second word is used while the first has no picture yet.
KEYS = {
    'water': 'water', 'sparkling_water': 'sparkling-water sparkling water',
    'espresso': 'espresso', 'cafe_creme': 'cafe-creme espresso', 'americano': 'coffee filter', 'cappuccino': 'cappuccino', 'flat_white': 'flat-white cappuccino',
    'latte': 'latte', 'macchiato': 'macchiato espresso', 'cortado': 'cortado macchiato latte', 'latte_macchiato': 'latte-macchiato latte', 'mocha': 'hot-chocolate cappuccino',
    'filter_coffee': 'coffee filter', 'instant_coffee': 'coffee filter', 'decaf_coffee': 'coffee filter', 'iced_latte': 'iced-latte latte', 'iced_americano': 'iced-coffee coffee filter',
    'cold_brew': 'iced-coffee coffee filter', 'iced_coffee': 'iced-latte latte',
    'mate': 'mate green-tea', 'black_tea': 'black-tea green-tea', 'green_tea': 'green-tea', 'matcha': 'matcha green-tea', 'matcha_latte': 'matcha-latte matcha green-tea',
    'herbal_tea': 'herbal-tea green-tea', 'iced_tea': 'iced-tea black-tea green-tea',
    'energy_drink': 'energy soda-clear water', 'energy_drink_zero': 'energy soda-clear water', 'cola': 'cola coffee filter', 'cola_zero': 'cola coffee filter',
    'soft_drink': 'soda-clear lemonade sparkling-water water', 'orange_soda': 'soda-orange orange-juice beer', 'syrup': 'juice lemonade water', 'tonic': 'soda-clear sparkling-water water',
    'virgin_mojito': 'mojito water',
    'orange_juice': 'orange-juice beer', 'apple_juice': 'apple-juice beer', 'fruit_juice': 'fruit-juice orange-juice beer', 'juice_spritzer': 'apple-juice beer',
    'vegetable_juice': 'vegetable-juice orange-juice beer', 'smoothie': 'smoothie milk',
    'milk': 'milk', 'oat_drink': 'milk', 'soy_drink': 'milk', 'almond_drink': 'milk', 'hot_chocolate': 'hot-chocolate cappuccino',
    'beer': 'beer', 'beer_free': 'beer', 'shandy': 'beer', 'red_wine': 'red-wine', 'white_wine': 'white-wine red-wine', 'rose_wine': 'rose-wine white-wine red-wine',
    'sparkling_wine': 'sparkling-wine white-wine red-wine', 'wine_spritzer': 'white-wine water', 'cider': 'cider beer',
    'spritz': 'spritz red-wine', 'gin_tonic': 'gin-tonic mojito water', 'mojito': 'mojito water', 'moscow_mule': 'moscow-mule mojito water', 'margarita': 'margarita white-wine water',
    'negroni': 'negroni whisky', 'espresso_martini': 'espresso-martini espresso', 'whisky_sour': 'sour whisky', 'pisco_sour': 'sour whisky', 'cocktail': 'spritz red-wine',
    'aperitif_wine': 'negroni red-wine',
    'old_fashioned': 'old-fashioned negroni whisky', 'pina_colada': 'pina-colada smoothie milk', 'cosmopolitan': 'cosmopolitan margarita rose-wine red-wine',
    'caipirinha': 'caipirinha mojito water', 'hugo': 'hugo gin-tonic mojito water', 'bloody_mary': 'bloody-mary vegetable-juice orange-juice beer',
    'b52': 'b52 shot-amber whisky', 'baby_guinness': 'baby-guinness shot-amber whisky', 'kamikaze': 'kamikaze shot vodka whisky', 'lemon_drop': 'lemon-drop shot vodka whisky',
    # `shot_dark` is no drink of the list: a shot the member called whisky, rum or another dark one.
    'shot': 'shot vodka whisky', 'shot_dark': 'shot-amber whisky', 'whisky': 'whisky', 'vodka': 'vodka shot whisky', 'gin': 'shot vodka whisky', 'rum': 'shot-amber whisky',
    'tequila': 'shot vodka whisky', 'spirits': 'shot vodka whisky',
    'sports_drink': 'sports-drink energy water', 'coconut_water': 'coconut water', 'kombucha': 'kombucha iced-tea black-tea green-tea',
}
# Nobody sees how full these are: no surface is drawn or pointed at, only the figure says it.
OPAQUE = {'mate', 'moscow-mule'}
GROUPS = {'water': 'water', 'coffee': 'filter', 'tea': 'green-tea', 'mate': 'green-tea', 'energy': 'water', 'soft': 'water', 'juice': 'beer', 'milk': 'milk',
          'alcohol': 'red-wine', 'other': 'water', 'own': 'water'}
GROUND = {
    'water': ('#123A5C', '#2A6C94', '#5C9CBC'), 'green-tea': ('#26402A', '#4C6C40', '#86A068'), 'black-tea': ('#4A2616', '#7E4626', '#B4794A'),
    'espresso': ('#3A2116', '#6B4029', '#A2714C'), 'filter': ('#33190B', '#5E3820', '#946544'), 'cappuccino': ('#4A2C1E', '#835539', '#BA8B67'),
    'latte': ('#4A2C1E', '#835539', '#BA8B67'), 'milk': ('#363A5E', '#62688F', '#9BA1BF'), 'beer': ('#4C3110', '#85601F', '#BE9748'),
    'red-wine': ('#451A2A', '#7A3547', '#AF6B76'), 'whisky': ('#46260F', '#7D4B21', '#B68049'),
}

CUPS = {'espresso', 'cappuccino', 'green-tea', 'black-tea', 'filter', 'matcha', 'herbal-tea', 'hot-chocolate', 'macchiato', 'flat-white', 'coffee', 'matcha-latte'}


def crown(look):
    """The highest thing one sees, a straw or a slice of orange included, as part of the height."""
    boxes = [(im.height, im.getchannel('A').point(lambda a: 255 if a > 40 else 0).getbbox()) for im in (Image.open(os.path.join(OUT, p['file'] + '.webp')).convert('RGBA') for p in look['pictures'])]
    return round(min([look['top']] + [box[1] / height for height, box in boxes if box]), 4)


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
    for look in whole.values():
        look['crown'] = crown(look)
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
    said = json.load(open(os.path.join(folder, 'looks.json')))
    said = said.get('looks', said)
    looks = {}
    os.makedirs(OUT, exist_ok=True)
    for name, look in said.items():
        found = [f for f in glob.glob(os.path.join(folder, name + '-*')) if re.fullmatch(re.escape(name) + r'-\d+\.(webp|png)', os.path.basename(f))]
        found.sort(key=lambda f: int(re.search(r'-(\d+)\.', f).group(1)))
        if not found:
            print('no pictures yet:', name)
            continue
        n, pictures = len(found), []
        opaque = look.get('opaque', name in OPAQUE)
        if opaque:
            found, n, pictures = found[-1:], 1, []
        surfaces = [(look['top'] + look['base']) / 2] if opaque else look.get('surfaces') or [look['low'] + (look['high'] - look['low']) * (i / (n - 1) if n > 1 else 0.6) for i in range(n)]
        assert len(surfaces) == n and all(a > b for a, b in zip(surfaces, surfaces[1:])), name
        for i, path in enumerate(found):
            file = f'drink-{name}-{i}'
            image = Image.open(path)
            if path.endswith('.webp'):
                with open(path, 'rb') as a, open(os.path.join(OUT, file + '.webp'), 'wb') as b:
                    b.write(a.read())
            else:
                image.convert('RGBA').save(os.path.join(OUT, file + '.webp'), quality=88, method=6)
            pictures.append({'file': file, 'place': i / (n - 1) if n > 1 else 0.6, 'surface': round(surfaces[i], 4)})
        handled = look.get('handled', name in CUPS)
        looks[name] = {'aspect': image.width / image.height, 'top': look['top'], 'base': look['base'], 'half': look['half'], 'handled': handled,
                       'height': look.get('height', 180 if handled else 236), 'opaque': look.get('opaque', name in OPAQUE), 'ground': look.get('ground') or list(GROUND[name]), 'pictures': pictures}
    save(looks)


{'mock': mock, 'app': app, 'keys': lambda _: save({})}[sys.argv[1]]((sys.argv + [''])[2])
