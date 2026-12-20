import argparse
import difflib
import json
import os
import pwd
import stat
import sys
from collections import defaultdict
from pathlib import Path


SETTINGS = '.config/VSCodium/User/settings.json'
THEME_KEYS = (
    'workbench.colorTheme',
    'editor.semanticHighlighting.enabled',
)


def manifest_read():
    manifest = os.environ.get('DOTFILES_MANIFEST')
    if not manifest:
        user = pwd.getpwuid(os.getuid()).pw_name
        manifest = f'/etc/dotfiles/{user}.json'
    with open(manifest, 'rb') as source:
        files = json.load(source)
    for name in files:
        path = Path(name)
        if path.is_absolute() or '..' in path.parts or not path.parts:
            raise ValueError(f'invalid manifest path: {name}')
    return files


def explain(name, entry):
    print(f"Path        ~/{name}")
    print(f"Strategy    {entry['strategy']}")
    print('Owner       hjem')
    mode = entry['permissions']
    print(f"Mode        {mode.zfill(4) if mode else 'not managed'}")
    print(f"Expected    {entry['source']}")
    print('\nSources (lowest to highest priority)')
    for origin in entry['contributors']:
        print('  ' + origin)
    if name == SETTINGS:
        print('\nIgnored theme settings')
        for key in THEME_KEYS:
            print('  ' + key)
        print('  Theme palette colors and TextMate scopes')


def settings_read(data, entry):
    settings = json.loads(data)
    if not isinstance(settings, dict):
        raise ValueError('expected a JSON object')
    for key in THEME_KEYS:
        settings.pop(key, None)
    colors = settings.get('workbench.colorCustomizations')
    if isinstance(colors, dict):
        for key in entry['colors']:
            colors.pop(key, None)
        if not colors:
            del settings['workbench.colorCustomizations']
    tokens = settings.get('editor.tokenColorCustomizations')
    if isinstance(tokens, dict):
        rules = tokens.get('textMateRules')
        if isinstance(rules, list):
            personal = [r for r in rules if not isinstance(r, dict)
                        or r.get('scope') not in entry['scopes']]
            if personal:
                tokens['textMateRules'] = personal
            else:
                del tokens['textMateRules']
        if not tokens:
            del settings['editor.tokenColorCustomizations']
    return (json.dumps(settings, sort_keys=True, indent=2) + '\n').encode()


def diff_print(name, expected, actual, binary):
    if binary or b'\0' in expected or b'\0' in actual:
        print(f'Binary files differ: {name}')
        return
    try:
        before = expected.decode().splitlines(keepends=True)
        after = actual.decode().splitlines(keepends=True)
    except UnicodeDecodeError:
        print(f'Binary files differ: {name}')
        return
    for line in difflib.unified_diff(before, after, f'expected/{name}',
                                     f'home/{name}'):
        print(line, end='')
        if not line.endswith('\n'):
            print('\n\\ No newline at end of file')


def compare(home, name, entry, show_diff):
    target = home
    try:
        for part in Path(name).parts:
            target /= part
            mode = target.lstat().st_mode
            if stat.S_ISLNK(mode):
                return 'Symlink', name
    except FileNotFoundError:
        return 'Missing', name
    except NotADirectoryError:
        return 'Not a regular file', name
    if not stat.S_ISREG(mode):
        return 'Not a regular file', name

    expected = Path(entry['source']).read_bytes()
    actual = target.read_bytes()
    if name == SETTINGS:
        expected = settings_read(expected, entry)
        try:
            actual = settings_read(actual, entry)
        except ValueError as error:
            return 'Invalid settings', f'{name}: {error}'

    current = stat.S_IMODE(mode)
    permissions = entry['permissions']
    mode_changed = permissions and current != int(permissions, 8)
    changed = expected != actual
    if not changed and not mode_changed:
        return None

    if show_diff and changed:
        diff_print(name, expected, actual, entry['strategy'] == 'binary')
    if mode_changed:
        name += f' (mode {permissions.zfill(4)} -> {current:04o})'
    return 'Modified', name if mode_changed or not show_diff else None


def main():
    parser = argparse.ArgumentParser(prog='dotfiles')
    commands = parser.add_subparsers(dest='command', required=True)
    commands.add_parser('status', help='list changed managed files')
    diff = commands.add_parser('diff', help='show changes since activation')
    diff.add_argument('path', nargs='?', type=Path)
    info = commands.add_parser('explain', help='show how a file was composed')
    info.add_argument('path', type=Path)
    args = parser.parse_args()
    home = Path.home()
    files = manifest_read()
    if args.command != 'status' and args.path is not None:
        path = args.path.expanduser()
        name = str(path.relative_to(home) if path.is_absolute() else path)
        if name not in files:
            parser.error(f'not a managed dotfile: {name}')
        if args.command == 'explain':
            explain(name, files[name])
            return 0
        files = {name: files[name]}

    changes = defaultdict(list)
    for name, entry in files.items():
        change = compare(home, name, entry, args.command == 'diff')
        if change:
            group, detail = change
            changes[group].append(detail)
    for group, entries in changes.items():
        details = [entry for entry in entries if entry]
        if details:
            print(group)
            for detail in details:
                print('  ' + detail)
    if not changes and args.command == 'status':
        print('All managed dotfiles match.')
    return int(bool(changes))


if __name__ == '__main__':
    try:
        raise SystemExit(main())
    except (OSError, ValueError) as error:
        print(f'dotfiles: {error}', file=sys.stderr)
        raise SystemExit(2)
