import json
from pathlib import Path

import torch

import rules
from hands import (
    BASELINE,
    PINCH,
    SIGNS,
    TRAIN_TAPS,
    accuracy,
    features,
    fit,
    join,
    load_recordings,
    save_for_browser,
    select,
    tap_frames,
)
from search import BEST

WEB = Path(__file__).parent.parent / "web"
RESULTS = Path(__file__).parent / "results.json"
OCTAVES = {"one": 3, "two": 4, "three": 5}
SHIFTS = {"sharp": 1, "flat": -1}
ON, OFF, SURE = 0.6, 0.35, 0.5
NEAR = 0.35
SEEDS = 5


def meaning(sign):
    finger, _, accidental = sign.partition("-")
    return (OCTAVES[finger], SHIFTS.get(accidental, 0)) if finger in OCTAVES else None


class ModelReader:
    def __init__(self, model):
        self.model = model

    def chances(self, points, aspect):
        with torch.no_grad():
            return self.model(features(points, aspect)).softmax(1)[0]

    def pinched(self, points, before, aspect):
        return self.chances(points, aspect)[PINCH].item() > (OFF if before else ON)

    def left_hand(self, points, aspect):
        chances = self.chances(points, aspect)
        best = chances.argmax().item()
        return meaning(SIGNS[best]) if chances[best] >= SURE else None


class RuleReader:
    def pinched(self, points, before, aspect):
        return rules.pinched(points, before)

    def left_hand(self, points, aspect):
        return rules.left_hand(points)


def share(values):
    values = list(values)
    return round(sum(values) / len(values), 4)


def test_signs(reader, recordings):
    samples = [
        (sample, recording["aspect"])
        for recording in recordings
        for sample in recording["samples"]
        if sample["split"] == "test"
    ]
    pinch = share(
        reader.pinched(sample["points"], False, aspect) == (sample["sign"] == "pinch")
        for sample, aspect in samples
        if meaning(sample["sign"]) is None
    )
    fingers = share(
        reader.left_hand(sample["points"], aspect) == meaning(sample["sign"])
        for sample, aspect in samples
        if meaning(sample["sign"])
    )
    return {"pinch": pinch, "finger_signs": fingers}


def test_taps(reader, recordings):
    beeps, found, extra, errors = 0, 0, 0, []
    for recording in recordings:
        taps, before, starts = recording["taps"], False, []
        for frame in taps["frames"]:
            if frame["points"] is None:
                continue
            now = reader.pinched(frame["points"], before, recording["aspect"])
            if now and not before:
                starts.append(frame["time"])
            before = now
        used = set()
        tested = taps["beeps"][TRAIN_TAPS:]
        for beep in tested:
            near = [
                (abs(start - beep), index)
                for index, start in enumerate(starts)
                if index not in used and abs(start - beep) <= NEAR
            ]
            if near:
                index = min(near)[1]
                used.add(index)
                errors.append(starts[index] - beep)
        beeps += len(tested)
        found += len(used)
        extra += sum(start > tested[0] - NEAR for start in starts) - len(used)
    average = round(1000 * sum(errors) / len(errors)) if errors else None
    return {"beeps": beeps, "found": found, "extra": extra, "average_ms": average}


def average(runs):
    if isinstance(runs[0], dict):
        return {key: average([run[key] for run in runs]) for key in runs[0]}
    known = [run for run in runs if run is not None]
    return round(sum(known) / len(known), 4) if known else None


def test_reader(reader, recordings):
    return {**test_signs(reader, recordings), "taps": test_taps(reader, recordings)}


def main():
    recordings = load_recordings()
    signs = select(recordings, lambda sample: sample["split"] == "train")
    train = join(signs, tap_frames(recordings, 0, TRAIN_TAPS))
    test = select(recordings, lambda sample: sample["split"] == "test")
    configs = {"baseline": BASELINE, "tuned": json.loads(BEST.read_text())}
    models = {
        name: [fit(config, *train, seed=seed) for seed in range(SEEDS)]
        for name, config in configs.items()
    }
    results = {"people": len(recordings), "train": len(train[1]), "test": len(test[1])}
    results["rules"] = test_reader(RuleReader(), recordings)
    for name, runs in models.items():
        results[name] = average([test_reader(ModelReader(model), recordings) for model in runs])
        results[name]["all_signs"] = average([accuracy(model, *test) for model in runs])
        results[name]["worst_all_signs"] = round(min(accuracy(model, *test) for model in runs), 4)
        results[name]["worst_taps_found"] = min(
            test_taps(ModelReader(model), recordings)["found"] for model in runs
        )
    for name in ("rules", *models):
        print(name, results[name])
    RESULTS.write_text(json.dumps(results, indent=2) + "\n")
    save_for_browser(models["tuned"][0], WEB / "js" / "hand-model.json")
    recording = recordings[0]
    examples = [sample["points"] for sample in recording["samples"] if sample["split"] == "test"][
        ::40
    ]
    with torch.no_grad():
        outputs = models["tuned"][0](features(examples, recording["aspect"])).softmax(1).tolist()
    fixture = {
        "aspect": recording["aspect"],
        "examples": [
            {"points": points, "chances": [round(value, 4) for value in chances]}
            for points, chances in zip(examples, outputs, strict=True)
        ],
    }
    (WEB / "tests" / "hand-model.fixture.json").write_text(
        json.dumps(fixture, separators=(",", ":"))
    )


if __name__ == "__main__":
    main()
