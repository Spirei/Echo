"""Regenerate Echo's 04 mark and browser icons with librsvg."""
import json
from pathlib import Path
import subprocess

root = Path(__file__).resolve().parent
web = root.parents[1] / 'BrowserExtension/WebExtension'
icon = root / 'AppIcon.icon'
orange = '#F45113'
cream = '#FFF6EB'
background = f'<rect width="1024" height="1024" fill="{orange}"/>'
key = f'''<g stroke="{cream}" stroke-linecap="round" fill="none">
  <path stroke-width="134" d="M512 184V856 M280 318L744 586 M280 586L744 318"/>
  <rect x="512" y="685" width="120" height="62" rx="14" fill="{cream}"/>
  <rect x="512" y="789" width="120" height="62" rx="14" fill="{cream}"/>
</g>'''
def svg(content):
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">{content}</svg>\n'

for folder in [root / 'layers', icon / 'Assets']:
    (folder / '1-background.svg').write_text(svg(background))
    (folder / '2-key.svg').write_text(svg(key))
config = json.loads((icon / 'icon.json').read_text())
config['fill'] = {'automatic-gradient': 'extended-srgb:0.95686,0.31765,0.07451,1.00000'}
group = config['groups'][0]
group['layers'] = [{'image-name': name + '.svg', 'name': name, 'glass': False}
                   for name in ['2-key', '1-background']]
group['shadow']['opacity'] = 0
(icon / 'icon.json').write_text(json.dumps(config, indent=2) + '\n')
rounded = background.replace('<rect ', '<rect rx="230" ') + key
for name, content in [('AppIcon', rounded), ('AppIcon-Dark', background + key),
                      ('AppIcon-Tinted', background.replace(orange, '#333333') + key),
                      ('AppIcon-macOS-grid', rounded)]:
    (root / (name + '.svg')).write_text(svg(content))
for size in (48, 96, 128):
    subprocess.run(['rsvg-convert', '-w', str(size), '-o', web / f'public/icon-{size}.png'],
                   input=svg(rounded).encode(), check=True)
(web / 'entrypoints/content/AppMark.tsx').write_text(
    'export const AppMark = (props: { size: number }) => (\n'
    '  <svg viewBox="0 0 1024 1024" width={props.size} height={props.size} aria-hidden="true">\n'
    + rounded + '\n  </svg>\n);\n')
