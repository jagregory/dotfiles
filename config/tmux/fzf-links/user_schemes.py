from tmux_fzf_links.export import (
    OpenerType,
    SchemeEntry,
    PreHandledMatch,
    PostHandledMatch,
    colors,
)
import re
import subprocess


def _origin_owner_repo() -> tuple[str, str] | None:
    try:
        url = subprocess.check_output(
            ("git", "config", "--get", "remote.origin.url"),
            stderr=subprocess.DEVNULL,
            text=True,
        ).strip()
    except Exception:
        return None

    # git@github.com:owner/repo.git  /  ssh://git@github.com/owner/repo.git
    m = re.search(r"github\.com[:/](?P<owner>[^/]+)/(?P<repo>[^/]+?)(?:\.git)?$", url)
    if not m:
        return None
    return m.group("owner"), m.group("repo")


def pr_pre_handler(match: re.Match[str]) -> PreHandledMatch | None:
    if _resolve(match) is None:
        return None
    return {
        "display_text": f"{colors.rgb_color(0, 200, 255)}{match.group(0)}{colors.reset_color}",
        "tag": "PR",
    }


def _resolve(match: re.Match[str]) -> str | None:
    repo_part = match.group("repo_part")
    num = match.group("num")

    origin = _origin_owner_repo()

    if repo_part and "/" in repo_part:
        owner, repo = repo_part.split("/", 1)
    elif repo_part:
        if origin is None:
            return None
        owner, _ = origin
        repo = repo_part
    else:
        if origin is None:
            return None
        owner, repo = origin

    return f"https://github.com/{owner}/{repo}/pull/{num}"


def pr_post_handler(match: re.Match[str]) -> PostHandledMatch:
    return {"url": _resolve(match)}


pr_scheme: SchemeEntry = {
    "tags": ("PR",),
    "opener": OpenerType.BROWSER,
    "post_handler": pr_post_handler,
    "pre_handler": pr_pre_handler,
    "regex": [
        re.compile(r"(?<![\w/])(?P<repo_part>[\w.-]+(?:/[\w.-]+)?)?#(?P<num>\d+)\b")
    ],
}

user_schemes: list[SchemeEntry] = [pr_scheme]

# Remove default schemes (e.g.: ["file"] to remove tag "file")
rm_default_schemes: list[str] = []

__all__ = ["user_schemes", "rm_default_schemes"]
