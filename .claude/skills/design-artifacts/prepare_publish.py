"""Finds what a publish of the design system must send: builds the commit published last and HEAD, and compares them.

usage: python3 -I prepare_publish.py <design-system.json read from the artifact> <out dir> "<what changed, one line>"

The index names the commit that was published last, at the end of `lastChange.via`. Prints the arguments for the
publish tools: FILES and REMOVE for `publish_files`, CANVAS for `copy_file`. The new index is among the FILES.
Exit 1 when a logo or an icon needs its upload first, or when a publish would undo another session's changes.
"""
import datetime
import io
import json
import re
import subprocess
import sys
import tarfile
from pathlib import Path

INDEX, OUT, NOTE = Path(sys.argv[1]).resolve(), Path(sys.argv[2]).resolve(), sys.argv[3]
ROOT = Path(__file__).resolve().parents[3]
DS, SKILL = '_bmad-output/implementation-artifacts/design_system', '.claude/skills/design-artifacts'
ON_CANVAS = re.compile(r'project/(tokens\.json|components/bundle\.(js|css)|fonts/.+)')


def git(*args, text=True):
    return subprocess.run(['git', '-C', ROOT, *args], capture_output=True, check=True, text=text).stdout


def build(commit):
    """The artifact's files as `commit` makes them with its own build_ds.py, so that a change of that script counts too.

    The second value lists the logos and icons that the index does not know.
    """
    source, built = OUT / commit / 'source', OUT / commit / 'built'
    tarfile.open(fileobj=io.BytesIO(git('archive', commit, DS, SKILL, text=False))).extractall(source, filter='data')
    report = subprocess.run([sys.executable, '-I', source / SKILL / 'build_ds.py', source / DS, built, INDEX],
                            capture_output=True, check=True, text=True).stdout
    files = {str(path.relative_to(built)): path for path in sorted(built.rglob('*')) if path.is_file()}
    return files, json.loads(re.search(r'^UPLOAD FIRST.*?: (.*)$', report, re.M)[1])


index = json.loads(INDEX.read_text())
head = git('rev-parse', 'HEAD').strip()
published = re.search(r'commit ([0-9a-f]{40})$', index['lastChange']['via'])
if published:
    published = published[1]
    contained = ['git', '-C', ROOT, 'merge-base', '--is-ancestor', published, head]
    if subprocess.run(contained, capture_output=True).returncode:
        sys.exit(f'The artifact shows commit {published}, which HEAD does not contain. A publish would undo it.\n'
                 'If HEAD has its changes in another commit, put the id of that one into the saved index and run '
                 'this again.')

new, uploads = build(head)
if uploads:
    sys.exit('Upload these first and add their records to the index, then run this again:\n'
             + json.dumps(uploads, indent=1))

if published:
    old = build(published)[0]
    if redrawn := git('diff', '--name-only', '--diff-filter=M', published, head, '--', f'{DS}/assets/*.svg',
                      f':(exclude){DS}/assets/app-icon/*.icon/*').splitlines():
        print('These changed. If the index still holds their old uploads, upload them again, replace `blob` and '
              '`size` in their records and run this again:', *redrawn, sep='\n')
else:
    old = {}
    print('The index names no commit, so this lists every file.')

changed = {name: path for name, path in new.items() if name not in old or path.read_bytes() != old[name].read_bytes()}
gone = [name for name in old if name not in new]
if not changed and not gone:
    sys.exit(print('The artifact shows this state already, nothing to publish.'))

index['lastChange'] = {'by': 'Ralph Bergmann', 'via': f'Claude Code · Zanshin repo, commit {head}', 'note': NOTE,
                       'at': datetime.datetime.now(datetime.UTC).strftime('%Y-%m-%dT%H:%M:%SZ')}
changed['project/design-system.json'] = OUT / 'design-system.json'
changed['project/design-system.json'].write_text(json.dumps(index, ensure_ascii=False, indent=2) + '\n')
print('FILES', json.dumps([{'as': name, 'path': str(path)} for name, path in changed.items()]), sep='\n')
if gone:
    print('REMOVE', json.dumps(gone), sep='\n')
if copies := [{'from_path': name, 'as': name.replace('project/', 'project/ds/zanshin/', 1)} for name in changed
              if ON_CANVAS.fullmatch(name)]:
    print('CANVAS', json.dumps(copies), sep='\n')
