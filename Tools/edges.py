"""Extract Fotufilm edge geometry and CC BY-SA 4.0 profile fields from revision a3ab6107."""
import sys,json
from pathlib import Path
root=Path(sys.argv[1])/'Sources'/'FotufilmCore'
out=Path(__file__).resolve().parents[1]
data={}
for file in sorted((root/'Stocks').glob('*.json')):
 if file.name.startswith('example-'):continue
 d=json.loads(file.read_text())
 data[d['id']]={'marks':d.get('edgePrinting',[]),'notch':d.get('sheetFilmNotchCode')}
(out/'Resources'/'Edges.json').write_text(json.dumps(data,ensure_ascii=False,indent=2))
source=(root/'PrintFrame.swift').read_text().splitlines()
(out/'Sources'/'FilmGeometry.swift').write_text('// Adapted from Fotufilm, MUAStudio Inc. Apache-2.0. Extracted geometry, marks and DX code from PrintFrame.swift, lines 163–680.\nimport Foundation\n'+'\n'.join(source[162:680])+'\n')
