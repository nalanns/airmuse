import { api } from "./api.js";
import { $ } from "./dom.js";
import { drawNotes } from "./draw.js";
import { fullName, songEnd } from "./music.js";
import { VoiceRecorder } from "./recorder.js";
import { audioTime, openInstrument, unlockSound } from "./sound.js";
import { addWords } from "./transcribe.js";

const LONGEST = 180;
const canvas = $("record-notes");

const lyricsOf = notes => notes.map(note => note.text ?? "").join("").trim();

export class RecordView {
  constructor({ onSaved, onError, deviceMessage }) {
    this.onSaved = onSaved;
    this.onError = onError;
    this.deviceMessage = deviceMessage;
    this.recorder = null;
    this.instrument = null;
    this.timer = 0;
    $("record-start").onclick = () => (this.recorder ? this.finish() : this.start());
    $("record-listen").onclick = () => (this.instrument ? this.silence() : this.listen());
    $("record-save").onclick = () => this.save();
    $("record-words").oninput = () => {
      this.changed = true;
      this.draw();
    };
  }

  open(song = null) {
    this.close();
    this.editing = song;
    this.changed = false;
    this.notes = song ? song.notes.map(({ midi, start, length }) => ({ midi, start, length })) : [];
    $("record-heading").textContent = song ? "Change the words" : "Record your own song";
    $("record-title").value = song?.title ?? "";
    $("record-title").disabled = song !== null;
    $("record-words").value = song ? lyricsOf(song.notes) : "";
    $("record-start").hidden = song !== null;
    this.refresh(song
      ? "Paste the words of the whole song. The game finds the part it plays."
      : "Press the button and sing, without any music.");
  }

  close() {
    clearInterval(this.timer);
    this.recorder?.cancel();
    this.recorder = null;
    this.silence();
  }

  refresh(status) {
    const found = this.notes.length > 0;
    $("record-status").textContent = status;
    $("record-start").disabled = false;
    $("record-start").textContent = found ? "Record again" : "Start recording";
    $("record-listen").hidden = !found;
    $("record-save").hidden = !found;
    this.draw();
  }

  async start() {
    this.silence();
    $("record-start").disabled = true;
    try {
      await unlockSound();
      this.recorder = await VoiceRecorder.open();
    } catch (error) {
      this.refresh(this.deviceMessage(error, "microphone"));
      return;
    }
    if ($("record").hidden) {
      this.close();
      return;
    }
    this.notes = [];
    this.refresh("");
    $("record-start").textContent = "Stop";
    const startedAt = performance.now();
    const tick = () => {
      const seconds = (performance.now() - startedAt) / 1000;
      const time = `${Math.floor(seconds / 60)}:${String(Math.floor(seconds % 60)).padStart(2, "0")}`;
      const pitch = this.recorder.pitch();
      $("record-status").textContent = `Recording ${time}  ${pitch === null ? "sing now" : fullName(Math.round(pitch))}`;
      if (seconds > LONGEST) this.finish();
    };
    this.timer = setInterval(tick, 100);
  }

  async finish() {
    clearInterval(this.timer);
    const recorder = this.recorder;
    this.recorder = null;
    $("record-start").disabled = true;
    $("record-status").textContent = "Writing down the notes…";
    try {
      this.notes = await recorder.finish();
    } catch (error) {
      this.refresh(error.message);
      return;
    }
    this.refresh(this.notes.length
      ? `${this.notes.length} notes found. Listen, then save.`
      : "No melody was heard. Sing louder and closer to the microphone.");
  }

  song() {
    if (this.editing && !this.changed) return this.editing.notes;
    return addWords(this.notes, $("record-words").value);
  }

  draw(time = null) {
    drawNotes(canvas, this.notes.length ? this.song() : [], time);
  }

  listen() {
    this.instrument = openInstrument();
    const startAt = audioTime() + 0.2;
    for (const note of this.notes) this.instrument.play(note.midi, note.length * 0.9, startAt + note.start);
    $("record-listen").textContent = "Stop listening";
    const end = songEnd(this.notes) + 0.5;
    const frame = () => {
      if (!this.instrument) return;
      const time = audioTime() - startAt;
      this.draw(time);
      if (time > end) this.silence();
      else requestAnimationFrame(frame);
    };
    frame();
  }

  silence() {
    this.instrument?.stop();
    this.instrument = null;
    $("record-listen").textContent = "Listen";
  }

  send(title) {
    const notes = this.song();
    if (!this.editing) return api.post("songs", { title, notes });
    const texts = notes.map(note => note.text ?? null);
    return api.put(`songs/${this.editing.id}/words`, { texts });
  }

  async save() {
    const title = $("record-title").value.trim();
    if (!title) {
      this.onError(new Error("Give the song a name."));
      $("record-title").focus();
      return;
    }
    $("record-save").disabled = true;
    try {
      const song = await this.send(title);
      this.close();
      this.onSaved(song);
    } catch (error) {
      this.onError(error);
    } finally {
      $("record-save").disabled = false;
    }
  }
}
