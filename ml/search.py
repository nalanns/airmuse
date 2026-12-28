import argparse
import json
from pathlib import Path

import optuna

from hands import TRAIN_TAPS, accuracy, fit, join, load_recordings, select, tap_frames

BEST = Path(__file__).parent / "best_config.json"
TRIALS = Path(__file__).parent / "trials.csv"


def suggest(trial):
    return {
        "layers": trial.suggest_int("layers", 1, 3),
        "width": trial.suggest_categorical("width", [16, 32, 64, 128]),
        "dropout": trial.suggest_float("dropout", 0.0, 0.5),
        "lr": trial.suggest_float("lr", 3e-4, 3e-2, log=True),
        "weight_decay": trial.suggest_float("weight_decay", 1e-5, 1e-1, log=True),
        "noise": trial.suggest_float("noise", 0.0, 0.06),
        "turn": trial.suggest_float("turn", 0.0, 40.0),
        "flip": trial.suggest_categorical("flip", [False, True]),
        "epochs": 40,
        "batch": 128,
    }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--trials", type=int, default=40)
    options = parser.parse_args()
    recordings = load_recordings()
    first, second = (
        select(recordings, lambda sample, n=n: sample["split"] == "train" and sample["round"] == n)
        for n in (1, 2)
    )
    half = TRAIN_TAPS // 2
    early = tap_frames(recordings, 0, half + 1)
    late = tap_frames(recordings, half, TRAIN_TAPS)
    folds = (
        (join(first, early), (second, late)),
        (join(second, late), (first, early)),
    )

    def score(model, parts):
        return sum(accuracy(model, *part) for part in parts) / len(parts)

    def objective(trial):
        config = suggest(trial)
        scores = []
        for fold, (train, check) in enumerate(folds):

            def report(epoch, model, fold=fold, check=check):
                if epoch % 5 == 4:
                    trial.report(score(model, check), fold * config["epochs"] + epoch)
                    if trial.should_prune():
                        raise optuna.TrialPruned

            scores.append(score(fit(config, *train, after_epoch=report), check))
        trial.set_user_attr("config", config)
        return sum(scores) / len(scores)

    optuna.logging.set_verbosity(optuna.logging.WARNING)
    study = optuna.create_study(
        direction="maximize",
        sampler=optuna.samplers.TPESampler(seed=42),
        pruner=optuna.pruners.MedianPruner(n_startup_trials=8, n_warmup_steps=10),
    )
    study.optimize(objective, n_trials=options.trials)
    study.trials_dataframe(attrs=("number", "value", "params", "state")).to_csv(TRIALS, index=False)
    BEST.write_text(json.dumps(study.best_trial.user_attrs["config"], indent=2) + "\n")
    print(f"Best accuracy on unseen signs and taps: {study.best_value:.1%}")
    print(study.best_trial.user_attrs["config"])


if __name__ == "__main__":
    main()
