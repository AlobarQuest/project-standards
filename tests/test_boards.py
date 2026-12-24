import pytest

from portfolio import config
from portfolio.add import add_item
from portfolio.boards import TrackedOnBoard, load
from portfolio.cli import main
from portfolio.inbox import InboxItem, append_inbox, read_inbox
from portfolio.triage import assign, file_inferred, untriaged

NOW = "2026-12-24T10:00:00.000000"
ENTRY = '[[repo]]\nname = "boarded"\nissues = "org/work"\nboard = "https://board"\nfiling = "X"\n'


@pytest.fixture
def boarded(make_repo, portfolio_env, monkeypatch, tmp_path):
    boards = tmp_path / "boards.toml"
    boards.write_text(ENTRY)
    monkeypatch.setenv("PORTFOLIO_BOARDS", str(boards))
    return make_repo("boarded")


def _held(repo):
    item = InboxItem("id1", NOW, "do x", str(repo), 1.0, None, None, "untriaged")
    append_inbox(item)
    return item


def test_add_refuses_an_explicit_repo_and_saves_nothing(boarded):
    with pytest.raises(TrackedOnBoard, match="org/work"):
        add_item("x", repo=boarded, cwd=boarded, now_iso=NOW)
    assert read_inbox() == [] and not (boarded / "PROJECT.md").exists()


@pytest.mark.parametrize("inside", ["", "src", ".worktrees/feature"])
def test_add_refuses_a_repo_inferred_from_the_working_directory(boarded, inside):
    cwd = boarded / inside
    cwd.mkdir(parents=True, exist_ok=True)
    with pytest.raises(TrackedOnBoard):
        add_item("x", cwd=cwd, roots=[boarded.parent], now_iso=NOW)
    assert read_inbox() == []


def test_add_refuses_an_explicit_worktree(boarded):
    worktree = boarded / ".worktrees" / "feature"
    worktree.mkdir(parents=True)
    with pytest.raises(TrackedOnBoard):
        add_item("x", repo=worktree, cwd=worktree, now_iso=NOW)


def test_assign_refuses_and_keeps_the_item_untriaged(boarded):
    item = _held(boarded)
    with pytest.raises(TrackedOnBoard):
        assign(item.id, boarded)
    assert untriaged() == [item] and not (boarded / "PROJECT.md").exists()


@pytest.mark.parametrize("apply", [False, True])
def test_file_inferred_skips_the_item_and_names_the_board(boarded, apply):
    item = _held(boarded)
    result = file_inferred(apply=apply)
    assert result.filed == [] and untriaged() == [item]
    assert "https://board" in result.skipped[0][1]


def test_cli_exits_nonzero_and_names_the_board(boarded, capsys):
    item = _held(boarded)
    assert main(["add", "x", "--repo", str(boarded)]) == 1
    assert main(["triage", "--assign", item.id, "--repo", str(boarded)]) == 1
    out = capsys.readouterr().out
    assert out.count("https://board") == 2


def test_an_entry_without_every_field_is_an_error(tmp_path):
    path = tmp_path / "boards.toml"
    path.write_text('[[repo]]\nname = "x"\n')
    with pytest.raises(ValueError, match="repo entry needs"):
        load(path)


def test_the_real_list_names_the_repositories_on_a_board():
    assert {entry["name"] for entry in load(config.boards_path())} == {
        "infraops-agent",
        "infraops-mcp-server",
        "localops",
        "localops-agent",
    }
