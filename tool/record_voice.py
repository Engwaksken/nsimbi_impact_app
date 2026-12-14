"""Records what the voice guide says in Luganda and Kiswahili, in a woman's
voice, with Sunbird AI's text to speech (https://docs.sunbird.ai).

    pip install lameenc
    python tool/record_voice.py                 make what is missing or changed
    python tool/record_voice.py --only welcome  just these prompts (to listen first)
    python tool/record_voice.py --voice lg=Nakato   another woman (redoes that language)
    python tool/record_voice.py --voice lg=Nakato --only welcome
                                                just a sample of her, in build/voice_samples
    python tool/record_voice.py --again done    make these prompts again
    python tool/record_voice.py --export ../nsimbi-loans/includes/voice_prompts.json
                                                write the words for the website, where an
                                                admin records them (System > App Voices)

The words come from docs/translations.csv; run tool/translations.dart first if
it changed. Files go to assets/audio and are listed in lib/audio/recordings.dart.
Only the prompts' own text is sent, nothing about members.

The access token is read from the SUNBIRD_TOKEN variable, or from the file
.sunbird_token in your home folder. Never put it in this repository.
"""
import argparse, array, csv, hashlib, io, json, os, re, sys, time, urllib.error, urllib.request, wave
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
AUDIO = ROOT / 'assets/audio'
LIST = ROOT / 'lib/audio/recordings.dart'
URL = os.environ.get('SUNBIRD_URL', 'https://api.sunbird.ai') + '/tasks/audio/speech'
LANGS = {'lg': ('lug', 'luganda', 'Namuli'), 'sw': ('swa', 'swahili', 'Rehema')}
# Women only, from https://docs.sunbird.ai/guides/text-to-speech
WOMEN = {'lg': {'Namuli', 'Nakato', 'Babirye', 'Nalukwago'}, 'sw': {'Rehema'}}


def prompts():
    src = (ROOT / 'lib/audio/prompts.dart').read_text('utf-8')
    found = re.findall(r"'(\w+)':\s*spoken\(\s*(?:'((?:[^'\\]|\\.)*)'|\"([^\"]*)\")", src)
    return {k: (a or b).replace("\\'", "'") for k, a, b in found}


def token():
    t = os.environ.get('SUNBIRD_TOKEN', '')
    f = Path.home() / '.sunbird_token'
    if not t and f.exists():
        t = f.read_text('utf-8-sig')
    if not t.strip():
        sys.exit(f'No access token. Put it in {f} (see the top of this file).')
    return t.strip()


def synthesize(text, code, voice, tok):
    body = json.dumps({'text': text.replace('’', "'"), 'voice': voice, 'language': code, 'response_mode': 'stream', 'seed': 7}).encode()
    req = urllib.request.Request(URL, body, {'Authorization': f'Bearer {tok}', 'Content-Type': 'application/json', 'User-Agent': 'voice-recorder/1.0'})
    for attempt in range(4):
        try:
            with urllib.request.urlopen(req, timeout=300) as r:
                return r.read()
        except urllib.error.HTTPError as e:
            if e.code in (401, 403):
                sys.exit('Sunbird refused the access token. Get a new one and try again.')
            if e.code not in (429, 500, 502, 503, 504) or attempt == 3:
                sys.exit(f'Sunbird answered {e.code}: {e.read()[:300]}')
        except (urllib.error.URLError, TimeoutError) as e:
            if attempt == 3:
                sys.exit(f'Could not reach Sunbird: {e}')
        time.sleep(10 * (attempt + 1))


def finish(wav):
    """Trims the silence at the ends and evens the loudness. (samples, rate)"""
    with wave.open(io.BytesIO(wav)) as w:
        if w.getsampwidth() != 2 or w.getnchannels() != 1:
            raise ValueError('expected 16-bit mono')
        rate, a = w.getframerate(), array.array('h', w.readframes(-1))
    peak = max(map(abs, a), default=0)
    if peak < 500:
        raise ValueError('silent')
    loud = [i for i, v in enumerate(a) if abs(v) > peak * 0.02]
    pad = rate // 8
    a = a[max(0, loud[0] - pad):loud[-1] + pad]
    gain = 29000 / peak
    return array.array('h', (int(v * gain) for v in a)), rate


def to_mp3(samples, rate):
    import lameenc
    e = lameenc.Encoder()
    e.set_bit_rate(48)
    e.set_in_sample_rate(rate)
    e.set_channels(1)
    e.set_quality(2)
    e.silence()
    return bytes(e.encode(samples.tobytes()) + e.flush())


def dart(s):
    return "'" + s.replace('\\', '\\\\').replace("'", "\\'").replace('$', '\\$') + "'"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--only', nargs='+', default=[])
    ap.add_argument('--again', nargs='+', default=[])
    ap.add_argument('--voice', nargs='+', default=[])
    ap.add_argument('--export')
    args = ap.parse_args()
    if args.export:
        with open(ROOT / 'docs/translations.csv', encoding='utf-8-sig', newline='') as f:
            rows = {r['english']: r for r in csv.DictReader(f)}
        words = {k: {'en': e, **{l: rows[e][c].strip() for l, (_, c, _) in LANGS.items()}} for k, e in prompts().items()}
        Path(args.export).write_text(json.dumps(words, ensure_ascii=False, indent=1) + '\n', 'utf-8', newline='\n')
        print(f'{len(words)} prompts written to {args.export}')
        return
    voices = {l: v[2] for l, v in LANGS.items()}
    # Keep the voice the recordings already have unless another is asked for.
    old = LIST.read_text('utf-8') if LIST.exists() else ''
    for l, v in re.findall(r'^// voice (\w+)=(\w+)$', old, re.M):
        voices[l] = v
    for pair in args.voice:
        l, _, v = pair.partition('=')
        if v not in WOMEN.get(l, ()):
            sys.exit(f'{pair}: choose lg= or sw= one of {WOMEN}')
        voices[l] = v
    en = prompts()
    unknown = set(args.only + args.again) - set(en)
    if unknown:
        sys.exit(f'No such prompt: {", ".join(sorted(unknown))}')
    with open(ROOT / 'docs/translations.csv', encoding='utf-8-sig', newline='') as f:
        rows = {r['english']: r for r in csv.DictReader(f)}
    tok, odd, made = None, [], 0
    done = {l: {} for l in LANGS}
    sampling = bool(args.voice and args.only)
    folder = ROOT / 'build/voice_samples' if sampling else AUDIO
    folder.mkdir(parents=True, exist_ok=True)
    wanted = set(args.only or args.again or en)
    for lang, (code, column, _) in LANGS.items():
        for key, english in en.items():
            text = rows[english][column].strip()
            if not text:
                continue
            # The name changes with the words and the voice, so an old file is never reused.
            tag = hashlib.sha1(f'{voices[lang]}|{text}'.encode()).hexdigest()[:6]
            path = folder / (f'{lang}_{key}_{voices[lang]}.mp3' if sampling else f'{lang}_{key}_{tag}.mp3')
            if key in wanted and (not path.exists() or key in args.again):
                tok = tok or token()
                try:
                    samples, rate = finish(synthesize(text, code, voices[lang], tok))
                except (ValueError, wave.Error, EOFError) as e:
                    odd.append(f'{lang} {key}: not saved, {e}')
                    continue
                seconds = len(samples) / rate
                # Speech is about 8 to 22 letters a second: outside that, words were dropped or repeated.
                if not 6 <= len(text) / seconds <= 26:
                    odd.append(f'{lang} {key}: {seconds:.1f}s for {len(text)} letters, listen to it')
                path.write_bytes(to_mp3(samples, rate))
                made += 1
                print(f'{path.name}  {seconds:.1f}s', flush=True)
            if path.exists():
                done[lang][text] = path.name
    if sampling:
        print('\n'.join([f'{made} samples in {folder}', *odd]))
        return
    keep = {n for d in done.values() for n in d.values()}
    for f in AUDIO.glob('*.mp3'):
        if re.fullmatch(r'(lg|sw)_\w+_[0-9a-f]{6}\.mp3', f.name) and f.name not in keep:
            f.unlink()
    out = ['// Written by tool/record_voice.py. Do not edit by hand.']
    out += [f'// voice {l}={v}' for l, v in voices.items() if done[l]]
    out += ["import '../l10n/l10n.dart';", '', "/// A woman's voice for each language: the translated words -> file under", '/// assets/audio.',
            'const recordings = <AppLanguage, Map<String, String>>{']
    for l, d in done.items():
        if d:
            out += [f'  AppLanguage.{l}: {{'] + [f'    {dart(t)}: {dart(n)},' for t, n in d.items()] + ['  },']
    LIST.write_text('\n'.join(out + ['};', '']), 'utf-8', newline='\n')
    print(f'{made} made. ' + ', '.join(f'{l}: {len(d)} of {len(en)}' for l, d in done.items()))
    if odd:
        print('Check these:\n  ' + '\n  '.join(odd))


if __name__ == '__main__':
    main()
