"""Keeps FunctionAlps/Sources/Core/Nutrition/NutrientSkeletonData.swift true to structures.tsv.

    pip install rdkit
    python3 tools/molecules/build.py          # checks every drawing against its SMILES and its formula
    python3 tools/molecules/build.py --write  # also lays out the ones the Swift file does not hold yet

A drawing is read back atom by atom and wedge by wedge, and compared with the published molecule. To redraw one, delete its row.
B12 was laid out by relaxation around a flat corrin ring: RDKit's own drawing of it is tangled. Do not delete that row lightly.
"""
import re, sys, pathlib
from rdkit.Chem import rdDepictor
from skeleton import *

HERE = pathlib.Path(__file__).parent
SWIFT_FILE = HERE.parents[1] / 'FunctionAlps/Sources/Core/Nutrition/NutrientSkeletonData.swift'

def main():
    have = rows(SWIFT_FILE)
    table = [l.rstrip('\n').split('\t') for l in open(HERE / 'structures.tsv', encoding='utf-8')][1:]
    wrong = 0
    for key, name, formula, source, smiles in table:
        molecule = Chem.MolFromSmiles(smiles)
        plain = re.sub(r'[+-]\d*$', '', formula)
        counted = formula_of(molecule)
        if counted != plain: wrong += 1; print('FORMULA', key, formula, counted)
        if key not in have:
            rdDepictor.SetPreferCoordGen(False)
            rdDepictor.Compute2DCoords(molecule, canonOrient=True)
            rdDepictor.StraightenDepiction(molecule)
            have[key] = write(molecule)
            print('laid out', key)
        drawn = to_mol(have[key])
        if not same(drawn, Chem.MolFromSmiles(smiles)): wrong += 1; print('NOT THE SAME', key, Chem.MolToSmiles(drawn), smiles)
        if have[key].split('|')[2].rstrip('+') != plain or formula_of(drawn) != plain: wrong += 1; print('ROW FORMULA', key)
    for key in set(have) - {t[0] for t in table}: wrong += 1; print('NO SOURCE', key)
    if '--write' in sys.argv and not wrong:
        text = SWIFT_FILE.read_text(encoding='utf-8')
        head = text[:text.index('[\n') + 2]
        SWIFT_FILE.write_text(head + ''.join(f'        "{k}": "{have[k]}",\n' for k in sorted(have)) + '    ]\n}\n', encoding='utf-8')
    print(len(table), 'structures,', wrong, 'wrong')
    return 1 if wrong else 0

if __name__ == '__main__': sys.exit(main())
