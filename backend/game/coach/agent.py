import json
import logging
import re
import urllib.error
import urllib.request

from django.conf import settings

from ..models import Mode
from .sections import analyze, weakest
from .tools import Toolbox, schemas

log = logging.getLogger(__name__)
STEPS = 8
TIMEOUT = 30
LONGEST_TIP = 420
GOOD = 95
MEMORY = 4
BUILT = re.compile(r"\b(built|made|created|prepared|set up|put together|ready|waiting)\b", re.I)
PRACTICE = re.compile(r"\b(practice|slower)\b", re.I)
REMINDER = (
    "You did not build a practice level yet. Call make_practice_level now with whole numbers for "
    "the sections and a number for the speed, or answer again without mentioning one."
)
INSTRUCTIONS = """You are the coach of AirMuse, a music game. In "play" mode the player pinches \
notes in the air with one hand. In "sing" mode the player sings. In "tiles" mode the player taps \
falling tiles in four columns on a phone: say "tap" and "tile", and never mention pinching, \
hands in the air or singing. Every missed tile and every wrong tap costs 25 points. \
A song has numbered sections.
First call get_performance. You may call get_history and get_ranking. If a section is below \
90 percent, call make_practice_level once for the weakest section, slower when the result is weak. \
If the song is already a practice level with more than 80 percent, build nothing and send \
the player back to the full song.
Then answer the player in at most three short, friendly sentences of plain English: \
one thing that went well, the one thing to fix and how, and the practice level if you built one. \
Use only numbers that the tools gave you. Name a section by its start, like "the part at 0:38". \
Never write section numbers. \
A positive average_timing_ms means late, a negative one means early. \
Write no lists, no emoji and no markdown."""
ANSWERS = """Now the player asks a question about this song. Look at the tools first when the \
answer needs a number. Build a practice level only if the player asks for one. Answer in at most \
three short sentences of plain English, with the same rules. If the question is not about \
AirMuse, music or practising, say kindly that you can only help with the game."""


class CoachError(Exception):
    pass


def ask(messages):
    body = {
        "model": settings.COACH_MODEL,
        "messages": messages,
        "tools": schemas(),
        "tool_choice": "auto",
        "temperature": 0.4,
        "max_tokens": 700,
    }
    if "nvidia" in settings.COACH_URL:
        body["chat_template_kwargs"] = {"enable_thinking": False}
    request = urllib.request.Request(
        f"{settings.COACH_URL}/chat/completions",
        data=json.dumps(body).encode(),
        headers={
            "Authorization": f"Bearer {settings.COACH_KEY}",
            "Content-Type": "application/json",
            "Accept": "application/json",
        },
    )
    try:
        with urllib.request.urlopen(request, timeout=TIMEOUT) as response:
            return json.load(response)["choices"][0]["message"]
    except urllib.error.HTTPError as error:
        detail = error.read(300).decode(errors="replace")
        raise CoachError(f"The AI service answered {error.code}: {detail}") from error
    except (OSError, ValueError, KeyError, IndexError) as error:
        raise CoachError(f"The AI service could not be used: {error}") from error


def clean(text):
    text = re.sub(r"<think>.*?</think>", "", text or "", flags=re.DOTALL)
    text = re.sub(r"[*_#`]+", "", text)
    text = " ".join(text.split())
    if len(text) <= LONGEST_TIP:
        return text
    cut = text[:LONGEST_TIP]
    return cut[: cut.rfind(".") + 1] or cut


def split_claims(text):
    sentences = re.split(r"(?<=[.!?])\s+", text)
    false = [part for part in sentences if BUILT.search(part) and PRACTICE.search(part)]
    return " ".join(part for part in sentences if part not in false), bool(false)


def read_arguments(call):
    try:
        arguments = json.loads(call["function"].get("arguments") or "{}")
    except ValueError:
        return {}
    return arguments if isinstance(arguments, dict) else {}


def start_messages(score, question):
    first = "I just finished a song. How did I do?"
    if not question:
        return [{"role": "system", "content": INSTRUCTIONS}, {"role": "user", "content": first}]
    messages = [{"role": "system", "content": f"{INSTRUCTIONS}\n{ANSWERS}"}]
    before = score.tips.order_by("-created_at")[:MEMORY]
    for tip in reversed(before):
        messages.append({"role": "user", "content": tip.question or first})
        messages.append({"role": "assistant", "content": tip.text})
    return [*messages, {"role": "user", "content": question}]


def run_agent(score, question, ask=ask):
    toolbox = Toolbox(score)
    messages = start_messages(score, question)
    reminded = False
    for _ in range(STEPS):
        message = ask(messages)
        calls = message.get("tool_calls") or []
        if not calls:
            text = clean(message.get("content"))
            honest_text, claimed = split_claims(text)
            if claimed and toolbox.practice is None:
                if not reminded:
                    reminded = True
                    messages.append({"role": "assistant", "content": text})
                    messages.append({"role": "user", "content": REMINDER})
                    continue
                text = honest_text
            if not text or not (toolbox.used or question):
                raise CoachError("The AI service gave no useful answer.")
            return text, toolbox
        messages.append(
            {"role": "assistant", "content": message.get("content") or "", "tool_calls": calls}
        )
        for call in calls:
            result = toolbox.run(call["function"]["name"], read_arguments(call))
            messages.append(
                {"role": "tool", "tool_call_id": call["id"], "content": json.dumps(result)}
            )
    raise CoachError("The AI service did not finish.")


def simple_tip(score):
    toolbox = Toolbox(score)
    rows = analyze(score)
    weak = weakest(rows)
    text = f"You hit {score.accuracy}% of the {'tiles' if score.mode == Mode.TILES else 'notes'}."
    late = [row["average_timing_ms"] for row in rows if "average_timing_ms" in row]
    if late and abs(average := round(sum(late) / len(late))) >= 40:
        text += f" You are {abs(average)} ms {'late' if average > 0 else 'early'} on average."
    if weak["hit_percent"] >= GOOD:
        return f"{text} Every part went well. Try a harder song next.", toolbox
    speed = 0.7 if weak["hit_percent"] < 60 else 0.85
    toolbox.run(
        "make_practice_level",
        {"first_section": weak["section"], "last_section": weak["section"], "speed": speed},
    )
    text += (
        f" The part at {weak['starts_at']} was the hardest, with {weak['hit']} of {weak['notes']}"
        f" notes. A practice level at {round(speed * 100)}% speed is ready."
    )
    return text, toolbox


def coach(score):
    if settings.COACH_KEY:
        try:
            return (*run_agent(score, ""), True)
        except CoachError as error:
            log.warning("%s", error)
    return (*simple_tip(score), False)


def answer(score, question):
    if not settings.COACH_KEY:
        raise CoachError("The coach has no key.")
    return run_agent(score, question)
