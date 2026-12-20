import re
import sys
from pathlib import Path


def markdown_read(path):
    if path.is_symlink() or not path.is_file():
        sys.exit(f"docs: expected a regular file at {path}")
    return re.sub(r"<!--.*?-->", "", path.read_text(), flags=re.DOTALL)


def code_files(directory):
    for path in directory.iterdir():
        if path.is_symlink():
            continue
        if path.is_dir():
            if path.name not in {".git", ".direnv", "__pycache__", "node_modules", "templates"}:
                yield from code_files(path)
        elif path.is_file() and path.suffix.lower() not in {".md", ".markdown", ".lock", ".log"}:
            yield path


errors = []
docs = Path("docs")
if docs.is_symlink() or not docs.is_dir():
    sys.exit("docs: expected a docs/ directory")

topics = {str(path) for path in docs.iterdir() if path.suffix == ".md" and not path.is_symlink() and path.is_file()}
readme = markdown_read(Path("README.md"))
links = set(re.findall(r"(?<!!)\[[^\]\n]+\]\((?:\./)?(docs/[^/\s)#]+\.md)(?:#[^\s)]*)?\)", readme))
for topic in sorted(topics - links):
    errors.append(f"README.md is missing a link to {topic}")
for topic in sorted(links - topics):
    errors.append(f"README.md links to missing topic {topic}")

workarounds = docs / "workarounds.md"
entries = set()
for slug in re.findall(r"^##[ \t]+(.*)$", markdown_read(workarounds), re.MULTILINE):
    if not re.fullmatch(r"[a-z0-9]+(?:-[a-z0-9]+)*", slug):
        errors.append(f"{workarounds}: invalid workaround slug {slug!r}")
    if slug in entries:
        errors.append(f"{workarounds}: duplicate entry {slug}")
    entries.add(slug)

markers = set()
for path in code_files(Path(".")):
    data = path.read_bytes()
    if b"\0" in data:
        continue
    for match in re.finditer(rb"WORKAROUND\(([^)\r\n]*)(\): docs/workarounds\.md(?=\s|$))?", data):
        slug = match[1].decode()
        if not match[2]:
            errors.append(f"{path}: expected '): {workarounds}' after workaround slug {slug!r}")
            continue
        if slug not in entries:
            errors.append(f"{path}: no entry for {slug} in {workarounds}")
        markers.add(slug)
for slug in sorted(entries - markers):
    errors.append(f"{workarounds}: no code marker for {slug}")

if errors:
    sys.exit("\n".join(f"docs: {message}" for message in errors))
