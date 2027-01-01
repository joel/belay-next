# Releasing

A tag makes a release. Everything else is done by `.github/workflows/release.yml`.

## Before

1. Choose the version. Write it in `lib/belay/release_info.rb` and twice in `compose.yaml`.
2. Write a section `## 1.2.3` in `CHANGELOG.md`, for owners: what they get, and what they have to do. It becomes the text of the release.
3. `deploy/release-notes.sh 1.2.3` prints that section, or says what does not fit together.
4. When the plugin contract changed, raise `ReleaseInfo::CONTRACT` too.
5. Take a fresh copy of the public registry from its branch `published`, and commit `share/registry`: `git clone --depth 1 --branch published https://github.com/joel/belay-plugins ../published` and then `bundle exec rake plugins:copy FROM=../published`.
   `bundle exec rake plugins:check` says whether it will do: a release stops when the copy is older than 30 days, not signed by the registry, or not whole.

Merge that, wait until Tests and Acceptance are green on `main`, then:

```sh
git tag v1.2.3 && git push origin v1.2.3
```

## What happens

```
 tag ──▶ versions agree? ──┬──▶ tests ───────┐
                           ├──▶ acceptance ──┼──▶ image ──▶ release on GitHub
                           └──▶ engine x 2 ──┘    ghcr.io    tarballs, install.sh, compose.yaml, SHA256SUMS
```

- **The engine** is packed once for each architecture, on a machine of that kind, because packing ends with starting it and loading all its files.
- **The image** is built for both architectures, with provenance and a list of its contents.
- **The release** comes last, so what people see is complete. It takes the two tarballs only when their checksums are those that the packing jobs reported.
- Both are attested. Anybody can check that this repository built them: `gh attestation verify FILE --repo joel/belay-next`, or for the image
  `gh attestation verify oci://ghcr.io/joel/belay-next:1.2.3 --repo joel/belay-next`.

## When it fails

Nothing was published as long as the job `image` did not run. Repair the cause, delete the tag, and tag again. Once the image is public, do not use the version again:
somebody may have pinned it. Repair the cause and release the next one. If only the last job failed, run that job again.

## The workflows

| Workflow | When | What |
| --- | --- | --- |
| `tests.yml` | every push and pull request | standard, specs, shellcheck |
| `acceptance.yml` | `main`, by hand, and before a release | real updates against a real Docker, the image, and the installation on a clean Ubuntu |
| `release.yml` | a tag `v*` | the above |
| `site.yml` | `main` and by hand | builds the website and publishes it to GitHub Pages |

Actions are pinned to a commit, because a tag of somebody else's repository can be moved. Dependabot proposes the updates. A job gets a right to write only when it needs it.
Check changes with `actionlint`.

## Once, in the settings of the repository

- Pages: the source is "GitHub Actions".
- Releases: switch on immutable releases, so nobody can replace a file afterwards.
- Packages: after the first release, make `belay-next` public.
- Rules: only maintainers may create tags `v*`.

## A new version of Ruby

The engine on a server and the image must use the same one.

1. `.ruby-version`, the lock file, and both `FROM ruby:` lines in `Dockerfile`, with the digest that `docker buildx imagetools inspect` shows.
2. `deploy/tarball.Dockerfile`: the two addresses and the two checksums. Before you write down a checksum, check who built the file:
   `gh attestation verify ruby-4.0.10.x86_64_linux.tar.gz --repo jdx/ruby`
3. With a new minor version: the lines there and in `Dockerfile` that delete libraries for other versions of Ruby, and the version in `deploy/NOTICES.md`.
4. Run `deploy/test/install.sh` and `deploy/test/image.sh`.

The same is needed when the build says that a checksum does not fit: the author has replaced the file.

OpenSSL is part of that Ruby. Ubuntu's updates do not reach it, so a serious hole in OpenSSL or Ruby is a reason for a release of Belay.
