"""collects the finished files of one fighter into the repository folder and writes the list of its clips. usage: pack.py who target_dir"""
import sys, os, json, shutil, subprocess
SET = dict(orrik=dict(dir='orrik_spider', files=['Orrik_Spider'], fps=30, head='Оррик, паучья форма', video='Orrik_Spider_demo.mp4'), rovan=dict(dir='rovan', files=['Rovan', 'Rovan_Ritual'], fps=60, head='Рован Скол', video='Rovan_demo.mp4'), apo=dict(dir='orrik', files=['Orrik'], fps=60, head='Аптекарь Оррик, человеческая форма', video='Orrik_demo.mp4'))
who, root = sys.argv[1:3]; s = SET[who]; out = f'{root}/{s["dir"]}'; os.makedirs(out, exist_ok=True); ru = json.load(open('names_ru.json'))[who]; note = json.load(open('notes_ru.json'))[who]; ref = json.load(open(f'out/{who}/{s["files"][0]}_ref.json')); L = []
for f in s['files']:
    for e in ('.glb', '.blend'): shutil.copy(f'out/{who}/{f}{e}', f'{out}/{f}{e}')
    open(f'{out}/{f}.glb.import', 'w').write(subprocess.run(['bash', 'imp.sh', f + '.glb', str(s['fps'])], capture_output=True, text=True, check=True).stdout)
shutil.copy(f'out/{who}/{s["video"]}', f'{out}/{s["video"]}'); back = {'Block_Hold': 'Block_Loop'}; n = 0
for k, c in ref['clips'].items(): q = k.removesuffix('-loop'); d = (c['frames'] if c['loop'] else c['frames'] - 1) / ref['fps']; b = back.get(q, q); L.append(f'| `{q}` | {ru[b]} | {d:.2f} | {"да" if c["loop"] else ""} | {note.get(b, "")} |'); n += 1
open(f'{out}/clips.md', 'w').write(f'# {s["head"]}: список анимаций\n\nВсего клипов: {n}. Частота {ref["fps"]} кадров в секунду, все движения на месте (In Place), время в секундах.\n\n{note["_"]}\n\n| Клип | Что это | Длина | Цикл | Важные моменты |\n|---|---|---|---|---|\n' + '\n'.join(L) + '\n')
print(out, n, 'clips', {f: f'{os.path.getsize(out + "/" + f) / 1e6:.1f} MB' for f in sorted(os.listdir(out))})
