"""Actual foreground/background pairs; nominal color contrast, not a cloud-test emulator."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'artifacts/checks'
OUT.mkdir(parents=True, exist_ok=True)


def rgb(value):
    value = value.removeprefix('#')
    assert len(value) == 6, 'Content colors must be opaque: ' + value
    return [int(value[i:i + 2], 16) / 255 for i in (0, 2, 4)]


def luminance(color):
    linear = [v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4 for v in color]
    return sum(v * w for v, w in zip(linear, (.2126, .7152, .0722)))


rows = []
for mode in ('base', 'dark'):
    path = ROOT / 'entry/src/main/resources' / mode / 'element/color.json'
    colors = {c['name']: c['value'] for c in json.loads(path.read_text(encoding='utf-8'))['color']}

    def measure(scenario, foreground, background, content='text'):
        fg, bg = colors.get(foreground, foreground), colors.get(background, background)
        low, high = sorted((luminance(rgb(fg)), luminance(rgb(bg))))
        contrast = (high + .05) / (low + .05)
        rows.append(dict(theme=mode, scenario=scenario, foreground=fg, background=bg,
                         content=content, ratio=round(contrast, 4),
                         required=4.5 if content == 'text' else 3,
                         design_target=7, passed=contrast > 7))

    for bg in ('page_bg', 'card_bg', 'badge_bg'):
        for fg in ('text_primary', 'text_secondary', 'text_tertiary'):
            measure(f'{fg} / {bg}', fg, bg)
    for fg, bg in (('accent', 'accent_soft'), ('success_text', 'success_bg'),
                   ('warning_text', 'warning_bg'), ('danger_text', 'danger_bg'),
                   ('neutral_text', 'neutral_bg')):
        measure(f'event type, change and status badge: {fg}', fg, bg)
    for bg in ('card_bg', 'page_bg'):
        measure('selected tabs, calendar today, sheet selection, widget', 'accent', bg)
        measure('unselected navigation and calendar icons', 'text_tertiary', bg, 'icon')
    measure('primary button', '#FFFFFF', 'accent_fill')
    for bg in ('accent_soft', 'page_bg', 'card_bg'):
        measure('selected date, all dates, past dates, month day / ' + bg, 'accent', bg)
    measure('today event count', 'text_tertiary', 'accent_soft')
    measure('acknowledge favorite change', 'accent', 'danger_bg')
    measure('favorite star', 'favorite', 'card_bg', 'icon')
    measure('search input text', 'text_primary', 'card_bg')
    measure('search placeholder', 'text_secondary', 'card_bg')
    measure('search and clear icons', 'text_secondary', 'card_bg', 'icon')
    measure('search caret', 'accent', 'card_bg', 'icon')
    measure('participant company', 'text_primary', 'card_bg')
    measure('participant stand, job count and description', 'text_secondary', 'card_bg')
    measure('participant show more button', 'accent', 'accent_soft')
    measure('note placeholder', 'text_tertiary', 'page_bg')
    measure('note input', 'text_primary', 'page_bg')
    measure('refresh while busy (no disabled opacity)', '#FFFFFF', 'accent_fill')
    measure('privacy while opening (no disabled opacity)', 'accent', 'accent_soft')
    measure('calendar while writing (no disabled opacity)', 'text_secondary', 'card_bg')
    measure('loading icon', 'accent', 'page_bg', 'icon')

(OUT / 'results.json').write_text(json.dumps(rows, ensure_ascii=False, indent=2), encoding='utf-8')
for row in rows:
    if not row['passed']:
        print('FAIL', row)
assert all(row['passed'] for row in rows), 'Contrast design target failed'
print(f"PASS: {len(rows)} light/dark pairs; minimum {min(r['ratio'] for r in rows):.2f}:1; target >7:1")
