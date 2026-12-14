#!/usr/bin/env python3
"""Release a build that Google Play already has to everyone (production, 100 %).

The build is taken from PLAY_FROM (internal by default); nothing is uploaded.
Release notes come from store/whatsnew/<language>.txt, 500 characters at most.
With DRY_RUN=true Google only validates the change and the edit is discarded.
Credentials are environment-only. Output contains versions/state, never tokens.
"""
import json
import os
import pathlib
import sys

from verify_store import _google_request

ROOT = 'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/ai.cortiq.cmf_mobile/edits'
NOTES = pathlib.Path(__file__).resolve().parent.parent / 'store' / 'whatsnew'


def say(**what):
    print(json.dumps({'store': 'google', **what}, ensure_ascii=False), flush=True)


def release_notes():
    notes = []
    for path in sorted(NOTES.glob('*.txt')):
        text = path.read_text(encoding='utf-8').strip()
        if not text or len(text) > 500:
            sys.exit(f'{path.name}: {len(text)} characters, Google Play takes 1 to 500')
        notes.append({'language': path.stem, 'text': text})
    return notes


def main():
    from google.auth.transport.requests import AuthorizedSession
    from google.oauth2 import service_account

    build = os.environ['BUILD_NUMBER']
    source = os.environ.get('PLAY_FROM') or 'internal'
    dry = os.environ.get('DRY_RUN') == 'true'
    notes = release_notes()
    session = AuthorizedSession(service_account.Credentials.from_service_account_info(
        json.loads(os.environ['PLAY_SERVICE_ACCOUNT_JSON']),
        scopes=['https://www.googleapis.com/auth/androidpublisher']))

    edit = _google_request(session, 'post', ROOT, json={}, timeout=30).json()['id']
    committed = False

    def releases(track):
        url = f'{ROOT}/{edit}/tracks/{track}'
        return _google_request(session, 'get', url, timeout=30).json().get('releases', [])

    def step(name, method, url, **kwargs):
        # Not retried: a commit must not be sent twice. Google's own words
        # say what is missing (a permission, a declaration), so print them.
        response = getattr(session, method)(url, timeout=120, **kwargs)
        if not response.ok:
            say(step=name, http=response.status_code, error=response.text[:2000])
            sys.exit(1)
        return response

    try:
        uploaded = [r for r in releases(source) if build in r.get('versionCodes', [])]
        if not uploaded:
            sys.exit(f'build {build} is not on the {source} track')
        live = releases('production')
        say(production_now=[{k: r.get(k) for k in ('name', 'versionCodes', 'status')} for r in live])
        for draft in (r for r in live if r.get('status') == 'draft'):
            # The new release takes the draft's place, so only an empty one may go.
            if draft.get('versionCodes') or draft.get('releaseNotes') or draft.get('name'):
                sys.exit(f'production has a draft with something in it: {draft}')
            say(empty_draft_replaced=draft)
        codes = [int(c) for r in live for c in r.get('versionCodes', [])]
        if codes and max(codes) >= int(build):
            sys.exit(f'production already has build {max(codes)}')
        release = {'name': uploaded[0].get('name', build), 'versionCodes': [build],
                   'status': 'completed', 'releaseNotes': notes}
        step('track', 'put', f'{ROOT}/{edit}/tracks/production',
             json={'track': 'production', 'releases': [release]})
        step('validate', 'post', f'{ROOT}/{edit}:validate')
        if dry:
            say(dry_run='ok', release=release)
            return
        step('commit', 'post', f'{ROOT}/{edit}:commit')
        committed = True
        say(sent_for_review=release)
    finally:
        if not committed:
            session.delete(f'{ROOT}/{edit}', timeout=30)
        session.close()


if __name__ == '__main__':
    main()
