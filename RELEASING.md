# Releasing

This repo follows [Semantic Versioning](https://semver.org/) and
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/). A release is a git
tag plus a GitHub Release. Nothing is published anywhere else, and there is no
version file to edit.

Pick the version number like this:

- Major: a change that needs you to do something by hand on each machine, such
  as a moved file or a renamed private value.
- Minor: new files, tools or commands.
- Patch: fixes and small tweaks.

## Checklist

- [ ] Start from an up-to-date `main` and make a release branch.
- [ ] Run `make lint` and `make scan-history`.
- [ ] Run `./install.sh --dry-run` and read what it would do.
- [ ] In `CHANGELOG.md`, move the `Unreleased` entries into a new section with
      the version and today's date. Add a fresh empty `Unreleased` section and
      update the links at the bottom.
- [ ] Open a pull request and get it merged.
- [ ] With explicit human approval, tag the merge commit and push the tag.
- [ ] With explicit human approval, create the GitHub Release.
- [ ] Verify the release.

## Tagging and publishing

```sh
VERSION=1.0.0
git checkout main && git pull --ff-only
git tag -a "$VERSION" -m "$VERSION"
git push origin "$VERSION"
```

Write the notes by copying the matching section of `CHANGELOG.md` into a file.
Then:

```sh
gh release create "$VERSION" \
  --verify-tag \
  --title "$VERSION" \
  --notes-file /path/to/release-notes.md
```

Verify that the release is public (not a draft or prerelease) and that the tag
points at the merge commit:

```sh
test "$(gh release view "$VERSION" --json isDraft,isPrerelease \
  --jq '(.isDraft == false and .isPrerelease == false)')" = "true"
test "$(git rev-parse "${VERSION}^{commit}")" = "$(git rev-parse origin/main)"
```

## Agent boundaries

Agents may update the changelog, run the checks and draft release notes. They
must not create tags or GitHub Releases without explicit human approval.
