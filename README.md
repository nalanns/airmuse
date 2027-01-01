# AirMuse

A music game you play in the air. Choose a song, then play it with your hands in front of a webcam or sing it. Friends can join a live room from their phones and compete on the same song.

EE 471 final project, Nalan Sonverdi.

## What it does

| Mode | How it works |
|---|---|
| **Play** | The right hand chooses a note by its height and plays it with a pinch. Octaves change by themselves. In the harder mode the left hand chooses the octave, sharp and flat, and the screen shows when. Points depend on the right note and on timing. |
| **Sing** | The microphone listens, the browser finds the pitch of the voice, and holding each note in tune earns points. The words run along the screen. The game follows the key of the singer, and a band can play along. |
| **Live room** | Everyone scans a QR code and plays falling piano tiles in the browser of the phone, without installing anything. The ranking on the big screen changes live. |

After a song, an AI coach looks at every note, says what to fix, reads it aloud and builds a slower practice level from the hardest part. Then the player can ask it questions, by voice or in writing.

Players sign in on the computer by scanning a QR code with the camera of the phone or with the phone app. Each song has a separate ranking for Play and Sing.

## Parts

```
backend/   Django, REST API, WebSocket rooms, SQLite, MIDI import
web/       The game, plain JavaScript modules, MediaPipe and Tone.js
mobile/    Flutter app: account, QR sign-in, ranking, score history
           `lib/tiles` is the tile game of the live room, built for the browser
postman/   Postman collection that walks a player through the whole API
```

- The camera picture and the microphone sound never leave the browser. Only the result of each note is sent.
- The coach sends note results, song titles and the question of the player to the AI service, no names and no words of songs.
- Whisper writes the spoken question down inside the browser, so the voice never leaves the computer.
- The server calculates every score from the note results.
- Passwords and session tokens are stored only as hashes.
- Live rooms are kept in memory, so the server runs as one process.

### QR sign-in

1. The web page asks for a login code. It gets a public code for the QR and a secret that it keeps.
2. The phone scans the QR. The camera opens `login.html`, where the player signs in or creates an account, or the app opens the code directly. The phone approves the code.
3. The web page claims the code with its secret and gets its own session.

A code works once and expires after three minutes. A photo of the QR is useless without the secret.

## Run it on one computer

Needs Python 3.12 or newer.

```bash
sh run_local.sh
```

Open http://localhost:8000. Browsers allow the camera and the microphone only on `localhost` or on an `https` address.

### Keys for the coach

```bash
sh setup_keys.sh
```

The script asks for an NVIDIA key, takes the Azure Speech key from Mini Project 2 if it is there, writes both to `keys.env` and checks them. The file stays out of the repository. Without keys the coach gives a simple tip that is calculated on the server.

## AI coach

`backend/game/coach` holds an agent with four tools. The model decides which tools to call and in which order.

| Tool | What it gives |
| --- | --- |
| `get_performance` | hits and timing for each section of the song |
| `get_history` | the last results of the player |
| `get_ranking` | the place on the leaderboard and the gap to the next one |
| `make_practice_level` | builds a slower level from the chosen sections |

The model is Nemotron on NVIDIA NIM. `COACH_URL`, `COACH_MODEL` and `COACH_KEY` can point to any service with the same chat format. Azure Speech reads the answer aloud.

Questions to the coach go through Whisper (`onnx-community/whisper-base` from Hugging Face, run in the browser with Transformers.js). The first question downloads the model, about 100 MB, so ask one question before a demo. The agent then answers with the same tools and remembers the last four questions about that song.

The tile game on the phone has the same coach. After a song the player signs in, gets a tip about the taps, asks questions by voice or in writing and plays the practice level as tiles. Tile scores have their own mode and ranking. Azure Speech writes the spoken question down. The microphone needs `https`, so the voice button only shows on the public site.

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

The script sends the code over SSH, creates the secret key on the first run and starts the containers. Caddy gets the `https` certificate for the address by itself. Accounts and scores live in the `data` volume and survive updates. If `keys.env` exists, the script sends it to the server too.

Every push to `main` runs the tests. When they pass, semantic-release reads the commit messages, raises the version, writes `CHANGELOG.md` and publishes a release. If the repository has the variable `SITE_ADDRESS` and the secret `AZURE_SSH_KEY`, the new version is deployed.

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

Local and Azure use the same catalog. Commit the MIDI and its catalog entry together. Keep existing slugs stable to retain scores and saved lyrics.

The piano, guitar, bass and drums in `web/sounds` are single notes from the Fluid R3 GM sound library (MIT). `web/js/samples.js` plays them.

Final Haftası, Hands in the Air and Merge Conflict were written for AirMuse. The original catalog also includes public domain melodies. Check distribution rights for added tracks before publishing. `melodies.json` holds their notes, and `python manage.py build_songs` writes the MIDI files from it.

## Tests

```bash
cd backend && DJANGO_DEBUG=1 python manage.py test
cd web && node --test
cd mobile && flutter test
```

GitHub Actions runs them on every push, together with the linters and a Docker build.
