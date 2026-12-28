# AirMuse

A music game you play in the air. Choose a song, then play it with your hands in front of a webcam or sing it. Friends can join a live room from their phones and compete on the same song.

EE 471 final project, Nalan Sonverdi.

## What it does

| Mode | How it works |
|---|---|
| **Play** | The right hand chooses a note by its height and plays it with a pinch. Octaves change by themselves. In the harder mode the left hand chooses the octave, sharp and flat, and the screen shows when. Points depend on the right note and on timing. |
| **Sing** | The microphone listens, the browser finds the pitch of the voice, and holding each note in tune earns points. The words run along the screen. The game follows the key of the singer, and a band can play along. |
| **Live room** | Everyone scans a QR code and plays the same song at the same time on a phone. The ranking on the big screen changes live. |

Players have an account in the phone app and sign in on the computer by scanning a QR code. Each song has a separate ranking for Play and Sing.

## Parts

```
backend/   Django, REST API, WebSocket rooms, SQLite, MIDI import
web/       The game, plain JavaScript modules, MediaPipe and Tone.js
mobile/    Flutter app: account, QR sign-in, ranking, score history
```

- The camera picture and the microphone sound never leave the browser. Only the result of each note is sent.
- The server calculates every score from the note results.
- Passwords and session tokens are stored only as hashes.
- Live rooms are kept in memory, so the server runs as one process.

### QR sign-in

1. The web page asks for a login code. It gets a public code for the QR and a secret that it keeps.
2. The signed-in phone scans the QR and approves the code.
3. The web page claims the code with its secret and gets its own session.

A code works once and expires after three minutes. A photo of the QR is useless without the secret.

## Run it on one computer

Needs Python 3.12 or newer.

```bash
sh run_local.sh
```

Open http://localhost:8000. Browsers allow the camera and the microphone only on `localhost` or on an `https` address.

## Phone app

```bash
cd mobile
flutter run --release
```

Scan the QR code on the computer. The code also tells the app the address of the server.

## Deploy

On a server with Docker, a public address and open ports 80 and 443:

```bash
sh deploy.sh airmuse.example.com ~/path/to/key.pem
```

The script sends the code over SSH, creates the secret key on the first run and starts the containers. Caddy gets the `https` certificate for the address by itself. Accounts and scores live in the `data` volume and survive updates.

## Songs

Songs are MIDI files in `backend/songs`, listed in `songs.json`. To add one, put the file there, add an entry and run `python manage.py load_songs`. The import chooses the melody track, keeps one voice, moves it into the three playable octaves and reads the words from the lyric events of the file. The other tracks become the band that plays along. Karaoke files (`.kar`) work too. These settings in the entry are optional:

| Setting | Meaning |
| --- | --- |
| `voices` | melody as a list of `[track, channel]` pairs |
| `from`, `to` | part of the file to use, in seconds |
| `lowest` | ignore melody notes below this MIDI number |
| `octaves` | move the melody up or down |
| `sing` | `false` when the file has no voice part |
| `free_pitch` | `true` for files with words but no melody: Sing scores the rhythm only |

For songs that should stay on one computer, put MIDI or karaoke files in a `my_songs` folder next to `backend`. `run_local.sh` loads them. A `songs.json` in that folder can hold the same settings, with the file names as keys. The words can be pasted in the browser with **Add the words**; the game finds the part of the song it plays. The folder is not part of the repository or of a deploy.

Players can also record a song with their voice. The browser writes down the notes (`web/js/transcribe.js`) and the server keeps them, not the recording.

Final Haftası, Hands in the Air and Merge Conflict were written for AirMuse. All other bundled melodies and words are in the public domain. `melodies.json` holds their notes, and `python manage.py build_songs` writes the MIDI files from it.

## Hand model

A small PyTorch network reads the 21 points of a hand and names one of 12 signs: open, fist, pinch, and the nine finger signs for octave, sharp and flat. Without a trained model the game falls back to fixed rules.

1. Run the game locally and open `/collect.html`. The page records each sign with the right hand, with the left hand, and once more for the test. It saves the points, no pictures, in `ml/data`.
2. `pip install -r ml/requirements.txt`
3. `python ml/search.py` tries settings with Optuna. Each setting learns from one hand and is checked on the other.
4. `python ml/compare.py` tests the rules, the first network and the tuned network on the third round, writes `ml/results.json` and puts the tuned network in `web/js/hand-model.json`.

Results on signs and pinches that the networks did not see in training. The networks are trained five times and the numbers are averages. All data so far comes from one person.

| | Pinch or not | Octave signs | Quick pinches found |
|---|---|---|---|
| Fixed rules | 74% | 100% | 10 of 12 |
| First network | 87% | 82% | 0 of 12 |
| Tuned with Optuna | 100% | 100% | 12 of 12 |

## Tests

```bash
cd backend && DJANGO_DEBUG=1 python manage.py test
cd web && node --test
cd mobile && flutter test
```

GitHub Actions runs them on every push, together with the linters and a Docker build.
