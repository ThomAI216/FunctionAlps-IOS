"""The row format of NutrientSkeletonData.swift: reading, writing and checking it with RDKit."""
import re, math
from rdkit import Chem
from rdkit.Chem import AllChem
from rdkit.Geometry import Point3D
from rdkit.Chem.MolStandardize import rdMolStandardize

TAUTOMERS = rdMolStandardize.TautomerEnumerator()
TAUTOMERS.SetRemoveSp3Stereo(False)
TAUTOMERS.SetRemoveBondStereo(False)

SWIFT = re.compile(r'^\s*"([a-z0-9_]+)": "([^"]+)",?\s*$')

def formula_of(m):
    count = {}
    for a in m.GetAtoms():
        if not a.GetAtomicNum(): continue
        count[a.GetSymbol()] = count.get(a.GetSymbol(), 0) + 1
        if a.GetTotalNumHs(): count['H'] = count.get('H', 0) + a.GetTotalNumHs()
    order = ['C', 'H'] + sorted(set(count) - {'C', 'H'})
    return ''.join(e + (str(count[e]) if count[e] > 1 else '') for e in order if e in count)

def rows(path):
    return {m[1]: m[2] for m in map(SWIFT.match, open(path, encoding='utf-8')) if m}

def parse(row):
    a, b, f = row.split('|')
    atoms = []
    for t in a.split():
        p = t.split(',')
        x, y = float(p[0]), float(p[1])
        if len(p) == 2: atoms.append((x, y, 'C', None, 0)); continue
        m = re.match(r'(\*|[A-Z][a-z]?)(\d?)([+-]?)$', p[2])
        atoms.append((x, y, m[1], int(m[2] or 0), {'+': 1, '-': -1, '': 0}[m[3]]))
    bonds = [(int(m[1]), m[2], int(m[3])) for m in (re.match(r'(\d+)(\D)(\d+)$', t) for t in b.split())]
    return atoms, bonds, f

def to_mol(row):
    """The drawing read back as a molecule: atoms, bonds, wedges, and the geometry of the double bonds."""
    atoms, bonds, _ = parse(row)
    m = Chem.RWMol()
    for x, y, e, h, q in atoms:
        a = Chem.Atom(0 if e == '*' else e); a.SetFormalCharge(q)
        if h is not None and e != '*': a.SetNumExplicitHs(h); a.SetNoImplicit(True)
        m.AddAtom(a)
    order = {'-': 1, ':': 2, '=': 2, '~': 2, 'w': 1, 'h': 1, '#': 3, '>': 'd'}
    for i, k, j in bonds:
        o = order[k]
        m.AddBond(i, j, Chem.BondType.DATIVE if o == 'd' else Chem.BondType.values[o])
    c = Chem.Conformer(len(atoms)); c.Set3D(False)
    for i, (x, y, *_ ) in enumerate(atoms): c.SetAtomPosition(i, Point3D(x / 100, -y / 100, 0))
    m.AddConformer(c)
    for (i, k, j), b in zip(bonds, m.GetBonds()):
        if k == 'w': b.SetBondDir(Chem.BondDir.BEGINWEDGE)
        if k == 'h': b.SetBondDir(Chem.BondDir.BEGINDASH)
    m = m.GetMol(); Chem.SanitizeMol(m)
    Chem.AssignChiralTypesFromBondDirs(m)
    # Without the wedges: one of them beside a double bond would hide which way that lies.
    for b in m.GetBonds(): b.SetBondDir(Chem.BondDir.NONE)
    Chem.DetectBondStereoChemistry(m, m.GetConformer())
    Chem.AssignStereochemistry(m, cleanIt=True, force=True)
    return m

def write(m):
    """A molecule with 2D coordinates as a row."""
    m = Chem.Mol(m); Chem.Kekulize(m, clearAromaticFlags=True)
    conf = m.GetConformer()
    lengths = sorted((conf.GetAtomPosition(b.GetBeginAtomIdx()) - conf.GetAtomPosition(b.GetEndAtomIdx())).Length() for b in m.GetBonds())
    s = 100 / lengths[len(lengths) // 2] if lengths else 100
    pts = [(conf.GetAtomPosition(i).x * s, -conf.GetAtomPosition(i).y * s) for i in range(m.GetNumAtoms())]
    ox, oy = min(p[0] for p in pts), min(p[1] for p in pts)
    pts = [(round(x - ox), round(y - oy)) for x, y in pts]
    out = []
    for a, (x, y) in zip(m.GetAtoms(), pts):
        e = '*' if a.GetAtomicNum() == 0 else a.GetSymbol()
        q = a.GetFormalCharge()
        if e == 'C' and q == 0: out.append(f'{x},{y}')
        elif e == '*': out.append(f'{x},{y},*')
        else: out.append(f'{x},{y},{e}{a.GetTotalNumHs()}' + ('+' if q > 0 else '-' if q < 0 else ''))
    Chem.WedgeMolBonds(m, conf)
    rings = m.GetRingInfo().AtomRings()
    bonds = []
    for b in m.GetBonds():
        i, j = b.GetBeginAtomIdx(), b.GetEndAtomIdx()
        k = '-'
        if b.GetBondDir() == Chem.BondDir.BEGINWEDGE: k = 'w'
        elif b.GetBondDir() == Chem.BondDir.BEGINDASH: k = 'h'
        elif b.GetBondType() == Chem.BondType.TRIPLE: k = '#'
        elif b.GetBondType() == Chem.BondType.DATIVE: k = '>'
        elif b.GetBondType() == Chem.BondType.DOUBLE:
            ax, ay = pts[j][0] - pts[i][0], pts[j][1] - pts[i][1]
            own = [r for r in rings if i in r and j in r]
            near = min(own, key=lambda r: (abs(len(r) - 6), r)) if own else [n.GetIdx() for e in (i, j) for n in m.GetAtomWithIdx(e).GetNeighbors() if n.GetIdx() not in (i, j)]
            mx, my = (pts[i][0] + pts[j][0]) / 2, (pts[i][1] + pts[j][1]) / 2
            # Which side of the bond, seen with y down: the drawing's "across" is (-ay, ax).
            side = sum((1 if v > 0 else -1) for v in ((pts[n][0] - mx) * -ay + (pts[n][1] - my) * ax for n in near) if abs(v) > 500)
            ends = [m.GetAtomWithIdx(e).GetDegree() for e in (i, j)]
            k = ':' if (1 in ends or side == 0) else '=' if side > 0 else '~'
        bonds.append(f'{i}{k}{j}')
    return ' '.join(out) + '|' + ' '.join(bonds) + '|' + formula_of(m)

def same(a, b):
    """The same molecule with the same stereochemistry; a hydrogen may sit on the other nitrogen of histidine's ring."""
    if a.GetNumAtoms() < 4: a, b = Chem.AddHs(Chem.RemoveHs(a)), Chem.AddHs(Chem.RemoveHs(b))
    a, b = Chem.Mol(a), Chem.Mol(b)
    if not any(x.GetStereo() > Chem.BondStereo.STEREOANY for x in b.GetBonds()):
        # Every double bond of it is held by a ring (B12's), so its source does not say which way it lies.
        for x in a.GetBonds(): x.SetStereo(Chem.BondStereo.STEREONONE)
    if Chem.MolToSmiles(a) == Chem.MolToSmiles(b): return True
    plain = lambda m: TAUTOMERS.Canonicalize(m)
    return a.GetNumAtoms() < 40 and Chem.MolToSmiles(plain(a)) == Chem.MolToSmiles(plain(b))
