import tomllib
from pathlib import Path

from . import config

REQUIRED_FIELDS = ("name", "issues", "board", "filing")


class TrackedOnBoard(Exception):
    """The repository's work is on a board, so PROJECT.md takes no backlog items."""


def load(path: Path) -> list[dict]:
    with open(path, "rb") as f:
        repos = tomllib.load(f).get("repo", [])
    if not isinstance(repos, list):
        raise ValueError(f"{path}: 'repo' must be a list of tables, use [[repo]]")
    for repo in repos:
        if not isinstance(repo, dict) or not all(
            isinstance(repo.get(field), str) and repo[field] for field in REQUIRED_FIELDS
        ):
            raise ValueError(f"{path}: repo entry needs {REQUIRED_FIELDS}: {repo}")
    return repos


def refuse_if_on_board(repo: Path) -> None:
    for entry in load(config.boards_path()):
        if entry["name"] == repo.name:
            raise TrackedOnBoard(
                f"{repo.name} tracks its work on a board. File an issue in {entry['issues']} "
                f"instead ({entry['board']}). Commands: {entry['filing']}"
            )
