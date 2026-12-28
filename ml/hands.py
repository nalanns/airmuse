import json
import math
from pathlib import Path

import torch
from torch import nn

from rules import thumb_gap

DATA = Path(__file__).parent / "data"
SIGNS = [
    "open",
    "fist",
    "pinch",
    "one",
    "two",
    "three",
    "one-sharp",
    "two-sharp",
    "three-sharp",
    "one-flat",
    "two-flat",
    "three-flat",
]
PINCH = SIGNS.index("pinch")
OPEN = SIGNS.index("open")
TRAIN_TAPS = 12
TOUCHING = 0.35
CLOSED, OPENED = 0.25, 0.6
BASELINE = {
    "layers": 1,
    "width": 32,
    "dropout": 0.0,
    "lr": 1e-3,
    "weight_decay": 0.0,
    "noise": 0.0,
    "turn": 0.0,
    "flip": False,
    "epochs": 40,
    "batch": 128,
}


def load_recordings(folder=DATA):
    paths = sorted(folder.glob("player*.json"))
    if not paths:
        raise SystemExit(f"No recordings in {folder}. Open /collect.html first.")
    return [json.loads(path.read_text()) for path in paths]


def features(points, aspect):
    hand = torch.as_tensor(points, dtype=torch.float32).reshape(-1, 21, 2)
    hand = hand * torch.tensor([aspect, 1.0])
    hand = hand - hand[:, :1]
    scale = hand[:, 9].norm(dim=1).clamp(min=1e-6)
    return (hand / scale[:, None, None])[:, 1:].flatten(1)


def select(recordings, keep):
    inputs, labels = [], []
    for recording in recordings:
        chosen = [sample for sample in recording["samples"] if keep(sample)]
        if chosen:
            inputs.append(features([sample["points"] for sample in chosen], recording["aspect"]))
            labels += [SIGNS.index(sample["sign"]) for sample in chosen]
    return torch.cat(inputs), torch.tensor(labels)


def find_taps(taps):
    frames = [frame for frame in taps["frames"] if frame["points"]]
    gaps = [thumb_gap(frame["points"]) for frame in frames]
    bottoms = []
    for number, beep in enumerate(taps["beeps"]):
        near = [i for i, frame in enumerate(frames) if abs(frame["time"] - beep) < 0.45]
        if near and gaps[lowest := min(near, key=gaps.__getitem__)] < TOUCHING:
            bottoms.append((number, lowest))
    return frames, gaps, bottoms


def tap_frames(recordings, first, last):
    inputs, labels = [], []
    for recording in recordings:
        frames, gaps, bottoms = find_taps(recording["taps"])
        points = []
        for (number, start), (following, end) in zip(bottoms, bottoms[1:], strict=False):
            if number < first or following >= last or following != number + 1:
                continue
            low, high = max(gaps[start], gaps[end]), max(gaps[start : end + 1])
            for index in range(start, end + 1):
                level = (gaps[index] - low) / max(high - low, 1e-6)
                if level < CLOSED or level > OPENED:
                    points.append(frames[index]["points"])
                    labels.append(PINCH if level < CLOSED else OPEN)
        if points:
            inputs.append(features(points, recording["aspect"]))
    return torch.cat(inputs), torch.tensor(labels)


def join(*parts):
    return tuple(torch.cat(tensors) for tensors in zip(*parts, strict=True))


def augment(inputs, config):
    hand = inputs.reshape(-1, 20, 2)
    count = len(hand)
    if config["flip"]:
        side = torch.where(torch.rand(count) < 0.5, -1.0, 1.0)
        hand = hand * torch.stack([side, torch.ones(count)], dim=1)[:, None]
    if config["turn"]:
        angle = (torch.rand(count) * 2 - 1) * math.radians(config["turn"])
        cos, sin = angle.cos(), angle.sin()
        turn = torch.stack([torch.stack([cos, -sin], 1), torch.stack([sin, cos], 1)], 1)
        hand = hand @ turn
    if config["noise"]:
        hand = hand + torch.randn_like(hand) * config["noise"]
    return hand.flatten(1)


class HandNet(nn.Sequential):
    def __init__(self, config):
        layers, size = [], 40
        for _ in range(config["layers"]):
            layers += [nn.Linear(size, config["width"]), nn.ReLU(), nn.Dropout(config["dropout"])]
            size = config["width"]
        super().__init__(*layers, nn.Linear(size, len(SIGNS)))


def accuracy(model, inputs, labels):
    model.eval()
    with torch.no_grad():
        return (model(inputs).argmax(1) == labels).float().mean().item()


def fit(config, inputs, labels, seed=0, after_epoch=None):
    torch.manual_seed(seed)
    model = HandNet(config)
    optimizer = torch.optim.AdamW(
        model.parameters(), lr=config["lr"], weight_decay=config["weight_decay"]
    )
    schedule = torch.optim.lr_scheduler.CosineAnnealingLR(optimizer, config["epochs"])
    loss_function = nn.CrossEntropyLoss()
    for epoch in range(config["epochs"]):
        model.train()
        for batch in torch.randperm(len(inputs)).split(config["batch"]):
            loss = loss_function(model(augment(inputs[batch], config)), labels[batch])
            optimizer.zero_grad()
            loss.backward()
            optimizer.step()
        schedule.step()
        if after_epoch:
            after_epoch(epoch, model)
    model.eval()
    return model


def save_for_browser(model, path):
    layers = [
        {"weight": layer.weight.tolist(), "bias": layer.bias.tolist()}
        for layer in model
        if isinstance(layer, nn.Linear)
    ]
    text = json.dumps({"signs": SIGNS, "layers": layers}, separators=(",", ":"))
    path.write_text(
        json.dumps(
            json.loads(text, parse_float=lambda x: round(float(x), 5)), separators=(",", ":")
        )
    )
