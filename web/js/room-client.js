const RETRY_MS = 1000;
const PINGS = 5;

export class RoomClient {
  constructor(first, handlers) {
    this.first = first;
    this.handlers = handlers;
    this.key = first.type === "resume" ? first.key : null;
    this.code = first.code ?? null;
    this.playerId = null;
    this.offset = 0;
    this.bestTrip = Infinity;
    this.closed = false;
    this.connect();
  }

  connect() {
    const scheme = location.protocol === "https:" ? "wss" : "ws";
    this.socket = new WebSocket(`${scheme}://${location.host}/ws/room`);
    this.socket.onopen = () => {
      this.bestTrip = Infinity;
      for (let i = 0; i < PINGS; i++) setTimeout(() => this.ping(), i * 150);
      this.send(this.key ? { type: "resume", code: this.code, key: this.key } : this.first);
      this.handlers.online?.(true);
    };
    this.socket.onmessage = event => this.receive(JSON.parse(event.data));
    this.socket.onclose = () => {
      if (this.closed) return;
      this.handlers.online?.(false);
      if (this.key) setTimeout(() => this.connect(), RETRY_MS);
      else this.handlers.error?.("Cannot reach the room. Try again.");
    };
  }

  send(message) {
    if (this.socket.readyState === WebSocket.OPEN) this.socket.send(JSON.stringify(message));
  }

  ping() {
    this.send({ type: "ping", t: performance.now() });
  }

  receive(message) {
    if (message.type === "pong") {
      const now = performance.now();
      const trip = now - message.t;
      if (trip < this.bestTrip) {
        this.bestTrip = trip;
        this.offset = message.now - (message.t + trip / 2) / 1000;
      }
      return;
    }
    if (message.type === "created" || message.type === "joined") {
      this.key = message.key;
      this.playerId = message.player_id;
    }
    if (message.type === "state") this.code = message.code;
    this.handlers[message.type]?.(message.type === "error" ? message.detail : message);
  }

  clockFor(startAt) {
    return milliseconds => milliseconds / 1000 + this.offset - startAt;
  }

  close() {
    this.closed = true;
    this.socket.close();
  }
}
