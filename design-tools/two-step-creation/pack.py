"""Bundle the current design checkpoint without downloading or copying app assets."""
import base64
import json
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]


def uri(path, mime):
    return 'data:' + mime + ';base64,' + base64.b64encode(path.read_bytes()).decode('ascii')


def build():
    manifest = json.loads((HERE / 'assets.json').read_text(encoding='utf-8'))
    images = {
        key: uri(REPO / path, 'image/png' if path.endswith('.png') else 'image/jpeg')
        for key, path in manifest.items()
    }
    font_dir = HERE / 'fonts'
    fonts = '\n'.join(
        '@font-face{font-family:"' + p.stem + '";src:url(' + uri(p, 'font/woff')
        + ') format("woff");font-display:swap}'
        for p in sorted(font_dir.glob('*.woff'))
    )
    licenses = '\n'.join(p.stem + '\n' + p.read_text(encoding='utf-8')
                         for p in sorted(font_dir.glob('*.txt')))
    html = (HERE / 'source.html').read_text(encoding='utf-8')
    for tag, value in [
        ('/*FONTS*/', fonts),
        ('/*ASSETS*/', json.dumps(images, separators=(',', ':'))),
        ('/*LOGIC*/', (HERE / 'logic.js').read_text(encoding='utf-8')),
        ('<!--LICENSE-->', '<!--\n' + licenses.replace('--', '–') + '\n-->')
    ]:
        assert html.count(tag) == 1, tag
        html = html.replace(tag, value)
    output = HERE / 'Moments-Two-Steps.html'
    output.write_text(html, encoding='utf-8')
    print(output)


if __name__ == '__main__':
    build()
