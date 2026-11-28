# Versions

The version lives in `VERSION` and in signed tags (`vX.Y.Z`). Whoever works on the repo decides when to cut one; the owner asked for small, steady versions, never one big jump that holds weeks of work.

- **Patch (`X.Y.Z+1`)**: fixes only, no new feature. Cut it once a fix (or a few related ones) is checked on screen.
- **Minor (`X.Y+1.0`)**: one or more finished features, checked on screen. Cut it when a feature set is complete, not after every commit, and not while one of its parts is half done.
- **Major**: only when the owner says so.
- Never skip a number, and never tag over a known regression introduced since the last tag: fix it first or leave it out.
- A version is the whole of the `release` skill ([.claude/skills/release/SKILL.md](../skills/release/SKILL.md)): the `VERSION` commit on a release branch, its pull request, the signed tag on the merged commit, the push of the tag, and the GitHub release with `gh release create`. Say in the reply that a version was cut, with its release link. Every other change also lands through a pull request; nothing is pushed to `master`.
