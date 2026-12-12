#!/usr/bin/env bash
# Tests .github/scripts/review-bot.sh offline. A fake gh answers from fixtures and records the check it would create;
# jq runs the script's real filter over the fixture comments. Exit 1 on any failure.
set -uo pipefail

root=$(cd "$(dirname "$0")/../../../.." && pwd)
bot=$root/.github/scripts/review-bot.sh
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fails=0

head=$(printf 'a%.0s' {1..40})
old=$(printf 'b%.0s' {1..40})

mkdir -p "$work/bin"
cat > "$work/bin/gh" <<'FAKE'
#!/usr/bin/env bash
# gh pr view ... -q .headRefOid  |  gh api --paginate <path> --jq <filter>  |  gh api repos/<r>/check-runs ...
case "$1 $2" in
    "pr view") echo "$FAKE_HEAD" ;;
    "api --paginate")
        filter=""
        while (($#)); do [[ $1 == --jq ]] && filter=$2; shift; done
        jq -r "$filter" "$FAKE_COMMENTS" ;;
    "api repos/"*)
        printf '%s\n' "$@" > "$FAKE_LOG"
        echo '{}' ;;
    *) echo "fake gh: unexpected $*" >&2; exit 9 ;;
esac
FAKE
chmod +x "$work/bin/gh"

# one comment: $1 = body, $2 = author_association
comment() { jq -cn --arg b "$1" --arg a "$2" '{body: $b, author_association: $a}'; }
fixture() { # writes the comment list from the arguments, one JSON object each
    local f="$work/comments.json"
    printf '%s\n' "$@" | jq -s '.' > "$f"
    FAKE_COMMENTS=$f
}

# run <name> <expected: check conclusion or none> <new comment body> [author_association of the new comment]
run() {
    local name=$1 expect=$2 body=$3 assoc=${4:-MEMBER} got
    rm -f "$work/check.log"
    PATH="$work/bin:$PATH" FAKE_HEAD=$head FAKE_COMMENTS=$FAKE_COMMENTS FAKE_LOG="$work/check.log" \
        REPO=UmmItOS/UmmItOS PR=1 COMMENT_BODY="$body" COMMENT_ASSOC="$assoc" bash "$bot" > "$work/out.txt" 2>&1
    if [[ -f $work/check.log ]]; then
        got=$(sed -n 's/^conclusion=//p' "$work/check.log")
        [[ -n $got ]] || got=none
    else
        got=none
    fi
    if [[ $got == "$expect" ]]; then echo "ok   $name"; else echo "FAIL $name: expected $expect, got $got"; cat "$work/out.txt"; fails=$((fails + 1)); fi
}

good="<!-- review-pr: good sha=$head -->
review-pr: good. Nothing blocks the merge."
blocked="<!-- review-pr: blocked sha=$head -->
review-pr: blocked. The test fails."
caution="<!-- review-pr: caution sha=$head -->
review-pr: caution. A minor note."
stale="<!-- review-pr: good sha=$old -->
review-pr: good. For an older commit."

fixture "$(comment "$good" MEMBER)"
run "LGTM on a good verdict for the head shows success" success "LGTM"

fixture "$(comment "$good" MEMBER)"
run "OK on a good verdict for the head shows success" success "ok, thanks"

fixture "$(comment "$stale" MEMBER)"
run "a verdict for an older commit shows nothing" none "LGTM"

fixture
run "LGTM with no verdict shows nothing" none "LGTM"

fixture "$(comment "$good" MEMBER)"
run "a comment without LGTM or OK shows nothing" none "looks fine to me"

fixture "$(comment "$good" CONTRIBUTOR)"
run "a verdict from a non-member is ignored" none "LGTM"

fixture "$(comment "$blocked" MEMBER)"
run "a blocked verdict shows failure" failure "LGTM"

fixture "$(comment "$caution" COLLABORATOR)"
run "a caution verdict shows neutral" neutral "OK"

fixture "$(comment "$good" MEMBER)" "$(comment "$blocked" MEMBER)"
run "the newest verdict wins" failure "LGTM"

fixture "$(comment "$good" MEMBER)"
run "a LGTM from a non-member shows nothing" none "LGTM" CONTRIBUTOR

fixture "$(comment "$good" MEMBER)"
run "a LGTM from a collaborator shows success" success "LGTM" COLLABORATOR

if ((fails == 0)); then echo "review-bot: all checks passed"; exit 0; fi
echo "review-bot: $fails failed"
exit 1
