import subprocess

import pytest


@pytest.fixture
def portfolio_env(monkeypatch, tmp_path):
    # leading dot so the scanner (which skips dotted dirs) never counts the
    # portfolio home as a project when tmp_path doubles as a scan root.
    home = tmp_path / ".portfolio_home"
    home.mkdir()
    monkeypatch.setenv("PORTFOLIO_HOME", str(home))
    return home


@pytest.fixture
def make_repo(tmp_path):
    def _make(name, git=True, files=None, commit=True):
        repo = tmp_path / name
        repo.mkdir()
        for rel, content in (files or {}).items():
            p = repo / rel
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_text(content)
        if git:
            subprocess.run(["git", "init", "-q"], cwd=repo, check=True)
            if commit:
                subprocess.run(["git", "add", "-A"], cwd=repo, check=True)
                subprocess.run(
                    [
                        "git",
                        "-c",
                        "user.email=t@t",
                        "-c",
                        "user.name=t",
                        "commit",
                        "-q",
                        "--allow-empty",
                        "-m",
                        "init",
                    ],
                    cwd=repo,
                    check=True,
                )
        return repo

    return _make


@pytest.fixture
def standards_env(monkeypatch, tmp_path):
    """Fake standards repos with STANDARD_VERSION files, so tests never read
    the real ~/Projects checkouts. Returns the dict of repo paths."""
    repos = {}
    for std, env in (
        ("project", "PROJECT_STANDARDS_REPO"),
        ("code", "CODE_STANDARDS_REPO"),
        ("security", "SECURITY_STANDARDS_REPO"),
    ):
        repo = tmp_path / f".std-{std}"
        repo.mkdir()
        (repo / "STANDARD_VERSION").write_text("1.0\n")
        monkeypatch.setenv(env, str(repo))
        repos[std] = repo
    return repos


@pytest.fixture(autouse=True)
def _portfolio_home_is_never_the_real_one(monkeypatch, tmp_path_factory):
    """No test may write the operator's ~/.portfolio.

    `portfolio_env` points every scan test at its own home; this is the floor
    under a test that forgets to ask for it. A test that exercises the default
    path removes the variable itself.
    """
    monkeypatch.setenv("PORTFOLIO_HOME", str(tmp_path_factory.mktemp("portfolio_home")))
