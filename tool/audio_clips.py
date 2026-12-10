"""Copies the existing Android app's recorded prompts into assets/audio.

  python tool/audio_clips.py D:/projects/nsimbi-android/app/src/main/res/raw

Clips listed in CLIPS are copied; 32-bit float WAVs (which some Android phones
cannot play) become 16-bit PCM WAVs. Writes lib/audio/clips.dart.
"""
import array, os, struct, sys

# App prompt -> (English, Luganda, Swahili) file names in res/raw, without
# extension. None: no right recording in that language; the app falls back to
# English for Luganda and Swahili, and says nothing if English is None too.
CLIPS = {
    # sign-in
    'login_username': ('username', 'username_luganda', 'username_swahili'),
    'login_password': ('your_password', 'password_luganda', 'password_swahili'),
    # after sign-in and home
    'welcome': ('welcome', None, 'login_audio_swahili'),
    'services': ('services', 'services_luganda', 'services_swahili'),
    'loan_payment': ('loan_payment', None, 'loan_payment_swahili'),
    # consent
    'consent_info': ('data_consent_info', None, None),
    'consent_collect': ('consent_inform', None, 'consent_inform_swahili'),
    'consent_checkbox': ('consent_checkbox', None, None),
    'consent_agree': ('agree_btn', None, None),
    'consent_cancel': ('cancelled_btn', None, None),
    # sign-up, by the server's field names
    'register': ('registration_form', None, 'create_account_swahili'),
    'fname': ('first_name', 'fname_luganda', 'first_name_swahili'),
    'lname': ('last_name', 'lname_luganda', 'last_name_swahili'),
    'username': ('username', 'username_luganda', 'username_swahili'),
    'gender': ('gender', None, 'gender_swahili'),
    'dob': ('dob', 'dob_luganda', 'dob_swahili'),
    'phone': ('your_phone', 'phone_luganda', 'your_phone_swahili'),
    'email': ('your_email', 'email_luganda', 'your_email_swahili'),
    'business_name': ('business_name', 'b_name_luganda', None),
    'business_type': ('business_sector', 'b_sector_luganda', None),
    'location': ('village', 'village_luganda', None),
    'district': ('district', 'district_luganda', None),
    'business_period': (None, 'b_period_luganda', None),
    'amount_last': ('last_week', 'last_week_luganda', None),
    'amount_this': (None, 'this_week_luganda', None),
    'nok_name': ('nok_name', 'nok_luganda', None),
    'nok_tel': ('nok_phone', 'nok_phone_luganda', None),
    'nok_rel': ('nok_rel', 'nok_rel_luganda', None),
    'nin': ('your_id', 'nin_luganda', None),
    'image_url': ('profile_image', 'profile_img_luganda', None),
    'license': ('license_certificate', 'cert_luganda', None),
    'id_front': ('front_id', 'id_front_luganda', None),
    'id_back': ('back_id', 'id_back_luganda', None),
    'password': ('your_password', 'password_luganda', 'password_swahili'),
    'confirm': ('confirm_password', 'password_luganda', None),
}


def wav_to_pcm16(src, dst):
    data = open(src, 'rb').read()
    assert data[:4] == b'RIFF' and data[8:12] == b'WAVE', src
    pos, fmt, samples = 12, None, None
    while pos + 8 <= len(data):
        cid, size = data[pos:pos + 4], struct.unpack('<I', data[pos + 4:pos + 8])[0]
        body = data[pos + 8:pos + 8 + size]
        if cid == b'fmt ':
            fmt = struct.unpack('<HHIIHH', body[:16])
        elif cid == b'data':
            samples = body
        pos += 8 + size + (size & 1)
    tag, channels, rate, _, _, bits = fmt
    if tag == 1 and bits == 16:
        open(dst, 'wb').write(data)
        return
    assert tag == 3 and bits == 32, (src, fmt)
    floats = array.array('f', samples[: len(samples) // 4 * 4])
    pcm = array.array('h', (max(-32768, min(32767, int(round(f * 32767)))) for f in floats))
    raw = pcm.tobytes()
    header = b'RIFF' + struct.pack('<I', 36 + len(raw)) + b'WAVE'
    header += b'fmt ' + struct.pack('<IHHIIHH', 16, 1, channels, rate, rate * channels * 2, channels * 2, 16)
    header += b'data' + struct.pack('<I', len(raw))
    open(dst, 'wb').write(header + raw)


def main(raw_dir):
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out = os.path.join(root, 'assets', 'audio')
    os.makedirs(out, exist_ok=True)
    files = {os.path.splitext(f)[0]: f for f in os.listdir(raw_dir)}
    used = {}
    for names in CLIPS.values():
        for n in names:
            if n is None or n in used:
                continue
            src = files[n]
            dst = src
            head = open(os.path.join(raw_dir, src), 'rb').read(3)
            is_mp3 = head == b'ID3' or (head[0] == 0xFF and head[1] & 0xE0 == 0xE0)
            if is_mp3:
                # Several Swahili clips are MP3s named .wav: give them their real type.
                dst = os.path.splitext(src)[0] + '.mp3'
            if src.endswith('.wav') and not is_mp3:
                wav_to_pcm16(os.path.join(raw_dir, src), os.path.join(out, dst))
            else:
                open(os.path.join(out, dst), 'wb').write(open(os.path.join(raw_dir, src), 'rb').read())
            used[n] = dst
    lines = [
        '// Generated by tool/audio_clips.py from the existing app\'s res/raw. Do not edit.',
        '',
        '/// Prompt -> asset under assets/audio, per language code (en, lg, sw).',
        'const recordedClips = <String, Map<String, String>>{',
    ]
    for key, names in CLIPS.items():
        parts = [f"'{code}': '{used[n]}'" for code, n in zip(('en', 'lg', 'sw'), names) if n]
        lines.append(f"  '{key}': {{{', '.join(parts)}}},")
    lines.append('};')
    os.makedirs(os.path.join(root, 'lib', 'audio'), exist_ok=True)
    open(os.path.join(root, 'lib', 'audio', 'clips.dart'), 'w', encoding='utf-8', newline='\n').write('\n'.join(lines) + '\n')
    total = sum(os.path.getsize(os.path.join(out, f)) for f in os.listdir(out))
    print(f'{len(used)} clips, {total // 1024} KB')


if __name__ == '__main__':
    main(sys.argv[1])
