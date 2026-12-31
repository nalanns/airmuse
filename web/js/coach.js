import { api, getToken } from "./api.js";
import { $, el } from "./dom.js";
import { VoiceQuestion, writeQuestion } from "./question.js";

const STEPS = {
  get_performance: "looked at your notes",
  get_history: "compared your last songs",
  get_ranking: "checked the ranking",
  make_practice_level: "built a practice level"
};

export class Coach {
  constructor({ onPractice, onError }) {
    this.onPractice = onPractice;
    this.onError = onError;
    this.score = null;
    this.sound = null;
    this.voice = null;
    $("coach-ask").onclick = () => this.ask(`scores/${this.score}/coach`);
    $("coach-voice").onclick = () => (this.voice ? this.finishVoice() : this.startVoice());
    $("coach-question").onsubmit = event => {
      event.preventDefault();
      const question = $("coach-words").value.trim();
      if (question) this.askQuestion(question);
    };
  }

  offer(score) {
    this.stop();
    this.score = score;
    $("coach").hidden = false;
    $("coach-ask").hidden = false;
    $("coach-text").textContent = "";
    $("coach-steps").replaceChildren();
    $("coach-practice").hidden = true;
    $("coach-question").hidden = true;
    $("coach-said").hidden = true;
    $("coach-words").value = "";
    this.busy(false);
  }

  busy(on) {
    for (const id of ["coach-ask", "coach-voice", "coach-words", "coach-send"]) $(id).disabled = on;
  }

  hide() {
    this.stop();
    this.score = null;
    $("coach").hidden = true;
  }

  stop() {
    this.sound?.pause();
    this.sound = null;
    this.voice?.cancel();
    this.showVoice(null);
  }

  showVoice(voice) {
    this.voice = voice;
    $("coach-voice").classList.toggle("on", Boolean(voice));
    $("coach-voice").textContent = voice ? "Stop and ask" : "Ask with your voice";
  }

  async startVoice() {
    this.stop();
    const { score } = this;
    try {
      const voice = await VoiceQuestion.open(() => this.finishVoice());
      if (this.score !== score) return voice.cancel();
      this.showVoice(voice);
      $("coach-text").textContent = "Listening. Ask in English.";
    } catch {
      this.onError(new Error("The microphone could not start. Allow it, or type the question."));
    }
  }

  async finishVoice() {
    const { score, voice } = this;
    if (!voice) return;
    this.showVoice(null);
    this.busy(true);
    const say = text => { if (this.score === score) $("coach-text").textContent = text; };
    try {
      say("Whisper is writing your question…");
      const question = await writeQuestion(await voice.finish(), say);
      if (this.score !== score) return;
      if (question) return this.askQuestion(question);
      say("I heard no question. Try again, a bit louder.");
    } catch (error) {
      say("");
      if (this.score === score) this.onError(error);
    }
    this.busy(false);
  }

  askQuestion(question) {
    this.stop();
    $("coach-words").value = question;
    return this.ask(`scores/${this.score}/questions`, { question });
  }

  async ask(path, body) {
    const { score } = this;
    this.busy(true);
    $("coach-text").textContent = body ? "The coach is thinking…" : "The coach is looking at your song…";
    try {
      const tip = await api.post(path, body);
      if (this.score !== score) return;
      this.busy(false);
      this.show(tip);
      await this.speak(tip, score);
    } catch (error) {
      if (this.score !== score) return;
      this.busy(false);
      $("coach-text").textContent = "";
      this.onError(error);
    }
  }

  show(tip) {
    $("coach-ask").hidden = true;
    $("coach-question").hidden = !tip.by_agent;
    $("coach-words").value = "";
    $("coach-said").hidden = !tip.question;
    $("coach-said").textContent = `You asked: ${tip.question}`;
    $("coach-text").textContent = tip.text;
    const steps = tip.by_agent ? [...new Set(tip.steps)].map(step => STEPS[step]) : ["the AI is not connected, this is a simple tip"];
    $("coach-steps").replaceChildren(...steps.map(text => el("li", { textContent: text })));
    $("coach-practice").hidden = !tip.practice;
    $("coach-practice").onclick = () => {
      this.hide();
      this.onPractice(tip.practice);
    };
  }

  async speak(tip, score) {
    const response = await fetch(`/api/coach/${tip.id}/voice`, { headers: { Authorization: `Bearer ${getToken()}` } })
      .catch(() => null);
    if (!response?.ok || this.score !== score) return;
    this.sound = new Audio(URL.createObjectURL(await response.blob()));
    await this.sound.play().catch(() => null);
  }
}
