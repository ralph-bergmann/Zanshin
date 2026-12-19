"""Finds what a publish of the design system must send: builds the commit published last and HEAD, and compares them.

usage: python3 -I prepare_publish.py <design-system.json read from the artifact> <out dir> "<what changed, one line>"
                                     [<copy of that file with the records of new uploads>]

The index names the commit that was published last, at the end of `lastChange.via`. Prints the arguments for the
publish tools: FILES and REMOVE for `publish_files`, CANVAS for `copy_file`. The new index is among the FILES.
Exit 1 when a logo or an icon needs its upload first, when the build refuses a commit, or when a publish would undo
another session's changes or could do so unnoticed.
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
RECORDS = Path(sys.argv[4]).resolve() if len(sys.argv) > 4 else INDEX
ROOT = Path(__file__).resolve().parents[3]
DS, SKILL = '_bmad-output/implementation-artifacts/design_system', '.claude/skills/design-artifacts'
ON_CANVAS = re.compile(r'project/(tokens\.json|components/bundle\.(js|css)|fonts/.+)')
WITH_RECORDS = 'in a copy of the saved index, and run this again with the copy as the fourth argument'


def git(*args, text=True):
    return subprocess.run(['git', '-C', ROOT, *args], capture_output=True, check=True, text=text).stdout


def build(commit, index, folder):
    """The artifact's files as `commit` makes them with its own build_ds.py, so that a change of that script counts too.

    The second value lists the logos and icons that `index` does not know.
    """
    source, built = OUT / folder / 'source', OUT / folder / 'built'
    tarfile.open(fileobj=io.BytesIO(git('archive', commit, DS, SKILL, text=False))).extractall(source, filter='data')
    done = subprocess.run([sys.executable, '-I', source / SKILL / 'build_ds.py', source / DS, built, index],
                          stdout=subprocess.PIPE, text=True)
    if done.returncode:
        sys.exit(f'build_ds.py could not build commit {commit}, for the reason above.')
    files = {str(path.relative_to(built)): path for path in sorted(built.rglob('*')) if path.is_file()}
    return files, json.loads(re.search(r'^UPLOAD FIRST.*?: (.*)$', done.stdout, re.M)[1])


def records(index):
    return {name: record for group in index['assetGroups'].values() for name, record in group.get('files', {}).items()}


shown, index = json.loads(INDEX.read_text()), json.loads(RECORDS.read_text())
head = git('rev-parse', 'HEAD').strip()
named = re.search(r'commit ([0-9a-f]{40})$', shown['lastChange']['via'])
if not named:
    sys.exit('The index does not name the commit that the artifact shows, so a publish could undo changes unnoticed.\n'
             'Find that commit, put `commit <its full id>` at the end of `lastChange.via` in the saved index and run '
             'this again.')
published = named[1]
contained = ['git', '-C', ROOT, 'merge-base', '--is-ancestor', published, head]
if subprocess.run(contained, capture_output=True).returncode:
    sys.exit(f'The artifact shows commit {published}, which HEAD does not contain. A publish would undo it.\n'
             'If HEAD has its changes in another commit, put the id of that one into the saved index and run '
             'this again.')

new, uploads = build(head, RECORDS, 'new')
if uploads:
    sys.exit(f'Upload these first, add their records {WITH_RECORDS}:\n' + json.dumps(uploads, indent=1))
before, after = records(shown), records(index)
touched = git('diff', '--name-only', '--no-renames', '--diff-filter=MD', published, head, '--', f'{DS}/assets/*.svg')
if stale := [path for path in touched.splitlines()
             if Path(path).name in before and after.get(Path(path).name) == before[Path(path).name]]:
    sys.exit('These were redrawn or removed. Upload a redrawn one again and replace `blob` and `size` in its record, '
             f'take out the record of a removed one, both {WITH_RECORDS}:\n' + '\n'.join(stale))

# The old build takes the index as it was published: only then do the pages that show a new upload differ.
old = build(published, INDEX, 'shown')[0]
changed = {name: path for name, path in new.items() if name not in old or path.read_bytes() != old[name].read_bytes()}
gone = [name for name in old if name not in new]
if not changed and not gone and index['assetGroups'] == shown['assetGroups']:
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
