import { api, getToken } from "./api.js";
import { $, el } from "./dom.js";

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
    $("coach-ask").onclick = () => this.ask();
  }

  offer(score) {
    this.stop();
    this.score = score;
    $("coach").hidden = false;
    $("coach-ask").hidden = false;
    $("coach-ask").disabled = false;
    $("coach-text").textContent = "";
    $("coach-steps").replaceChildren();
    $("coach-practice").hidden = true;
  }

  hide() {
    this.stop();
    this.score = null;
    $("coach").hidden = true;
  }

  stop() {
    this.sound?.pause();
    this.sound = null;
  }

  async ask() {
    const { score } = this;
    $("coach-ask").disabled = true;
    $("coach-text").textContent = "The coach is looking at your song…";
    try {
      const tip = await api.post(`scores/${score}/coach`);
      if (this.score !== score) return;
      this.show(tip);
      await this.speak(tip, score);
    } catch (error) {
      if (this.score !== score) return;
      $("coach-ask").disabled = false;
      $("coach-text").textContent = "";
      this.onError(error);
    }
  }

  show(tip) {
    $("coach-ask").hidden = true;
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
