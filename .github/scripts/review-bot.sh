#!/usr/bin/env bash
# Posts a "review-pr" check on a pull request when someone comments LGTM or OK, if the latest review-pr verdict
# is for the head commit. Without a verdict, or for an older commit, it posts nothing.
# Needs GH_TOKEN (the workflow's own token), REPO (owner/name), PR (number), COMMENT_BODY (the new comment) and
# COMMENT_ASSOC (its author_association). Only a member's LGTM or OK counts.
set -uo pipefail
: "${REPO:?REPO is not set}" "${PR:?PR is not set}" "${COMMENT_BODY:?COMMENT_BODY is not set}" "${COMMENT_ASSOC:?COMMENT_ASSOC is not set}"

if ! grep -qiwE 'LGTM|OK' <<< "$COMMENT_BODY"; then
    echo "the comment has no LGTM or OK: nothing to show"
    exit 0
fi
case $COMMENT_ASSOC in
    OWNER | MEMBER | COLLABORATOR) ;;
    *) echo "the comment is from a $COMMENT_ASSOC, not a member: nothing to show"; exit 0 ;;
esac

head=$(gh pr view "$PR" --repo "$REPO" --json headRefOid -q .headRefOid) || { echo "cannot read the head commit"; exit 1; }

# The verdict comments: only from members of the repository, the newest one wins.
marker_rx='<!-- review-pr: (good|caution|blocked) sha=[0-9a-f]{40} -->'
latest=""
while IFS= read -r encoded; do
    body=$(printf '%s' "$encoded" | base64 -d)
    if grep -qE "$marker_rx" <<< "$body"; then latest=$body; fi
done < <(gh api --paginate "repos/$REPO/issues/$PR/comments" \
    --jq '.[] | select(.author_association == "OWNER" or .author_association == "MEMBER" or .author_association == "COLLABORATOR") | .body | @base64')

marker=$(grep -oE "$marker_rx" <<< "$latest" | head -1)
if [[ -z $marker ]]; then
    echo "no review-pr verdict on this PR yet: nothing to show"
    exit 0
fi

verdict=$(sed -E 's/.*review-pr: ([a-z]+) sha=.*/\1/' <<< "$marker")
sha=$(sed -E 's/.*sha=([0-9a-f]{40}).*/\1/' <<< "$marker")
if [[ $sha != "$head" ]]; then
    echo "the verdict is for ${sha:0:7}, the head is ${head:0:7}: nothing to show"
    exit 0
fi

summary=$(grep -E '^review-pr: ' <<< "$latest" | head -1 | cut -c1-200)
case $verdict in
    good) conclusion=success ;;
    caution) conclusion=neutral ;;
    blocked) conclusion=failure ;;
esac

gh api "repos/$REPO/check-runs" \
    -f name=review-pr \
    -f head_sha="$head" \
    -f status=completed \
    -f conclusion="$conclusion" \
    -f "output[title]=review-pr: $verdict" \
    -f "output[summary]=${summary:-review-pr: $verdict}" > /dev/null || { echo "cannot create the check"; exit 1; }
echo "check review-pr: $conclusion ($verdict) on ${head:0:7}"
