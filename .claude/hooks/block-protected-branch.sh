#!/bin/sh
# PreToolUse hook (Bash): block `git commit` and `git push` on develop or main.
# Both branches are also protected on GitHub; work on feature/<name> or fix/<name> and open a PR.
# Exit 2 blocks the tool call and shows stderr to Claude.

exec python3 -c '
import json, re, shlex, subprocess, sys

PROTECTED = {"main", "develop"}

try:
    data = json.load(sys.stdin)
except ValueError:
    sys.exit(0)
command = (data.get("tool_input") or {}).get("command") or ""
cwd = data.get("cwd") or None

def block(reason):
    sys.stderr.write(
        "Blocked: " + reason + ". develop and main are protected; commit and push on a "
        "feature/<name> or fix/<name> branch and open a PR into develop.\n")
    sys.exit(2)

def branch_of(ref):
    ref = ref.lstrip("+")
    if ":" in ref:
        ref = ref.split(":", 1)[1]
    return re.sub(r"^refs/heads/", "", ref)

def current_branch(directory):
    try:
        return subprocess.run(
            ["git", "rev-parse", "--abbrev-ref", "HEAD"], cwd=directory,
            capture_output=True, text=True, timeout=5).stdout.strip()
    except Exception:
        return ""

# Branch switched to earlier in this same command, keyed by directory.
switched = {}

def branch_in(directory):
    return switched.get(directory) or current_branch(directory)

for segment in re.split(r"&&|\|\||;|\||\n", command):
    try:
        words = shlex.split(segment)
    except ValueError:
        words = segment.split()
    while words and ("=" in words[0] and not words[0].startswith("-")):
        words.pop(0)  # leading VAR=value assignments
    if not words or words[0] != "git":
        continue
    args, directory, i = words[1:], cwd, 0
    while i < len(args) and args[i].startswith("-"):  # git global options
        if args[i] in ("-C", "-c", "--git-dir", "--work-tree") and i + 1 < len(args):
            if args[i] == "-C":
                directory = args[i + 1]
            i += 2
        else:
            i += 1
    if i >= len(args):
        continue
    sub, rest = args[i], args[i + 1:]

    if sub in ("checkout", "switch"):
        creating = ("-b", "-B") if sub == "checkout" else ("-c", "-C", "--create", "--force-create")
        names = [a for a in rest if not a.startswith("-")]
        if "--" in rest:
            pass  # `git checkout <tree> -- <paths>` restores files, it does not switch
        elif any(a in creating for a in rest):
            idx = next(k for k, a in enumerate(rest) if a in creating)
            if idx + 1 < len(rest):
                switched[directory] = rest[idx + 1]
        elif names:
            switched[directory] = names[0]
        continue

    if sub == "commit":
        branch = branch_in(directory)
        if branch in PROTECTED:
            block("git commit on " + branch)
        continue

    if sub != "push":
        continue
    if any(a in ("--all", "--mirror") for a in rest):
        block("git push --all/--mirror would update protected branches")
    takes_value = {"-o", "--push-option", "--repo", "--receive-pack", "--exec"}
    positional, skip = [], False
    for a in rest:
        if skip:
            skip = False
        elif a in takes_value:
            skip = True
        elif not a.startswith("-"):
            positional.append(a)
    refspecs = positional[1:]  # first positional is the remote
    for ref in refspecs:
        if branch_of(ref) in PROTECTED:
            block("git push targets " + branch_of(ref))
    if not refspecs:
        branch = branch_in(directory)
        if branch in PROTECTED:
            block("git push from " + branch + " would push " + branch)
sys.exit(0)
'
