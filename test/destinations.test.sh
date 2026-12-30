# Regressions for destinations and `omabackup push` (lib/destinations.sh).
#
# Two things here are dangerous in a way nothing else in this tool is: deletion
# (retention), and a config file naming paths on a machine nobody is watching.
# Most of these specs exist to pin down what must NOT happen.
#
# `github` is a destination driver like the others rather than a step inside
# `sync`, because DESIGN.md §3 defines it as "commit + push" and pushing is the
# slow, fallible half. A NAS being down must never change whether the commit
# happened.

OB="$(realpath "$PWD/bin/omabackup")"
GROUPS_FILE="$(realpath "$PWD/groups.default.json")"

_dest_env() {  # _dest_env <home> <repo> <args...>
    local h="$1" r="$2"; shift 2
    HOME="$h" OMABACKUP_GROUPS="$GROUPS_FILE" OMABACKUP_STATE="$h/.state" \
        OMABACKUP_REPO="$r" OMABACKUP_DESTINATIONS="$h/destinations.json" \
        XDG_RUNTIME_DIR=/nonexistent "$OB" "$@" 2>&1
}

_dest_repo() {
    local r="$1"
    mkdir -p "$r/configs/app"
    git init -q "$r"; git -C "$r" config user.email t@t; git -C "$r" config user.name t
    printf 'one\n' >"$r/configs/app/f.txt"
    git -C "$r" add -A && git -C "$r" commit -qm one
}

_state_of() { jq -r "$2" "$1/.state/destinations/$3.json" 2>/dev/null; }

# ── the config is validated the way the group manifest is ────────────────────
DH="$(mktemp -d)"; DR="$DH/repo"; _dest_repo "$DR"
cat >"$DH/destinations.json" <<'JSON'
{"schemaVersion":1,"destinations":[
 {"id":"nas","type":"dir","path":"/tmp/x","keep":3,"fieldNobodyImplemented":true}]}
JSON
DOUT="$(_dest_env "$DH" "$DR" push)"

it "an unknown field in destinations.json aborts instead of being ignored"
assert_contains "$DOUT" "fieldNobodyImplemented"

cat >"$DH/destinations.json" <<'JSON'
{"schemaVersion":1,"destinations":[{"id":"nas","type":"telepathy","path":"/tmp/x","keep":3}]}
JSON

it "an unknown destination type aborts"
assert_contains "$(_dest_env "$DH" "$DR" push)" "telepathy"

cat >"$DH/destinations.json" <<'JSON'
{"schemaVersion":1,"destinations":[{"id":"nas","type":"dir","path":"/tmp/x","keep":0}]}
JSON

it "keep:0 is refused -- retention that keeps nothing is not retention"
assert_contains "$(_dest_env "$DH" "$DR" push)" "keep"

cat >"$DH/destinations.json" <<'JSON'
{"schemaVersion":1,"destinations":[{"id":"nas","type":"dir","path":"/tmp/x","keep":18446744073709551617}]}
JSON

it "an oversized retention is refused before prune arithmetic can wrap"
assert_contains "$(_dest_env "$DH" "$DR" push)" "supported integer range"

# A hand-edited destinations file must satisfy the same path/id boundary as
# config. Otherwise a malformed id can create nested state paths, and a
# relative path makes push write from whichever directory invoked the timer.
DH_LEGACY="$(mktemp -d)"; DR_LEGACY="$DH_LEGACY/repo"; _dest_repo "$DR_LEGACY"
cat >"$DH_LEGACY/destinations.json" <<'JSON'
{"schemaVersion":1,"destinations":[
 {"id":"legacy/id","type":"dir","path":"relative-target","keep":1}]}
JSON
LEGACY_OUT="$(cd "$DH_LEGACY" && _dest_env "$DH_LEGACY" "$DR_LEGACY" push)"
LEGACY_RC=$?

it "push rejects legacy destination ids and relative paths before writing"
[[ $LEGACY_RC -ne 0 ]] && ok || fail "push accepted a legacy destination outside config invariants"
assert_contains "$LEGACY_OUT" "what push cannot honor"
assert_not_contains "$LEGACY_OUT" "sent"

# Explicit targets are user input too. The state filename must never be a path
# traversal surface, even when destinations.json itself is valid.
DH_TRAVERSAL="$(mktemp -d)"; DR_TRAVERSAL="$DH_TRAVERSAL/repo"; _dest_repo "$DR_TRAVERSAL"
printf '%s\n' '{"schemaVersion":1,"destinations":[]}' >"$DH_TRAVERSAL/destinations.json"
mkdir -p "$DH_TRAVERSAL/.state/destinations"
printf '%s\n' 'keep-me' >"$DH_TRAVERSAL/.state/escape.json"
TRAVERSAL_OUT="$(_dest_env "$DH_TRAVERSAL" "$DR_TRAVERSAL" push ../escape)"
TRAVERSAL_RC=$?

it "push rejects traversal in an explicit destination before state writes"
[[ $TRAVERSAL_RC -ne 0 ]] && ok || fail "push accepted a traversal destination"
assert_eq "$(cat "$DH_TRAVERSAL/.state/escape.json")" "keep-me"

DH_ROOT_FIELD="$(mktemp -d)"; DR_ROOT_FIELD="$DH_ROOT_FIELD/repo"; _dest_repo "$DR_ROOT_FIELD"
mkdir -p "$DH_ROOT_FIELD/nas"
cat >"$DH_ROOT_FIELD/destinations.json" <<JSON
{"schemaVersion":1,"destinations":[{"id":"nas","type":"dir","path":"$DH_ROOT_FIELD/nas","keep":1}],"enabled":false}
JSON
ROOT_FIELD_OUT="$(_dest_env "$DH_ROOT_FIELD" "$DR_ROOT_FIELD" push nas)"
ROOT_FIELD_RC=$?

it "push rejects unknown root fields instead of ignoring them"
[[ $ROOT_FIELD_RC -ne 0 ]] && ok || fail "push accepted an unknown destinations root field"
assert_contains "$ROOT_FIELD_OUT" "enabled"
assert_not_contains "$ROOT_FIELD_OUT" "sent"
[[ -z "$(find "$DH_ROOT_FIELD/nas" -maxdepth 1 -name 'omabackup-*.tar.zst' -print -quit)" ]] \
    && ok || fail "push wrote a bundle from an invalid destinations document"

DH_GITHUB_DUP="$(mktemp -d)"; DR_GITHUB_DUP="$DH_GITHUB_DUP/repo"; _dest_repo "$DR_GITHUB_DUP"
GITHUB_DUP_REMOTE="$DH_GITHUB_DUP/remote.git"; git init -q --bare "$GITHUB_DUP_REMOTE"
git -C "$DR_GITHUB_DUP" remote add origin "$GITHUB_DUP_REMOTE"
cat >"$DH_GITHUB_DUP/destinations.json" <<JSON
{"schemaVersion":1,"destinations":[{"id":"github","type":"dir","path":"$DH_GITHUB_DUP/pretend-github","keep":1}]}
JSON
GITHUB_DUP_OUT="$(_dest_env "$DH_GITHUB_DUP" "$DR_GITHUB_DUP" push)"

it "rejects a legacy github destination before it can duplicate the implicit origin"
assert_contains "$GITHUB_DUP_OUT" "implicit"
assert_eq "$(git -C "$GITHUB_DUP_REMOTE" rev-list --all --count 2>/dev/null)" "0"

# ── a dir destination receives the bundle ────────────────────────────────────
DH2="$(mktemp -d)"; DR2="$DH2/repo"; _dest_repo "$DR2"
DNAS="$DH2/nas"
cat >"$DH2/destinations.json" <<JSON
{"schemaVersion":1,"destinations":[{"id":"nas","type":"dir","path":"$DNAS","keep":2}]}
JSON
_dest_env "$DH2" "$DR2" push nas >/dev/null

it "push copies the bundle into the destination directory"
assert_eq "$(find "$DNAS" -maxdepth 1 -name 'omabackup-*.tar.zst' | wc -l)" "1"

it "and the copy is a real bundle, restorable on its own"
DB="$(find "$DNAS" -maxdepth 1 -name 'omabackup-*.tar.zst' | head -1)"
DX="$(mktemp -d)"; tar -C "$DX" -xf <(zstd -dc "$DB") 2>/dev/null
DC="$(mktemp -d)/out"; git clone -q "$DX/repo.bundle" "$DC" 2>/dev/null
assert_contains "$(git -C "$DC" show HEAD:configs/app/f.txt 2>/dev/null)" "one"

it "the destination is stamped, so retention knows it owns the directory"
[[ -f "$DNAS/.omabackup-destination" ]] && ok || fail "no stamp file written"

it "success is recorded in the destination's own state file"
[[ -n "$(_state_of "$DH2" '.lastSuccess' nas)" ]] && ok || fail "no lastSuccess recorded"

it "and a successful destination carries no error"
assert_eq "$(_state_of "$DH2" '.lastError // ""' nas)" ""

# The destination state writer also uses a predictable temporary name. If a
# shared state directory refuses its unlink, it must return failure before a
# redirect can follow a planted link outside the state tree.
DSH="$(mktemp -d)"; DSBIN="$DSH/bin"; mkdir -p "$DSH/state/destinations" "$DSH/outside" "$DSBIN"
printf 'sensitive\n' >"$DSH/outside/victim"
DSTMP="$DSH/state/destinations/nas.json.tmp"
ln -s "$DSH/outside/victim" "$DSTMP"
cat >"$DSBIN/rm" <<'SH'
#!/bin/bash
[[ "${!#}" == "$OMABACKUP_TEST_STATE_TMP" ]] && exit 1
exec /usr/bin/rm "$@"
SH
chmod +x "$DSBIN/rm"
DSRC=0
PATH="$DSBIN:$PATH" OMABACKUP_TEST_STATE_TMP="$DSTMP" OMABACKUP_STATE="$DSH/state" \
    bash -c 'source lib/destinations.sh; dest_state_write nas "{\"ok\":true}"' >/dev/null 2>&1 || DSRC=$?

it "a failed destination-state temp unlink does not write through its symlink"
[[ $DSRC -ne 0 && "$(cat "$DSH/outside/victim")" == sensitive ]] \
    && ok || fail "the state writer opened a temp link after its unlink failed"

# ── retention deletes only what it owns ──────────────────────────────────────
# A NAS folder is shared with other data and with other machines' bundles.
DH3="$(mktemp -d)"; DR3="$DH3/repo"; _dest_repo "$DR3"
DN3="$DH3/nas"; mkdir -p "$DN3"
HOSTN="$(hostname)"
printf 'stamped\n' >"$DN3/.omabackup-destination"
printf 'x\n' >"$DN3/omabackup-$HOSTN-20200101-000000.tar.zst"   # ours, old
printf 'x\n' >"$DN3/omabackup-$HOSTN-20200102-000000.tar.zst"   # ours, newer
printf 'x\n' >"$DN3/omabackup-otherbox-20200101-000000.tar.zst" # another machine
printf 'x\n' >"$DN3/notes.txt"                                   # not ours at all
cat >"$DH3/destinations.json" <<JSON
{"schemaVersion":1,"destinations":[{"id":"nas","type":"dir","path":"$DN3","keep":1}]}
JSON
_dest_env "$DH3" "$DR3" push nas >/dev/null

it "retention keeps only the newest N of this host's bundles"
assert_eq "$(find "$DN3" -maxdepth 1 -name "omabackup-$HOSTN-*.tar.zst" | wc -l)" "1"

it "and the one it kept is the newest, not whatever mtime said"
[[ ! -e "$DN3/omabackup-$HOSTN-20200101-000000.tar.zst" ]] && ok || fail "deleted the wrong one"

it "another machine's bundle in the same folder is untouched"
[[ -f "$DN3/omabackup-otherbox-20200101-000000.tar.zst" ]] && ok || fail "deleted another host's backup"

it "an unrelated file in the same folder is untouched"
[[ -f "$DN3/notes.txt" ]] && ok || fail "deleted a file that was never ours"

# ── an unstamped directory is never pruned ───────────────────────────────────
# This is the rule that turns "wrong path in a config file" from data loss into
# a no-op with an error.
DH4="$(mktemp -d)"; DR4="$DH4/repo"; _dest_repo "$DR4"
DN4="$DH4/somebodys-documents"; mkdir -p "$DN4"
printf 'x\n' >"$DN4/omabackup-$HOSTN-20200101-000000.tar.zst"
printf 'x\n' >"$DN4/omabackup-$HOSTN-20200102-000000.tar.zst"
# Called directly, with no stamp anywhere: the point is that prune itself
# refuses, not that push happens to stamp the directory before reaching it.
DPRUNE="$(OMABACKUP_ROOT="$PWD" bash -c '
    source lib/bundle.sh; source lib/destinations.sh
    prune_bundles "$1" "$2" 1 2>&1' _ "$DN4" "$HOSTN")"

it "pruning a directory with no stamp deletes nothing"
assert_eq "$(find "$DN4" -maxdepth 1 -name 'omabackup-*.tar.zst' | wc -l)" "2"

it "and says why instead of failing silently"
assert_contains "$DPRUNE" "stamp"

# ── one destination failing does not take the others down ────────────────────
DH5="$(mktemp -d)"; DR5="$DH5/repo"; _dest_repo "$DR5"
DGOOD="$DH5/good"
cat >"$DH5/destinations.json" <<JSON
{"schemaVersion":1,"destinations":[
 {"id":"broken","type":"dir","path":"/proc/cannot/write/here","keep":2},
 {"id":"good","type":"dir","path":"$DGOOD","keep":2}]}
JSON
DOUT5="$(_dest_env "$DH5" "$DR5" push)"
DRC5=$?

it "a destination that cannot be written records an error"
[[ -n "$(_state_of "$DH5" '.lastError // ""' broken)" ]] && ok || fail "no error recorded for the broken destination"

it "and gets a backoff so the timer stops hammering it"
[[ "$(_state_of "$DH5" '.nextAttemptAt // 0' broken)" -gt 0 ]] && ok || fail "no backoff recorded"

it "while the healthy destination still received its bundle"
assert_eq "$(find "$DGOOD" -maxdepth 1 -name 'omabackup-*.tar.zst' 2>/dev/null | wc -l)" "1"

it "push reports overall failure rather than a cheerful zero"
[[ $DRC5 -ne 0 ]] && ok || fail "push exited 0 with a destination in error"

# ── backoff is honoured by the timer, ignored by a human ─────────────────────
it "a destination still in backoff is skipped by a bare push"
assert_contains "$(_dest_env "$DH5" "$DR5" push)" "backoff"

it "but naming it explicitly retries immediately"
assert_not_contains "$(_dest_env "$DH5" "$DR5" push broken)" "backoff"

# ── github is a driver, not a step inside sync ───────────────────────────────
DH6="$(mktemp -d)"; DR6="$DH6/repo"; _dest_repo "$DR6"
DREMOTE="$DH6/remote.git"; git init -q --bare "$DREMOTE"
git -C "$DR6" remote add origin "$DREMOTE"
cat >"$DH6/destinations.json" <<'JSON'
{"schemaVersion":1,"destinations":[]}
JSON
_dest_env "$DH6" "$DR6" push github >/dev/null

it "the github driver actually pushes -- the half sync never did"
assert_eq "$(git -C "$DREMOTE" rev-list --all --count 2>/dev/null)" "1"

it "and records the push in its state file"
[[ -n "$(_state_of "$DH6" '.lastSuccess' github)" ]] && ok || fail "no lastSuccess for github"

# ── the remote must not be publicly readable before anything is pushed ───────
# docs/PLAN.md, "Phase 1 -- remote privacy and push decision gate" (T89). A
# dotfiles repo created public by accident receives every commit this tool
# makes, hourly, with nobody watching. The deny-list scanner cannot help: it
# looks for credential SHAPES, and a hostname, a VPN endpoint or a client's
# name in a config file has none. So `push` asks GitHub, anonymously, whether
# the repository is publicly readable, and only an answer of "no" (HTTP 404)
# lets the push go out.
#
# No spec here touches the network. `curl` is a PATH shim that records its own
# argv and prints the status code the fixture chose; `git push` is a shim that
# records that it was asked, so "nothing was pushed" is an observation and not
# an inference. A push URL under /repos/leaky/ always answers 200, which is how
# one fixture can hold a private fetch URL beside a public push URL.
REAL_GIT="$(command -v git)"

_gate_fixture() {  # _gate_fixture <home> <origin-url> <http-code> [curl-exit]
    local h="$1" url="$2" code="$3" cexit="${4:-0}"
    _dest_repo "$h/repo"
    git -C "$h/repo" remote add origin "$url"
    printf '{"schemaVersion":1,"destinations":[]}\n' >"$h/destinations.json"
    mkdir -p "$h/fake-bin"
    cat >"$h/fake-bin/curl" <<EOF
#!/bin/bash
printf '%s\n' "\$*" >>"$h/curl.calls"
if [[ "\$*" == */repos/leaky/* ]]; then printf '200'; exit 0; fi
printf '%s' "$code"
exit $cexit
EOF
    cat >"$h/fake-bin/git" <<EOF
#!/bin/bash
if [[ " \$* " == *" push origin HEAD "* ]]; then
    printf 'pushed\n' >>"$h/git.pushes"
    exit 0
fi
exec "$REAL_GIT" "\$@"
EOF
    chmod +x "$h/fake-bin/curl" "$h/fake-bin/git"
}

_gate_push() {  # _gate_push <home> [push args...]
    local h="$1"; shift
    PATH="$h/fake-bin:$PATH" _dest_env "$h" "$h/repo" push "$@"
}
_gate_accept() { _dest_env "$1" "$1/repo" remote accept; }

# public: HTTP 200 is the only proof there is, and it is proof of the wrong thing
PG1="$(mktemp -d)"; _gate_fixture "$PG1" 'https://github.com/user/dotfiles.git' 200
PG1_OUT="$(_gate_push "$PG1" github)"
PG1_RC=$?

it "a public GitHub remote (HTTP 200) is refused rather than pushed to"
[[ $PG1_RC -ne 0 ]] && ok || fail "push exited 0 against a publicly readable repository"

it "and git push is never invoked -- the refusal happens before the network write"
[[ ! -e "$PG1/git.pushes" ]] && ok || fail "git push ran against a public repository"

it "the wording says refusing, not warning"
assert_contains "$PG1_OUT" "refusing"

it "and the refusal is recorded as the github destination's own lastError"
assert_contains "$(_state_of "$PG1" '.lastError.message // ""' github)" "public"

it "and a refused push is never recorded as a success"
assert_eq "$(_state_of "$PG1" '.lastSuccess // ""' github)" ""

it "and it gets a backoff, so the hourly timer stops re-asking about a repo the user has to go fix"
assert_contains "$(_gate_push "$PG1")" "backoff"

# private or absent: HTTP 404 is the only answer that lets a push out
PG2="$(mktemp -d)"; _gate_fixture "$PG2" 'https://github.com/user/dotfiles.git' 404
_gate_push "$PG2" github >/dev/null
PG2_RC=$?

it "a remote that is not publicly readable (HTTP 404) is pushed to normally"
[[ $PG2_RC -eq 0 && -e "$PG2/git.pushes" ]] && ok || fail "rc=$PG2_RC, pushed=$([[ -e "$PG2/git.pushes" ]] && echo yes || echo no)"

it "and the push is recorded as a success with no error"
[[ -n "$(_state_of "$PG2" '.lastSuccess // ""' github)" && "$(_state_of "$PG2" '.lastError // "none"' github)" == none ]] \
    && ok || fail "state: $(cat "$PG2/.state/destinations/github.json" 2>/dev/null)"

it "the question asked is about exactly this repository, at the canonical API URL"
assert_contains "$(cat "$PG2/curl.calls" 2>/dev/null)" "https://api.github.com/repos/user/dotfiles"

it "each push probes afresh -- a previous run's answer never authorizes a later one"
sed -i "s/printf '%s' \"404\"/printf '%s' \"200\"/" "$PG2/fake-bin/curl"
rm -f "$PG2/git.pushes"
_gate_push "$PG2" github >/dev/null
[[ ! -e "$PG2/git.pushes" ]] && ok || fail "the second push went out on the first push's answer"

# inconclusive: anything else is not an answer, and no answer never authorizes a push
for PG3_CASE in "403 0 rate-limited" "500 0 server-error" "301 0 redirected" "000 7 no-network"; do
    read -r PG3_CODE PG3_EXIT PG3_NAME <<<"$PG3_CASE"
    PG3="$(mktemp -d)"; _gate_fixture "$PG3" 'https://github.com/user/dotfiles.git' "$PG3_CODE" "$PG3_EXIT"
    PG3_OUT="$(_gate_push "$PG3" github)"
    PG3_RC=$?

    it "an inconclusive probe ($PG3_NAME, HTTP $PG3_CODE) skips the push instead of guessing"
    [[ $PG3_RC -ne 0 && ! -e "$PG3/git.pushes" ]] && ok || fail "rc=$PG3_RC, pushed=$([[ -e "$PG3/git.pushes" ]] && echo yes || echo no)"

    it "and says skipped, so it cannot be mistaken for the public refusal ($PG3_NAME)"
    [[ "$PG3_OUT" == *skipped* && "$PG3_OUT" != *refusing* ]] && ok || fail "got: $PG3_OUT"
done

it "curl printing 000 AND exiting non-zero is one answer, not the string 000000"
PG3_MSG="$(_state_of "$PG3" '.lastError.message // ""' github)"
[[ "$PG3_MSG" == *"HTTP 000"* && "$PG3_MSG" != *000000* ]] && ok || fail "got: $PG3_MSG"

# A status code is only an answer if the transfer that carried it finished.
# Found by review (PR #1): curl can print 404 and STILL exit non-zero -- a
# connection cut after the status line, a timeout once the headers are in --
# and the first version never looked at curl's exit status at all, precisely
# to dodge the 000000 trap above. It dodged it by reading an incomplete 404 as
# permission to push.
PG3B="$(mktemp -d)"; _gate_fixture "$PG3B" 'https://github.com/user/dotfiles.git' 404 18
PG3B_OUT="$(_gate_push "$PG3B" github)"
PG3B_RC=$?

it "HTTP 404 from a curl that exited non-zero is inconclusive, not permission to push"
[[ $PG3B_RC -ne 0 && ! -e "$PG3B/git.pushes" && "$PG3B_OUT" == *skipped* ]] && ok \
    || fail "rc=$PG3B_RC pushed=$([[ -e "$PG3B/git.pushes" ]] && echo yes || echo no) out: $PG3B_OUT"

it "and the detail says the transfer failed, so a 404 in the log is not misread"
assert_contains "$(_state_of "$PG3B" '.lastError.message // ""' github)" "curl exit 18"

PG3C="$(mktemp -d)"; _gate_fixture "$PG3C" 'https://github.com/user/dotfiles.git' 200 18
PG3C_OUT="$(_gate_push "$PG3C" github)"

it "HTTP 200 from a curl that exited non-zero still never pushes"
[[ ! -e "$PG3C/git.pushes" ]] && ok || fail "pushed on an incomplete 200: $PG3C_OUT"

# a probe that hangs must not hang push: same bound, same reason, as git push's own
PG4="$(mktemp -d)"; _gate_fixture "$PG4" 'https://github.com/user/dotfiles.git' 404
printf '#!/bin/bash\nsleep 30\n' >"$PG4/fake-bin/curl"
PG4_START=$(date +%s)
PG4_OUT="$(OMABACKUP_REMOTE_PROBE_TIMEOUT_SEC=2 _gate_push "$PG4" github)"
PG4_ELAPSED=$(( $(date +%s) - PG4_START ))

it "a probe that hangs is killed by OMABACKUP_REMOTE_PROBE_TIMEOUT_SEC rather than hanging push itself"
(( PG4_ELAPSED < 20 )) && ok || fail "push took ${PG4_ELAPSED}s behind a hung probe"

it "and a killed probe is inconclusive -- nothing is pushed"
[[ ! -e "$PG4/git.pushes" && "$PG4_OUT" == *skipped* ]] && ok || fail "got: $PG4_OUT"

PG5="$(mktemp -d)"; _gate_fixture "$PG5" 'https://github.com/user/dotfiles.git' 404
OMABACKUP_REMOTE_PROBE_TIMEOUT_SEC='ten' _gate_push "$PG5" github >/dev/null

it "an OMABACKUP_REMOTE_PROBE_TIMEOUT_SEC that is not a positive decimal falls back to the safe default"
assert_contains "$(cat "$PG5/curl.calls" 2>/dev/null)" "--max-time 10 "

# the probe must be anonymous, or it answers the wrong question: an
# authenticated request returns 200 for the owner's own PRIVATE repository
it "the probe carries no Authorization header -- an authenticated 200 would invert the gate"
assert_not_contains "$(cat "$PG5/curl.calls" 2>/dev/null)" "uthorization"

it "and it does not read ~/.netrc, for the same reason"
assert_contains "$(cat "$PG5/curl.calls" 2>/dev/null)" "--no-netrc"

it "a proxy in the environment cannot answer the visibility question for us"
assert_contains "$(cat "$PG5/curl.calls" 2>/dev/null)" "--noproxy *"

it "a redirect is never followed -- a renamed repository is a different repository"
assert_contains "$(cat "$PG5/curl.calls" 2>/dev/null)" "--max-redirs 0"

# the origin URL is parsed, not trusted
for PG6_URL in 'http://github.com/o/r' 'https://GitHub.com/o/r' 'https://user@github.com/o/r' \
               'ssh://git@github.com:22/o/r' 'git@github.com:o/r.git' 'https://github.com./o/r/' \
               'ssh://git@ssh.github.com:443/o/r.git'; do
    PG6="$(mktemp -d)"; _gate_fixture "$PG6" "$PG6_URL" 404
    _gate_push "$PG6" github >/dev/null

    it "every spelling of a GitHub remote asks about the same owner/repo: $PG6_URL"
    assert_eq "$(awk '{print $NF}' "$PG6/curl.calls" 2>/dev/null)" "https://api.github.com/repos/o/r"
done

# Found by review (PR #1): git accepts more spellings of a GitHub remote than
# the first parser knew, and everything it did not know fell into "not GitHub",
# where the gate has nothing to say and the push goes out unasked. A
# transport-helper prefix (`https::https://github.com/o/r`) and the `git+ssh`/
# `ssh+git` aliases reach the same repository, so they are recognized and asked
# about like any other spelling.
for PG6B_URL in 'https::https://github.com/o/r' 'git+ssh://git@github.com/o/r.git' \
                'ssh+git://git@github.com/o/r' 'HTTPS://github.com/o/r'; do
    PG6B="$(mktemp -d)"; _gate_fixture "$PG6B" "$PG6B_URL" 404
    _gate_push "$PG6B" github >/dev/null

    it "a spelling git accepts is still GitHub, and is still asked about: $PG6B_URL"
    assert_eq "$(awk '{print $NF}' "$PG6B/curl.calls" 2>/dev/null)" "https://api.github.com/repos/o/r"
done

# What cannot be recognized is refused closed instead. curl and git both decode
# a percent-encoded host (`%67ithub.com` IS github.com on the wire), and a
# helper whose address is not a URL (`ext::...`) can reach anywhere at all. The
# gate cannot say which repository either one names, so neither is pushed to.
for PG6C_URL in 'https://%67ithub.com/o/r' 'https://github%2ecom/o/r' 'ssh://git@%67ithub.com/o/r' \
                'ext::ssh git@github.com %S o/r' 'ext::https://github.com/o/r'; do
    PG6C="$(mktemp -d)"; _gate_fixture "$PG6C" "$PG6C_URL" 404
    PG6C_OUT="$(_gate_push "$PG6C" github)"

    it "a remote whose host cannot be read plainly is never probed and never pushed to: $PG6C_URL"
    [[ ! -e "$PG6C/curl.calls" && ! -e "$PG6C/git.pushes" && "$PG6C_OUT" == *skipped* ]] \
        && ok || fail "probed=$([[ -e "$PG6C/curl.calls" ]] && echo yes || echo no) pushed=$([[ -e "$PG6C/git.pushes" ]] && echo yes || echo no) out: $PG6C_OUT"
done

# The host is what git connects to, and git (through curl) ends a URL's
# authority at the first `/`, `?` or `#`. dest_github_slug ended it at `/`
# only, then dropped everything up to the last `@` as userinfo, so in
# `https://evil.com?@github.com/o/r` it read the host as github.com while git
# connects to evil.com: GitHub was asked about o/r, a private or absent repo
# answered 404, and the push went to evil.com. `\` is refused with them,
# because some URL parsers read it as `/`. None of the three belongs in a
# hostname, so a URL with one before its first `/` is refused, not decoded.
for PG6D_URL in 'https://evil.com?@github.com/o/r' 'https://evil.com#@github.com/o/r' \
                'https://evil.com\@github.com/o/r' 'ssh://evil.com?@github.com/o/r' \
                'https://github.com?x/o/r'; do
    PG6D="$(mktemp -d)"; _gate_fixture "$PG6D" "$PG6D_URL" 404
    PG6D_OUT="$(_gate_push "$PG6D" github)"

    it "a remote whose authority holds ? # or \\ is never probed and never pushed to: $PG6D_URL"
    [[ ! -e "$PG6D/curl.calls" && ! -e "$PG6D/git.pushes" && "$PG6D_OUT" == *skipped* ]] \
        && ok || fail "probed=$([[ -e "$PG6D/curl.calls" ]] && echo yes || echo no) pushed=$([[ -e "$PG6D/git.pushes" ]] && echo yes || echo no) out: $PG6D_OUT"
done

# Two more places where the host git connects to is not the host this function
# read (review round omabackup-110, `omabackup-rev-2`, reproduced on git 2.56.0
# with a fake ssh that prints its arguments).
#   - `%2f` in the userinfo of an `ssh://` or `git://` URL. Git, not curl,
#     parses those, and it decodes the whole URL BEFORE it finds the end of the
#     host, so `ssh://evil.com%2f@github.com/o/r` connects to evil.com while
#     this function read github.com. A `%` is already refused in the host
#     because a second decoder has to agree with git's byte for byte; the same
#     reason applies to the userinfo, so a `%` anywhere in the authority is
#     refused.
#   - square brackets. Git strips them from the host, userinfo and all
#     (`git@[github.com]:o/r` reaches github.com, `[git@github.com]@evil.com:o/r`
#     reaches github.com too), while this function read `[github.com]`, a host
#     that is "positively not GitHub", so the push went to GitHub with no
#     probe. Brackets are refused unless they wrap a plain IPv6 literal, which
#     can never be github.com.
for PG6E_URL in 'ssh://evil.com%2f@github.com/o/r' 'git://evil.com%2f@github.com/o/r' \
                'https::ssh://evil.com%2f@github.com/o/r' 'ssh://%5bgit@github.com%5d@evil.com/o/r' \
                'git@[github.com]:o/r' '[git@github.com]:o/r' 'ssh://git@[github.com]/o/r' \
                'ssh://[git@github.com]@evil.com/o/r' '[git@github.com]@evil.com:o/r' \
                'ssh://evil.com/x@[github.com]/o/r' 'ssh://evil.com/x%40%5bgithub.com%5d/o/r' \
                'ssh://evil.com/x@%5BGITHUB.com%5D/o/r' 'evil.com:x/@[github.com]:o/r' \
                'git@evil.com:o/@[github.com]:r' \
                'https:///github.com/o/r' 'http:///github.com/o/r' 'https:////github.com/o/r' \
                'https://gıthub.com/o/r' 'https://ｇithub.com/o/r' 'foo::file:///github.com/o/r' \
                'https://github。com/o/r' 'https://GİTHUB.com/o/r' 'git@ｇithub.com:o/r'; do
    PG6E="$(mktemp -d)"; _gate_fixture "$PG6E" "$PG6E_URL" 404
    PG6E_OUT="$(_gate_push "$PG6E" github)"

    it "a remote whose host git or curl would read differently is never probed and never pushed to: $PG6E_URL"
    [[ ! -e "$PG6E/curl.calls" && ! -e "$PG6E/git.pushes" && "$PG6E_OUT" == *skipped* ]] \
        && ok || fail "probed=$([[ -e "$PG6E/curl.calls" ]] && echo yes || echo no) pushed=$([[ -e "$PG6E/git.pushes" ]] && echo yes || echo no) out: $PG6E_OUT"
done

# Git also looks for `@[` in everything AFTER the authority and strips the
# brackets (review round omabackup-111, `omabackup-rev-2`):
# `ssh://evil.com/x@[github.com]/o/r` reaches github.com while the host read
# was evil.com, so the push went to GitHub with no probe. The same holds for
# `%5b`/`%5d` in the path of an `ssh://` URL, after git's decode, and for the
# scp-like spellings. Curl does none of this, which is why the `%` rules above
# and these are for URLs git parses itself.
#
# Controls: curl parses an https URL and leaves its userinfo alone, so an
# encoded character there (an e-mail user, a DOMAIN%5Cuser login) must still
# reach the probe: refused when the repository is public, pushed when it is not.
PG6G="$(mktemp -d)"; _gate_fixture "$PG6G" 'https://a%40b.com@github.com/o/r' 404
_gate_push "$PG6G" github >/dev/null
it "an https remote with an encoded userinfo is still probed and pushed to when the repository is not public"
[[ -e "$PG6G/curl.calls" && -e "$PG6G/git.pushes" ]] && ok \
    || fail "probed=$([[ -e "$PG6G/curl.calls" ]] && echo yes || echo no) pushed=$([[ -e "$PG6G/git.pushes" ]] && echo yes || echo no)"

PG6H="$(mktemp -d)"; _gate_fixture "$PG6H" 'https://DOMAIN%5cuser@github.com/o/r' 200
PG6H_OUT="$(_gate_push "$PG6H" github)"
it "and the same remote is refused, not skipped, when the repository is public"
[[ ! -e "$PG6H/git.pushes" && "$PG6H_OUT" == *refusing* ]] && ok \
    || fail "pushed=$([[ -e "$PG6H/git.pushes" ]] && echo yes || echo no) out: $PG6H_OUT"

# Controls: a plain IPv6 literal still reads as "not GitHub", so once it is
# accepted (issue #15) it is pushed to unchanged, with no probe and no refusal.
for PG6F_URL in 'ssh://[::1]/o/r' 'ssh://git@[2001:db8::1]:2222/o/r' 'git@[::1]:o/r'; do
    PG6F="$(mktemp -d)"; _gate_fixture "$PG6F" "$PG6F_URL" 200
    _gate_accept "$PG6F" >/dev/null
    _gate_push "$PG6F" github >/dev/null

    it "an IPv6 literal origin, once accepted, is pushed to unchanged, with no probe: $PG6F_URL"
    [[ -e "$PG6F/git.pushes" && ! -e "$PG6F/curl.calls" ]] && ok \
        || fail "pushed=$([[ -e "$PG6F/git.pushes" ]] && echo yes || echo no) probed=$([[ -e "$PG6F/curl.calls" ]] && echo yes || echo no)"
done

# Controls (review omabackup-112): a bracket that is only part of a directory
# name is a path, not a host. These are not GitHub, so once accepted (issue
# #15) they are pushed to unchanged with no probe and no refusal.
for PG6I_URL in 'ssh://git@backup.example/archive[year]/r' 'git@backup.example:archive[year]/r' \
                'backup.example:archive[year]/r' 'file:///srv/archive[year]/r' \
                'git@[2001:db8::1]:archive/team@year/r' 'ssh://git@backup.example/archive[year]/team@year/r' \
                'git@backup.example:archive/team%40%5Byear/r'; do
    PG6I="$(mktemp -d)"; _gate_fixture "$PG6I" "$PG6I_URL" 200
    _gate_accept "$PG6I" >/dev/null
    _gate_push "$PG6I" github >/dev/null

    it "a bracket in a directory name is a path, so the origin, once accepted, is pushed to unchanged: $PG6I_URL"
    [[ -e "$PG6I/git.pushes" && ! -e "$PG6I/curl.calls" ]] && ok \
        || fail "pushed=$([[ -e "$PG6I/git.pushes" ]] && echo yes || echo no) probed=$([[ -e "$PG6I/curl.calls" ]] && echo yes || echo no)"
done

PG6J="$(mktemp -d)"; _gate_fixture "$PG6J" 'https://GİTHUB.com/o/r' 404
PG6J_OUT="$(LC_ALL=C.UTF-8 _gate_push "$PG6J" github)"
it "the host check gives the same answer under a UTF-8 locale"
[[ ! -e "$PG6J/curl.calls" && ! -e "$PG6J/git.pushes" && "$PG6J_OUT" == *skipped* ]] && ok \
    || fail "probed=$([[ -e "$PG6J/curl.calls" ]] && echo yes || echo no) pushed=$([[ -e "$PG6J/git.pushes" ]] && echo yes || echo no) out: $PG6J_OUT"

PG7="$(mktemp -d)"; _gate_fixture "$PG7" 'https://breno:ghp_PROBE_TOKEN@github.com/user/dotfiles.git' 200
PG7_OUT="$(_gate_push "$PG7" github)"

it "a credential in the remote URL never reaches the probe, the terminal or the state file"
[[ "$(cat "$PG7/curl.calls")" != *ghp_PROBE_TOKEN* && "$PG7_OUT" != *ghp_PROBE_TOKEN* \
    && "$(cat "$PG7/.state/destinations/github.json")" != *ghp_PROBE_TOKEN* ]] && ok || fail "the token leaked"

for PG8_URL in 'https://github.com/o/r/..' 'https://github.com//o/r' 'https://github.com/o'; do
    PG8="$(mktemp -d)"; _gate_fixture "$PG8" "$PG8_URL" 404
    PG8_OUT="$(_gate_push "$PG8" github)"

    it "a GitHub remote that does not reduce to exactly owner/repo is never probed and never pushed to: $PG8_URL"
    [[ ! -e "$PG8/curl.calls" && ! -e "$PG8/git.pushes" && "$PG8_OUT" == *skipped* ]] \
        && ok || fail "probed=$([[ -e "$PG8/curl.calls" ]] && echo yes || echo no) out: $PG8_OUT"
done

# ── one reading of a remote URL, shared by the GitHub gate and the trust record ─
# Issue #15: a remote that is not GitHub is pushed to only once `remote accept`
# has recorded it, and the record has to name the remote the way the gate reads
# it. Two parsers would be two places to disagree about what a URL means, so
# dest_remote_normal is built on the same split as dest_github_slug and refuses
# the same things. The normal form drops userinfo, because the record is a file
# on disk and a token in it would outlive the remote it came from.
_norm() { bash -c 'source lib/destinations.sh; dest_remote_normal "$1"' _ "$1"; }
_norm_class() { bash -c 'source lib/destinations.sh; dest_remote_class "$(dest_remote_normal "$1")"' _ "$1"; }
_class() { bash -c 'source lib/destinations.sh; dest_remote_class "$1"' _ "$1"; }

for RN_URL in 'ssh://u@nas.lan/x/r.git' 'u@nas.lan:/x/r.git' 'ssh://u:pw@nas.lan/x/r.git/'; do
    it "every spelling of one NAS remote normalizes to one string: $RN_URL"
    assert_eq "$(_norm "$RN_URL")" "ssh://u@nas.lan/x/r.git"
done

# SSH picks its `Host` block from the name exactly as written, so `nas`, `NAS`
# and `nas.` can reach three machines. Folding them would carry one accept over
# to another destination (review omabackup-124).
it "a host keeps its case and trailing dot, so one accept never covers another SSH name"
assert_eq "$(_norm 'NAS:r')" "ssh://NAS/~/r"
assert_eq "$(_norm 'nas.:r')" "ssh://nas./~/r"
assert_eq "$(_norm 'ssh://NAS.lan./r')" "ssh://NAS.lan./r"

it "and GitHub is still recognized in any case and with a trailing dot"
assert_eq "$(_class 'git@GitHub.com.:o/r.git')" "github"
assert_eq "$(_norm_class 'git@GitHub.com.:o/r.git')" "github"

it "an SSH alias with an underscore can be normalized, so it can be accepted"
assert_eq "$(_norm 'git@my_nas:r')" "ssh://git@my_nas/~/r"
assert_eq "$(_norm_class 'git@my_nas:r')" "host"
RN_OUT="$(_norm 'ssh://-oProxy/r')"; RN_RC=$?
[[ $RN_RC -eq 2 && -z "$RN_OUT" ]] && ok || fail "a leading dash was accepted: rc=$RN_RC out=$RN_OUT"

# Over SSH the user name decides whose home `~/r` is in, and it is never a
# credential, so it stays (review). Over HTTPS a user name can be a token, so
# it goes, with the password, every time.
it "two users' home-relative repositories on one host never normalize to one string"
assert_eq "$(_norm 'alice@nas.lan:r.git')" "ssh://alice@nas.lan/~/r.git"
assert_eq "$(_norm 'bob@nas.lan:r.git')" "ssh://bob@nas.lan/~/r.git"

it "an HTTPS user name is dropped, because it can itself be a token"
assert_eq "$(_norm 'https://ghp_tok@nas.lan/r.git')" "https://nas.lan/r.git"

# Only GitHub treats `r` and `r.git` as one repository. On a NAS they can be two
# directories, and an scp-like `host:x/r` is relative to the login's home while
# `ssh://host/x/r` is absolute -- git itself reads them that way. A record that
# folded either pair together would trust a repository nobody looked at.
it "a path on another host keeps its .git, because r and r.git can be two repositories"
assert_eq "$(_norm 'ssh://nas.lan/x/r')" "ssh://nas.lan/x/r"

it "an scp-like relative path is home-relative, not the same as the absolute one"
assert_eq "$(_norm 'nas.lan:x/r.git')" "ssh://nas.lan/~/x/r.git"

it "a port is part of the address and survives normalization"
assert_eq "$(_norm 'ssh://git@nas.lan:2222/x/r.git')" "ssh://git@nas.lan:2222/x/r.git"

# An IPv6 literal is a host like any other: read up to its closing bracket, not
# up to its first colon, or `git@[::1]:o/r` named the host `[` and could never
# be accepted.
it "an IPv6 literal host and its port survive normalization"
assert_eq "$(_norm 'ssh://git@[2001:DB8::1]:2222/o/r')" "ssh://git@[2001:DB8::1]:2222/o/r"
it "an scp-like IPv6 remote is home-relative like any other scp-like remote"
assert_eq "$(_norm 'git@[::1]:o/r')" "ssh://git@[::1]/~/o/r"
it "an IPv6 literal host is printed whole, brackets and all"
assert_eq "$(bash -c 'source lib/destinations.sh; dest_remote_host "ssh://git@[::1]:2222/~/o/r"')" "[::1]"

it "userinfo never survives normalization"
RN_TOK="$(_norm 'https://u:tok3n@nas.lan/r.git')"
assert_eq "$RN_TOK" "https://nas.lan/r.git"
assert_not_contains "$RN_TOK" "tok3n"

it "a transport helper stays in the normal form, so trusting one address never trusts another helper at it"
assert_eq "$(_norm 'foo::https://nas.lan/r.git')" "foo::https://nas.lan/r.git"

for RN_BAD in 'ext::ssh nas.lan %S r' 'https://nas%2elan/r' 'foo::bar' 'relative/path.git' 'https:///r' \
              'ssh://nas.lan/x/../r.git' 'ssh://nas.lan//r.git' 'file://nas.lan/srv/b.git' \
              'https://evil.com?@github.com/o/r' 'https://evil.com#@github.com/o/r' \
              'foo::file:///srv/b.git' 'foo::https:///r'; do
    it "a URL the GitHub gate cannot read cannot be normalized either: $RN_BAD"
    RN_OUT="$(_norm "$RN_BAD")"; RN_RC=$?
    [[ $RN_RC -eq 2 && -z "$RN_OUT" ]] && ok || fail "rc=$RN_RC out=$RN_OUT"
done

for RN_LOCAL in '/srv/b.git' 'file:///srv/b.git' '/srv/b.git/'; do
    it "a local bare repository normalizes to a file URL and is classed local: $RN_LOCAL"
    assert_eq "$(_norm "$RN_LOCAL")" "file:///srv/b.git"
    assert_eq "$(_norm_class "$RN_LOCAL")" "local"
done

# The gate classes the URL as git has it; status classes the normal form. Both
# are pinned, so a bug on either path shows (review).
it "a GitHub remote is classed github, whatever its spelling, as git has it and normalized"
assert_eq "$(_class 'git@GitHub.com:o/r.git')" "github"
assert_eq "$(_class 'https::https://github.com/o/r')" "github"
assert_eq "$(_norm_class 'git@GitHub.com:o/r.git')" "github"

it "any other host is classed host, lookalikes included, as git has it and normalized"
assert_eq "$(_class 'ssh://nas.lan/x/r')" "host"
assert_eq "$(_class 'https://github.com.attacker.net/o/r')" "host"
assert_eq "$(_norm_class 'https://github.com.attacker.net/o/r')" "host"

it "a URL that cannot be read is classed unreadable, never local or github"
assert_eq "$(_class 'https://evil.com?@github.com/o/r')" "unreadable"
assert_eq "$(_class 'foo::file:///srv/b.git')" "unreadable"
assert_eq "$(_class 'foo::https:///r')" "unreadable"

it "the host of a normalized remote is printed without scheme, port or path"
assert_eq "$(bash -c 'source lib/destinations.sh; dest_remote_host "ssh://nas.lan:2222/x/r"')" "nas.lan"

# git push origin HEAD sends to EVERY push URL, so every one of them is asked about
PG9="$(mktemp -d)"; _gate_fixture "$PG9" 'https://github.com/user/dotfiles.git' 404
git -C "$PG9/repo" remote set-url --add --push origin 'https://github.com/user/dotfiles.git'
git -C "$PG9/repo" remote set-url --add --push origin 'https://github.com/leaky/mirror.git'
PG9_OUT="$(_gate_push "$PG9" github)"

it "a second push URL that is public refuses the push, however private the first one is"
[[ ! -e "$PG9/git.pushes" && "$PG9_OUT" == *refusing* ]] && ok || fail "got: $PG9_OUT"

# the gate is scoped to GitHub, and to push
PG10="$(mktemp -d)"; _gate_fixture "$PG10" 'https://github.com.attacker.net/o/r.git' 200
_gate_push "$PG10" github >/dev/null

it "a lookalike host (github.com.attacker.net) is not treated as GitHub -- nothing is asked about a repo that is not there"
[[ ! -e "$PG10/curl.calls" ]] && ok || fail "probed: $(cat "$PG10/curl.calls")"

PG11="$(mktemp -d)"; _gate_fixture "$PG11" "$PG11/remote.git" 200
git init -q --bare "$PG11/remote.git"
_gate_push "$PG11" github >/dev/null
PG11_RC=$?

it "a non-GitHub origin is pushed to unchanged -- no probe runs and curl is never invoked"
[[ $PG11_RC -eq 0 && -e "$PG11/git.pushes" && ! -e "$PG11/curl.calls" ]] && ok \
    || fail "rc=$PG11_RC pushed=$([[ -e "$PG11/git.pushes" ]] && echo yes || echo no) probed=$([[ -e "$PG11/curl.calls" ]] && echo yes || echo no)"

PG12="$(mktemp -d)"; _gate_fixture "$PG12" 'https://github.com/user/dotfiles.git' 200
cat >"$PG12/destinations.json" <<JSON
{"schemaVersion":1,"destinations":[{"id":"nas","type":"dir","path":"$PG12/nas","keep":2}]}
JSON
_gate_push "$PG12" >/dev/null
PG12_RC=$?

it "a refused github remote does not stop a healthy dir destination from receiving its bundle"
[[ -n "$(find "$PG12/nas" -name 'omabackup-*' 2>/dev/null)" ]] && ok || fail "the nas destination received nothing"

it "and push still reports overall failure rather than a cheerful zero"
[[ $PG12_RC -ne 0 ]] && ok || fail "push exited 0 with the github destination refused"

# ── a host that is not GitHub is pushed to only once it is accepted ──────────
# Issue #15. The gate above can only ask GitHub about GitHub, so every other
# host used to be pushed to unasked. Now it is refused until `omabackup remote
# accept` records the exact fetch URL and pushurl set, and any change to either
# needs a new accept. PG11 above stays as it is: a local path is not a host and
# is still pushed to with no record, the same trust as a `dir` destination.
_pushed() { [[ -e "$1/git.pushes" ]] && printf yes || printf no; }

TR_READ="$(mktemp -d)"; _gate_fixture "$TR_READ" 'https://github.com/user/dotfiles.git' 404
sed -i '2i\if [[ "$*" == *" remote get-url origin" ]]; then exit 1; fi' "$TR_READ/fake-bin/git"
TR_READ_STATUS="$(PATH="$TR_READ/fake-bin:$PATH" _dest_env "$TR_READ" "$TR_READ/repo" status --json)"
it "status reports an unreadable origin when Git cannot read its fetch URL"
assert_eq "$(jq -r '.config.github.trust.state' <<<"$TR_READ_STATUS")" "unreadable-remote"
TR_READ_OUT="$(_gate_push "$TR_READ" github)"; TR_READ_RC=$?
it "push stops before probing or sending when Git cannot read the fetch URL"
[[ $TR_READ_RC -ne 0 && ! -e "$TR_READ/git.pushes" && ! -e "$TR_READ/curl.calls" \
    && "$TR_READ_OUT" == *"could not read the fetch and push URLs"* ]] && ok \
    || fail "rc=$TR_READ_RC pushed=$(_pushed "$TR_READ") out: $TR_READ_OUT"

# The same read, failing on the push URLs instead: an accepted host whose
# pushurl Git cannot read is not still trusted on the strength of the fetch URL.
TR_PREAD="$(mktemp -d)"; _gate_fixture "$TR_PREAD" 'ssh://nas.lan/backup.git' 404
_gate_accept "$TR_PREAD" >/dev/null
sed -i '2i\if [[ "$*" == *"remote get-url --push --all origin" ]]; then exit 1; fi' "$TR_PREAD/fake-bin/git"
TR_PREAD_OUT="$(_gate_push "$TR_PREAD" github)"; TR_PREAD_RC=$?
it "an accepted origin is not pushed to when Git cannot read its push URLs"
[[ $TR_PREAD_RC -ne 0 && ! -e "$TR_PREAD/git.pushes" \
    && "$TR_PREAD_OUT" == *"could not read the fetch and push URLs"* ]] && ok \
    || fail "rc=$TR_PREAD_RC pushed=$(_pushed "$TR_PREAD") out: $TR_PREAD_OUT"

# remote accept reads through the same helper: an origin it cannot read is
# refused, and no record is written that a later readable origin could match.
TR_AREAD="$(mktemp -d)"; _gate_fixture "$TR_AREAD" 'ssh://nas.lan/backup.git' 404
sed -i '2i\if [[ "$*" == *" remote get-url origin" ]]; then exit 1; fi' "$TR_AREAD/fake-bin/git"
TR_AREAD_OUT="$(PATH="$TR_AREAD/fake-bin:$PATH" _gate_accept "$TR_AREAD" 2>&1)"; TR_AREAD_RC=$?
it "remote accept refuses an origin whose URLs Git cannot read, and records nothing"
[[ $TR_AREAD_RC -ne 0 && "$TR_AREAD_OUT" == *"could not be read"* \
    && ! -s "$TR_AREAD/.state/push-trust.json" ]] && ok \
    || fail "rc=$TR_AREAD_RC out: $TR_AREAD_OUT"

# Control: a repository with no origin at all is still "none", not unreadable.
TR_NONE="$(mktemp -d)"; _gate_fixture "$TR_NONE" 'https://github.com/user/dotfiles.git' 404
git -C "$TR_NONE/repo" remote remove origin
it "status still reports none, not unreadable, for a repository with no origin"
assert_eq "$(PATH="$TR_NONE/fake-bin:$PATH" _dest_env "$TR_NONE" "$TR_NONE/repo" status --json \
    | jq -r '.config.github.trust.state')" "none"

TR1="$(mktemp -d)"; _gate_fixture "$TR1" 'ssh://nas.lan/backup.git' 404
TR1_OUT="$(_gate_push "$TR1" github)"; TR1_RC=$?

it "an origin on a host that is not GitHub is refused until it is accepted -- git push never runs and curl is never asked"
[[ $TR1_RC -ne 0 && ! -e "$TR1/git.pushes" && ! -e "$TR1/curl.calls" ]] && ok \
    || fail "rc=$TR1_RC pushed=$(_pushed "$TR1") probed=$([[ -e "$TR1/curl.calls" ]] && echo yes || echo no)"

it "and the refusal names the host and the command that accepts it"
assert_contains "$TR1_OUT" "origin points at nas.lan, which is not GitHub and not trusted"
assert_contains "$TR1_OUT" "omabackup remote accept"

TR1_ACC="$(_gate_accept "$TR1")"; TR1_ACC_RC=$?
TR1_OUT2="$(_gate_push "$TR1" github)"; TR1_RC2=$?

it "once accepted, the same origin is pushed to and curl is still never asked"
[[ $TR1_ACC_RC -eq 0 && $TR1_RC2 -eq 0 && -e "$TR1/git.pushes" && ! -e "$TR1/curl.calls" ]] && ok \
    || fail "accept rc=$TR1_ACC_RC ($TR1_ACC) push rc=$TR1_RC2 pushed=$(_pushed "$TR1") out: $TR1_OUT2"

it "accepting says what it is and is not: trusted by you, not proven private"
assert_contains "$TR1_ACC" "nas.lan; it is trusted by you, not proven private"

TR3="$(mktemp -d)"; _gate_fixture "$TR3" 'https://u:tok3n@nas.lan/r.git' 404
TR3_ACC="$(_gate_accept "$TR3")"
TR3_FILE="$TR3/.state/push-trust.json"

it "the trust record is 0600 and holds no userinfo"
assert_eq "$(stat -c %a "$TR3_FILE" 2>/dev/null)" "600"
assert_not_contains "$(cat "$TR3_FILE" 2>/dev/null)" "tok3n"
assert_not_contains "$TR3_ACC" "tok3n"
assert_eq "$(jq -r '.entries[0].kind' "$TR3_FILE" 2>/dev/null)" "unsupported-host"
assert_eq "$(jq -r '.entries[0].fetch' "$TR3_FILE" 2>/dev/null)" "https://nas.lan/r.git"

TR4="$(mktemp -d)"; _gate_fixture "$TR4" 'ssh://nas.lan/backup.git' 404
_gate_accept "$TR4" >/dev/null
git -C "$TR4/repo" remote set-url --add --push origin 'ssh://nas.lan/backup.git'
git -C "$TR4/repo" remote set-url --add --push origin 'ssh://other.lan/copy.git'
TR4_OUT="$(_gate_push "$TR4" github)"

it "a pushurl added after accepting is refused until accepted again"
[[ ! -e "$TR4/git.pushes" && "$TR4_OUT" == *"not trusted"* ]] && ok || fail "pushed=$(_pushed "$TR4") out: $TR4_OUT"
_gate_accept "$TR4" >/dev/null
_gate_push "$TR4" github >/dev/null

it "and after a second accept it is pushed to"
[[ -e "$TR4/git.pushes" ]] && ok || fail "not pushed after re-accepting"

TR5="$(mktemp -d)"; _gate_fixture "$TR5" 'ssh://nas.lan/backup.git' 404
git -C "$TR5/repo" remote set-url --add --push origin 'ssh://nas.lan/backup.git'
_gate_accept "$TR5" >/dev/null
git -C "$TR5/repo" remote set-url origin 'ssh://nas.lan/elsewhere.git'
TR5_OUT="$(_gate_push "$TR5" github)"

it "a new fetch URL after accepting is refused until accepted again, even with the pushurls unchanged"
[[ ! -e "$TR5/git.pushes" && "$TR5_OUT" == *"not trusted"* ]] && ok || fail "pushed=$(_pushed "$TR5") out: $TR5_OUT"

TR6="$(mktemp -d)"; _gate_fixture "$TR6" 'ssh://nas.lan/a.git' 404
_gate_accept "$TR6" >/dev/null
git -C "$TR6/repo" remote set-url origin 'ssh://nas.lan/b.git'
TR6_OUT="$(_gate_push "$TR6" github)"

it "accepting one repository on a host does not trust another on the same host"
[[ ! -e "$TR6/git.pushes" && "$TR6_OUT" == *"not trusted"* ]] && ok || fail "pushed=$(_pushed "$TR6") out: $TR6_OUT"

for TR_SPELL in 'nas.:a.git' 'NAS:a.git'; do
    TR_SP="$(mktemp -d)"; _gate_fixture "$TR_SP" 'nas:a.git' 404
    _gate_accept "$TR_SP" >/dev/null
    git -C "$TR_SP/repo" remote set-url origin "$TR_SPELL"
    TR_SP_OUT="$(_gate_push "$TR_SP" github)"
    it "an accepted SSH name does not cover another spelling of it: $TR_SPELL"
    [[ ! -e "$TR_SP/git.pushes" && "$TR_SP_OUT" == *"not trusted"* ]] && ok \
        || fail "pushed=$(_pushed "$TR_SP") out: $TR_SP_OUT"
done

TR_US="$(mktemp -d)"; _gate_fixture "$TR_US" 'git@my_nas:dotfiles.git' 404
_gate_accept "$TR_US" >/dev/null; TR_US_ACC_RC=$?
TR_US_OUT="$(_gate_push "$TR_US" github)"
it "an origin on an SSH alias with an underscore is pushed to once accepted"
[[ $TR_US_ACC_RC -eq 0 && -e "$TR_US/git.pushes" ]] && ok \
    || fail "accept rc=$TR_US_ACC_RC pushed=$(_pushed "$TR_US") out: $TR_US_OUT"

TR7="$(mktemp -d)"; _gate_fixture "$TR7" 'ssh://nas.lan/backup.git' 404
git -C "$TR7/repo" remote set-url --add --push origin 'ssh://nas.lan/backup.git'
git -C "$TR7/repo" remote set-url --add --push origin 'https://github.com/leaky/mirror.git'
TR7_ACC_RC=0; _gate_accept "$TR7" >/dev/null || TR7_ACC_RC=$?
TR7_OUT="$(_gate_push "$TR7" github)"

it "an accepted NAS beside a public GitHub push URL is still refused as public"
[[ $TR7_ACC_RC -eq 0 && ! -e "$TR7/git.pushes" && "$TR7_OUT" == *"publicly readable"* ]] && ok \
    || fail "accept rc=$TR7_ACC_RC pushed=$(_pushed "$TR7") out: $TR7_OUT"

for TR8_BAD in 'ext::ssh nas.lan %S r' 'https://nas%2elan/r.git'; do
    TR8="$(mktemp -d)"; _gate_fixture "$TR8" 'ssh://nas.lan/backup.git' 404
    git -C "$TR8/repo" remote set-url --add --push origin "$TR8_BAD"
    TR8_ACC="$(_gate_accept "$TR8")"; TR8_ACC_RC=$?
    TR8_OUT="$(_gate_push "$TR8" github)"

    it "remote accept refuses a URL it cannot read, writes nothing, and push stays refused: $TR8_BAD"
    [[ $TR8_ACC_RC -ne 0 && ! -e "$TR8/.state/push-trust.json" && ! -e "$TR8/git.pushes" ]] && ok \
        || fail "accept rc=$TR8_ACC_RC ($TR8_ACC) record=$([[ -e "$TR8/.state/push-trust.json" ]] && echo yes || echo no) pushed=$(_pushed "$TR8") out: $TR8_OUT"
done

# A record this version cannot read whole trusts nothing. Hand-edited, written
# by a later version, or open to other users: refused, with a reason, never a
# crash and never a pass.
for TR9_CASE in notjson extrafield unknownkind groupwritable; do
    TR9="$(mktemp -d)"; _gate_fixture "$TR9" 'ssh://nas.lan/backup.git' 404
    _gate_accept "$TR9" >/dev/null
    TR9_FILE="$TR9/.state/push-trust.json"
    case "$TR9_CASE" in
        notjson)       printf 'not json\n' >"$TR9_FILE" ;;
        extrafield)    jq -c '.entries[0].note = "x"' "$TR9_FILE" >"$TR9_FILE.n" && cat "$TR9_FILE.n" >"$TR9_FILE" ;;
        unknownkind)   jq -c '.entries[0].kind = "github-pin"' "$TR9_FILE" >"$TR9_FILE.n" && cat "$TR9_FILE.n" >"$TR9_FILE" ;;
        groupwritable) chmod 664 "$TR9_FILE" ;;
    esac
    TR9_OUT="$(_gate_push "$TR9" github)"

    it "a trust record that cannot be read whole trusts nothing, and says so: $TR9_CASE"
    [[ ! -e "$TR9/git.pushes" && "$TR9_OUT" == *"push trust record"*"could not be read"* ]] && ok \
        || fail "pushed=$(_pushed "$TR9") out: $TR9_OUT"
done

TR10="$(mktemp -d)"; _gate_fixture "$TR10" 'https://github.com/user/dotfiles.git' 404
TR10_OUT="$(_gate_accept "$TR10")"; TR10_RC=$?
TR10L="$(mktemp -d)"; _gate_fixture "$TR10L" "$TR10L/remote.git" 404
TR10L_OUT="$(_gate_accept "$TR10L")"

TR12="$(mktemp -d)"; _gate_fixture "$TR12" 'https://github.com/user/dotfiles.git' 404
git -C "$TR12/repo" remote set-url --add --push origin 'https://github.com/user/dotfiles.git'
git -C "$TR12/repo" remote set-url --add --push origin 'foo::https:///x'
TR12_OUT="$(_gate_push "$TR12" github)"

it "a push URL that cannot be read is refused even beside a private GitHub one -- cannot tell is never nothing to check"
[[ ! -e "$TR12/git.pushes" && "$TR12_OUT" == *skipped* ]] && ok || fail "pushed=$(_pushed "$TR12") out: $TR12_OUT"

it "remote accept when nothing needs a record writes none and says so -- GitHub, and a local path"
[[ $TR10_RC -eq 0 && "$TR10_OUT" == *"Nothing to accept"* && ! -e "$TR10/.state/push-trust.json" \
   && "$TR10L_OUT" == *"Nothing to accept"* && ! -e "$TR10L/.state/push-trust.json" ]] && ok \
    || fail "github: rc=$TR10_RC $TR10_OUT / local: $TR10L_OUT"

it "remote with no subcommand, or another one, prints its usage and fails"
TR11_A="$(_dest_env "$TR10" "$TR10/repo" remote)"; TR11_A_RC=$?
TR11_B="$(_dest_env "$TR10" "$TR10/repo" remote trust)"; TR11_B_RC=$?
[[ $TR11_A_RC -ne 0 && $TR11_B_RC -ne 0 && "$TR11_A" == *"usage: omabackup remote accept"* \
   && "$TR11_B" == *"usage: omabackup remote accept"* ]] && ok || fail "got: $TR11_A / $TR11_B"

it "remote accept takes no flags"
assert_contains "$(_dest_env "$TR1" "$TR1/repo" remote accept --force)" "unknown flag for remote accept"

# A remote URL may contain a credential, and a failed Git transport commonly
# repeats that URL in stderr. `_push_github` captures stderr as its destination
# detail, so this fixture makes sure the captured detail cannot become a
# persistent lastError or a terminal leak.
DH6E="$(mktemp -d)"; DR6E="$DH6E/repo"; _dest_repo "$DR6E"
git -C "$DR6E" remote add origin 'https://breno:ghp_ERROR_TOKEN@github.com/user/dotfiles.git'
printf '{"schemaVersion":1,"destinations":[]}\n' >"$DH6E/destinations.json"
GH_FAIL_BIN="$DH6E/fake-bin"; mkdir -p "$GH_FAIL_BIN"
REAL_GIT="$(command -v git)"
cat >"$GH_FAIL_BIN/git" <<EOF
#!/bin/bash
if [[ " \$* " == *" push origin HEAD "* ]]; then
    printf "fatal: unable to access 'https://breno:ghp_ERROR_TOKEN@github.com/user/dotfiles.git/': network down\\n"
    exit 1
fi
exec "$REAL_GIT" "\$@"
EOF
chmod +x "$GH_FAIL_BIN/git"
# This origin is a github.com URL, so the privacy gate asks about it before git
# push runs. Answer "not publicly readable" here: the spec is about what git's
# own failure output does afterwards, and no spec may reach the real network.
printf '#!/bin/bash\nprintf 404\n' >"$GH_FAIL_BIN/curl"; chmod +x "$GH_FAIL_BIN/curl"
GH_ERROR_OUT="$(PATH="$GH_FAIL_BIN:$PATH" HOME="$DH6E" OMABACKUP_GROUPS="$PWD/groups.default.json" \
    OMABACKUP_STATE="$DH6E/.state" OMABACKUP_REPO="$DR6E" \
    OMABACKUP_DESTINATIONS="$DH6E/destinations.json" XDG_RUNTIME_DIR=/nonexistent \
    "$OB" push github 2>&1)"

it "redacts credentials from a failed GitHub push before terminal or state output"
assert_not_contains "$GH_ERROR_OUT" "ghp_ERROR_TOKEN"
assert_not_contains "$(_state_of "$DH6E" '.lastError.message // ""' github)" "ghp_ERROR_TOKEN"

GH_CONTROL_BIN="$DH6E/fake-control-bin"; mkdir -p "$GH_CONTROL_BIN"
cat >"$GH_CONTROL_BIN/git" <<EOF
#!/bin/bash
if [[ " \$* " == *" push origin HEAD "* ]]; then
    printf '\033[2J\033[31mnetwork down\033[0m\n'
    exit 1
fi
exec "$REAL_GIT" "\$@"
EOF
chmod +x "$GH_CONTROL_BIN/git"
# Same github.com origin, so the same stand-in answer from the privacy gate.
cp "$GH_FAIL_BIN/curl" "$GH_CONTROL_BIN/curl"
GH_CONTROL_OUT="$(PATH="$GH_CONTROL_BIN:$PATH" HOME="$DH6E" OMABACKUP_GROUPS="$PWD/groups.default.json" \
    OMABACKUP_STATE="$DH6E/.state-control" OMABACKUP_REPO="$DR6E" \
    OMABACKUP_DESTINATIONS="$DH6E/destinations.json" XDG_RUNTIME_DIR=/nonexistent \
    "$OB" push github 2>&1)"

# Round omabackup-43: git's own output is no longer surfaced live at all
# (see _push_github's own comment for why three rounds of pipe-order
# tuning could not make memory-bound + credential-safe + live-diagnostic
# hold simultaneously, and the user's own call to drop the third
# property). This test's original concern -- git's own control characters
# must never reach a terminal unsanitized -- now applies to the LOG entry
# _push_github writes instead, since that is the only place git's own
# text still goes.
it "the terminal push failure message is now the fixed, generic form -- git's own text does not reach it"
assert_not_contains "$GH_CONTROL_OUT" "network down"
assert_contains "$GH_CONTROL_OUT" "see log for details"

it "sanitizes Git transport controls before writing a push failure to the log"
GH_CONTROL_LOG="$DH6E/.state-control/log/omabackup-$(date +%F).log"
[[ -f "$GH_CONTROL_LOG" ]] && ok || fail "expected a log entry for the failed push at $GH_CONTROL_LOG"
GH_CONTROL_LINE="$(command grep -F 'network down' -- "$GH_CONTROL_LOG" || true)"
assert_not_contains "$GH_CONTROL_LINE" $'\033'
assert_contains "$GH_CONTROL_LINE" "network down"

# ── review round omabackup-43 (both reviewers): three prior designs each
# leaked a credential through a different mechanism -- swept across the
# exact cap range where each one broke, to prove this design does not ──────
#
# Round omabackup-44 (both reviewers, independently): this sweep originally
# inspected `$GHSWEEP_OUT` (the CLI's own stdout) and `.lastError.message`
# -- but the round-43 redesign already made both of those safe BY
# CONSTRUCTION (the terminal only ever prints the fixed generic string; see
# "the terminal push failure message is now the fixed, generic form" above).
# The sweep passed at every cap while the real bug -- the truncation guard
# using `${#raw}` instead of the file's own `stat` size, so it never fired
# on git's always-newline-terminated output -- put the full token in the
# LOG at caps 33-37 the whole time. Fixed the same way the guard itself
# was fixed: inspect where git's text actually goes now.
#
# This spec and the six `_push_github` failure specs after it used to point
# origin at https://example.invalid, a host that is not GitHub, so the privacy
# gate had nothing to ask and stepped aside. That worked only because the gate
# ignored every host but GitHub, and issue #15 closes exactly that gap: once an
# unknown host is refused before `git push` runs, a spec like "the token never
# reaches the log" would keep passing with nothing pushed and nothing logged.
# So each fixture now drives a private github.com remote, answered "not
# publicly readable" by a 404 curl shim (the same stand-in as the redaction
# spec above), and its fake git touches git.pushes when asked to push. Where a
# spec's own assertions could not tell a refusal from the failure it tests,
# it also checks that file.
GHSWEEPH="$(mktemp -d)"; GHSWEEPR="$GHSWEEPH/repo"; _dest_repo "$GHSWEEPR"
git -C "$GHSWEEPR" remote add origin 'https://github.com/user/dotfiles.git'
printf '{"schemaVersion":1,"destinations":[]}\n' >"$GHSWEEPH/destinations.json"
GHSWEEP_BIN="$GHSWEEPH/fake-bin"; mkdir -p "$GHSWEEP_BIN"
cat >"$GHSWEEP_BIN/git" <<EOF
#!/bin/bash
if [[ " \$* " == *" push origin HEAD "* ]]; then
    : >>"$GHSWEEPH/git.pushes"
    printf "fatal: 'https://u:ghp_FULLTOKEN@github.com/a/b.git'\\n"
    exit 1
fi
exec "$REAL_GIT" "\$@"
EOF
chmod +x "$GHSWEEP_BIN/git"
printf '#!/bin/bash\nprintf 404\n' >"$GHSWEEP_BIN/curl"; chmod +x "$GHSWEEP_BIN/curl"
GHSWEEP_LEAKED=0
GHSWEEP_LOGGED_REDACTED=0
for GHSWEEP_CAP in 5 10 20 30 33 34 35 36 37 38 39 40 41 42 50 60 100; do
    PATH="$GHSWEEP_BIN:$PATH" HOME="$GHSWEEPH" OMABACKUP_GROUPS="$PWD/groups.default.json" \
        OMABACKUP_STATE="$GHSWEEPH/.state-$GHSWEEP_CAP" OMABACKUP_REPO="$GHSWEEPR" \
        OMABACKUP_DESTINATIONS="$GHSWEEPH/destinations.json" XDG_RUNTIME_DIR=/nonexistent \
        OMABACKUP_PUSH_OUTPUT_MAX_BYTES="$GHSWEEP_CAP" "$OB" push github >/dev/null 2>&1
    GHSWEEP_LOG="$GHSWEEPH/.state-$GHSWEEP_CAP/log/omabackup-$(date +%F).log"
    if [[ -f "$GHSWEEP_LOG" ]]; then
        command grep -qF 'ghp_FULLTOKEN' -- "$GHSWEEP_LOG" && GHSWEEP_LEAKED="$GHSWEEP_CAP"
        command grep -qF 'github.com/a/b.git' -- "$GHSWEEP_LOG" && GHSWEEP_LOGGED_REDACTED=1
    fi
done

it "no cap in the 5-100 byte range leaks the credential token into the log, through the real CLI"
[[ "$GHSWEEP_LEAKED" == 0 ]] && ok || fail "credential leaked into the log at cap=$GHSWEEP_LEAKED"

it "the logging path is genuinely exercised -- at least one cap preserves the redacted diagnostic"
[[ "$GHSWEEP_LOGGED_REDACTED" == 1 ]] && ok || fail "expected at least one cap to log the redacted (credential-free) URL, proving the log write path actually ran"

# ── review round omabackup-43 (`omabackup-rev`): head -c on git's own live
# stdout could cut git itself off via SIGPIPE before it finishes writing --
# a completed marker written by git AFTER a lot of chatter proves git ran
# to natural completion despite a cap much smaller than its own output ────
GHDRAINH="$(mktemp -d)"; GHDRAINR="$GHDRAINH/repo"; _dest_repo "$GHDRAINR"
git -C "$GHDRAINR" remote add origin 'https://github.com/user/dotfiles.git'
GHDRAIN_BIN="$GHDRAINH/fake-bin"; mkdir -p "$GHDRAIN_BIN"
GHDRAIN_MARKER="$(mktemp -u)"
cat >"$GHDRAIN_BIN/git" <<EOF
#!/bin/bash
if [[ " \$* " == *" push origin HEAD "* ]]; then
    : >>"$GHDRAINH/git.pushes"
    for i in \$(seq 1 400); do printf 'remote: progress chatter line %d\n' "\$i"; done
    printf 'reached-the-end\n' >"$GHDRAIN_MARKER"
    exit 1
fi
exec "$REAL_GIT" "\$@"
EOF
chmod +x "$GHDRAIN_BIN/git"
printf '#!/bin/bash\nprintf 404\n' >"$GHDRAIN_BIN/curl"; chmod +x "$GHDRAIN_BIN/curl"
rm -f "$GHDRAIN_MARKER"
PATH="$GHDRAIN_BIN:$PATH" OMABACKUP_REPO="$GHDRAINR" OMABACKUP_PUSH_OUTPUT_MAX_BYTES=100 bash -c '
    source lib/destinations.sh
    _log_write() { :; }
    _push_github >/dev/null
'

it "git itself is never cut off mid-write by a small output cap -- it always runs to its own natural completion"
[[ -f "$GHDRAIN_MARKER" ]] && ok || fail "expected git's own completion marker to exist; a cap that interrupts git via SIGPIPE would prevent it from ever being written"
rm -f "$GHDRAIN_MARKER"

# ── review round omabackup-43 (`omabackup-rev`): unvalidated arithmetic on
# a user-supplied cap can silently reproduce the exact head-c-negative-count
# bug this project already closed once for OMABACKUP_RESTORE_MAX_BYTES ─────
GHOVERFLOW_VAL="$(OMABACKUP_PUSH_OUTPUT_MAX_BYTES=18446744073709551614 bash -c '
    source lib/destinations.sh
    printf %s "$DEST_PUSH_OUTPUT_MAX_BYTES"
')"

it "an OMABACKUP_PUSH_OUTPUT_MAX_BYTES near the 64-bit boundary falls back to the safe default instead of wrapping negative"
assert_eq "$GHOVERFLOW_VAL" "8192"

mkdir -p "$DH6E/.state/destinations"
printf '{"schemaVersion":1,"id":"github","lastError":{"at":"now","message":"old https://breno:ghp_ERROR_TOKEN@github.com/user/dotfiles.git error"}}\n' \
    >"$DH6E/.state/destinations/github.json"
GH_OLD_STATE="$(_dest_env "$DH6E" "$DR6E" status --json)"

it "redacts credentials already present in a legacy destination state"
assert_not_contains "$GH_OLD_STATE" "ghp_ERROR_TOKEN"

# ── review round omabackup-41 (`omabackup-rev`): truncating output before
# redacting it can leak a credential fragment when the cut falls inside the
# URL's own userinfo ────────────────────────────────────────────────────────
# dest_redact_output's own regex requires the `scheme://` prefix to
# recognize a credential at all -- a truncation that removes that prefix
# while keeping `TOKEN@host/path` leaves the fragment unredacted. A long
# enough failure message ahead of the real error (git's own verbose output,
# or a wrapping shell's own noise) is all it takes.
# Found by review (round omabackup-42, `omabackup-rev`): the FIRST version of
# this test used an 8000-byte prefix under an 8192-byte cap, so the whole
# credentialed URL (~58 bytes) always fit inside what `tail -c` keeps -- it
# passed against BOTH the fixed order and the original vulnerable
# tail-then-redact order, proving nothing. The prefix and cap below are
# chosen precisely, not roughly: 500 bytes of noise + the exact URL below
# sum to 558 bytes; a 40-byte cap keeps only `CRETTOKEN@example.com/repo:
# fatal error\n` -- inside the token, past the `https://user:` prefix
# `dest_redact_output`'s own regex needs to recognize a credential at all.
# Confirmed live before landing this: run against the OLD
# `tail -c | dest_redact_output` order, this exact fixture leaks
# `CRETTOKEN` in the clear; against the fixed order, it does not.
GHTRUNCH="$(mktemp -d)"; GHTRUNCR="$GHTRUNCH/repo"; _dest_repo "$GHTRUNCR"
git -C "$GHTRUNCR" remote add origin 'https://github.com/user/dotfiles.git'
printf '{"schemaVersion":1,"destinations":[]}\n' >"$GHTRUNCH/destinations.json"
GHTRUNC_BIN="$GHTRUNCH/fake-bin"; mkdir -p "$GHTRUNC_BIN"
cat >"$GHTRUNC_BIN/git" <<EOF
#!/bin/bash
if [[ " \$* " == *" push origin HEAD "* ]]; then
    : >>"$GHTRUNCH/git.pushes"
    printf '%s' "\$(head -c 500 /dev/zero | tr '\\0' x)"
    printf 'https://user:TOPSECRETTOKEN@example.com/repo: fatal error\\n'
    exit 1
fi
exec "$REAL_GIT" "\$@"
EOF
chmod +x "$GHTRUNC_BIN/git"
printf '#!/bin/bash\nprintf 404\n' >"$GHTRUNC_BIN/curl"; chmod +x "$GHTRUNC_BIN/curl"
PATH="$GHTRUNC_BIN:$PATH" HOME="$GHTRUNCH" OMABACKUP_GROUPS="$PWD/groups.default.json" \
    OMABACKUP_STATE="$GHTRUNCH/.state" OMABACKUP_REPO="$GHTRUNCR" \
    OMABACKUP_DESTINATIONS="$GHTRUNCH/destinations.json" XDG_RUNTIME_DIR=/nonexistent \
    OMABACKUP_PUSH_OUTPUT_MAX_BYTES=40 "$OB" push github >/dev/null 2>&1

# Round omabackup-44 (both reviewers, independently): the terminal and
# .lastError.message are now safe by construction (round-43's redesign),
# so asserting against them here proves nothing about redaction -- the log
# is the only surface git's own text still reaches. Checked there instead.
GHTRUNC_LOG="$GHTRUNCH/.state/log/omabackup-$(date +%F).log"
GHTRUNC_LOG_CONTENT="$([[ -f "$GHTRUNC_LOG" ]] && cat -- "$GHTRUNC_LOG" || printf '')"

it "a credential is redacted even when it sits inside output that would otherwise be truncated mid-URL"
assert_not_contains "$GHTRUNC_LOG_CONTENT" "TOPSECRETTOKEN"
assert_not_contains "$GHTRUNC_LOG_CONTENT" "CRETTOKEN"

it "and git push really ran, so the log above holds git's own failure text"
[[ -e "$GHTRUNCH/git.pushes" ]] && ok || fail "git push was never invoked; the redaction assertions above checked nothing"

# ── review round omabackup-41 (`omabackup-rev-2`): the push's own failure
# detection silently depended on the caller's `pipefail` setting ───────────
# With `pipefail` off, `tail` (the pipe's own last stage) almost never fails
# on its own, so `$?` reflected `tail`'s harmless success instead of a
# genuinely timed-out `git`. `bin/omabackup:9` sets `set -uo pipefail`
# globally today, so this was never live in production -- but `_push_github`
# itself should not depend on that global staying true forever, the same
# self-contained standard `_artifact_manifest_file` already holds itself to.
GHPFH="$(mktemp -d)"; GHPFR="$GHPFH/repo"; _dest_repo "$GHPFR"
git -C "$GHPFR" remote add origin 'https://github.com/user/dotfiles.git'
GHPF_BIN="$GHPFH/fake-bin"; mkdir -p "$GHPF_BIN"
cat >"$GHPF_BIN/git" <<EOF
#!/bin/bash
if [[ " \$* " == *" push origin HEAD "* ]]; then
    : >>"$GHPFH/git.pushes"
    sleep 30
    exit 0
fi
exec "$REAL_GIT" "\$@"
EOF
chmod +x "$GHPF_BIN/git"
printf '#!/bin/bash\nprintf 404\n' >"$GHPF_BIN/curl"; chmod +x "$GHPF_BIN/curl"
# _push_github's own stdout ("0" on success, its error text on failure) must
# be redirected away here -- found by review (round omabackup-42,
# `omabackup-rev`): capturing it inline ahead of the trailing `printf %s $?`
# concatenates the two with no separator, so a SUCCESS ("0" printed by the
# function) followed by rc=0 ("0" printed by `printf`) produced the string
# "00" -- which `[[ "$GHPF_RC" != 0 ]]` reads as "not equal to the string 0"
# and passes, on exactly the false-success this test exists to catch.
GHPF_RC="$(PATH="$GHPF_BIN:$PATH" OMABACKUP_REPO="$GHPFR" OMABACKUP_PUSH_TIMEOUT_SEC=2 bash -c '
    set +o pipefail
    source lib/destinations.sh
    _push_github >/dev/null
    printf %s $?
')"

it "_push_github correctly reports a timed-out push as a failure even with pipefail explicitly disabled"
[[ "$GHPF_RC" == 1 ]] && ok || fail "expected exactly rc=1 with pipefail off; got '$GHPF_RC' (a silent false-success would read '00' here)"

it "and that rc=1 came from the timed-out git push, not from a refusal before it"
[[ -e "$GHPFH/git.pushes" ]] && ok || fail "git push was never invoked"

# ── review round omabackup-42 (`omabackup-rev`): redacting before truncating
# reopened the memory bound the byte cap exists to hold ────────────────────
# `dest_redact_output` is `sed`, which must buffer a complete line before it
# can emit any of it -- running it before the byte cap meant a single,
# unterminated pathological line was no longer bounded by that cap at all.
# `ulimit -v` makes this deterministic instead of "probably fine on a big
# enough machine": a real OOM here, not a slow one. 200MB, not a smaller
# size: measured directly that a 5MB line sits in a flaky boundary zone
# under this same 20MB virtual-memory limit -- sometimes `sed` allocates it
# without issue depending on process/heap layout on the day, sometimes not.
# 200MB reliably reproduces the OOM against the OLD (pre-omabackup-42)
# redact-then-truncate design across repeated runs, with no flakiness
# margin to worry about.
GHMEMH="$(mktemp -d)"; GHMEMR="$GHMEMH/repo"; _dest_repo "$GHMEMR"
git -C "$GHMEMR" remote add origin 'https://github.com/user/dotfiles.git'
GHMEM_BIN="$GHMEMH/fake-bin"; mkdir -p "$GHMEM_BIN"
cat >"$GHMEM_BIN/git" <<EOF
#!/bin/bash
if [[ " \$* " == *" push origin HEAD "* ]]; then
    : >>"$GHMEMH/git.pushes"
    head -c 200000000 /dev/zero | tr '\\0' x
    exit 1
fi
exec "$REAL_GIT" "\$@"
EOF
chmod +x "$GHMEM_BIN/git"
printf '#!/bin/bash\nprintf 404\n' >"$GHMEM_BIN/curl"; chmod +x "$GHMEM_BIN/curl"
GHMEM_RC="$(
    ulimit -v 20000
    PATH="$GHMEM_BIN:$PATH" OMABACKUP_REPO="$GHMEMR" bash -c '
        source lib/destinations.sh
        _push_github >/dev/null
        printf %s $?
    '
)"

it "_push_github stays bounded under a tight memory limit against a single 200MB unterminated line"
[[ "$GHMEM_RC" == 1 ]] && ok || fail "expected a clean rc=1 under ulimit -v 20000; got '$GHMEM_RC' (empty means the subshell itself was killed -- OOM)"

it "and that rc=1 came after git pushed its 200MB line, not from a refusal before it"
[[ -e "$GHMEMH/git.pushes" ]] && ok || fail "git push was never invoked"

# ── marketplace security review, 2026-09-06: `git push` had no timeout, and
# no cap on how much of its output this tool would hold in memory ──────────
# https://github.com/omacom/omarchy-plugin-marketplace/issues/3968#issuecomment-5560428690:
# an unavailable or hostile configured remote could hold the scheduled push
# service indefinitely, and an unbounded sideband stream grows the shell's
# own memory. Same fake-git PATH-shadow technique already established above
# in this file for the credential-redaction tests.
GHTMH="$(mktemp -d)"; GHTMR="$GHTMH/repo"; _dest_repo "$GHTMR"
git -C "$GHTMR" remote add origin 'https://github.com/user/dotfiles.git'
printf '{"schemaVersion":1,"destinations":[]}\n' >"$GHTMH/destinations.json"
GHTM_BIN="$GHTMH/fake-bin"; mkdir -p "$GHTM_BIN"
cat >"$GHTM_BIN/git" <<EOF
#!/bin/bash
if [[ " \$* " == *" push origin HEAD "* ]]; then
    : >>"$GHTMH/git.pushes"
    sleep 30
    exit 0
fi
exec "$REAL_GIT" "\$@"
EOF
chmod +x "$GHTM_BIN/git"
printf '#!/bin/bash\nprintf 404\n' >"$GHTM_BIN/curl"; chmod +x "$GHTM_BIN/curl"
GHTM_START="$(date +%s)"
GHTM_OUT="$(PATH="$GHTM_BIN:$PATH" HOME="$GHTMH" OMABACKUP_GROUPS="$PWD/groups.default.json" \
    OMABACKUP_STATE="$GHTMH/.state" OMABACKUP_REPO="$GHTMR" \
    OMABACKUP_DESTINATIONS="$GHTMH/destinations.json" XDG_RUNTIME_DIR=/nonexistent \
    OMABACKUP_PUSH_TIMEOUT_SEC=2 "$OB" push github 2>&1)"; GHTM_RC=$?
GHTM_ELAPSED="$(( $(date +%s) - GHTM_START ))"

it "a hanging git push is killed by OMABACKUP_PUSH_TIMEOUT_SEC rather than hanging push itself"
(( GHTM_ELAPSED < 10 )) && ok || fail "expected well under 10s for a 2s timeout plus kill-after, took ${GHTM_ELAPSED}s"

it "and push reports the failure, not a false success, when the git push step timed out"
[[ "$GHTM_RC" != 0 ]] && ok || fail "expected a non-zero exit; got 0 with output: $GHTM_OUT"

it "and the hanging git push was really started, so the timeout is what ended it"
[[ -e "$GHTMH/git.pushes" ]] && ok || fail "git push was never invoked"

GHOUTH="$(mktemp -d)"; GHOUTR="$GHOUTH/repo"; _dest_repo "$GHOUTR"
git -C "$GHOUTR" remote add origin 'https://github.com/user/dotfiles.git'
printf '{"schemaVersion":1,"destinations":[]}\n' >"$GHOUTH/destinations.json"
GHOUT_BIN="$GHOUTH/fake-bin"; mkdir -p "$GHOUT_BIN"
cat >"$GHOUT_BIN/git" <<EOF
#!/bin/bash
if [[ " \$* " == *" push origin HEAD "* ]]; then
    : >>"$GHOUTH/git.pushes"
    head -c 50000 /dev/zero | tr '\\0' x
    exit 1
fi
exec "$REAL_GIT" "\$@"
EOF
chmod +x "$GHOUT_BIN/git"
printf '#!/bin/bash\nprintf 404\n' >"$GHOUT_BIN/curl"; chmod +x "$GHOUT_BIN/curl"
GHOUT_OUT="$(PATH="$GHOUT_BIN:$PATH" HOME="$GHOUTH" OMABACKUP_GROUPS="$PWD/groups.default.json" \
    OMABACKUP_STATE="$GHOUTH/.state" OMABACKUP_REPO="$GHOUTR" \
    OMABACKUP_DESTINATIONS="$GHOUTH/destinations.json" XDG_RUNTIME_DIR=/nonexistent \
    OMABACKUP_PUSH_OUTPUT_MAX_BYTES=1000 "$OB" push github 2>&1)"

it "a failed push's captured output stays bounded near OMABACKUP_PUSH_OUTPUT_MAX_BYTES, not the full 50000-byte stream"
(( ${#GHOUT_OUT} < 3000 )) && ok || fail "expected well under 3000 chars for a 1000-byte cap, got ${#GHOUT_OUT}"

it "and git push really ran and wrote its 50000 bytes, so the bound above was tested"
[[ -e "$GHOUTH/git.pushes" ]] && ok || fail "git push was never invoked"

# The default timer path includes the implicit origin alongside configured
# destinations. Naming a destination is an intentional narrow retry and must
# not silently add GitHub back to that operation.
DH6D="$(mktemp -d)"; DR6D="$DH6D/repo"; _dest_repo "$DR6D"
DREMOTE6D="$DH6D/remote.git"; git init -q --bare "$DREMOTE6D"
git -C "$DR6D" remote add origin "$DREMOTE6D"
DLOCAL6D="$DH6D/local"
cat >"$DH6D/destinations.json" <<JSON
{"schemaVersion":1,"destinations":[{"id":"local","type":"dir","path":"$DLOCAL6D","keep":2}]}
JSON
_dest_env "$DH6D" "$DR6D" push >/dev/null

it "the default push set includes the implicit GitHub origin"
assert_eq "$(git -C "$DREMOTE6D" rev-list --all --count 2>/dev/null)" "1"
assert_eq "$(find "$DLOCAL6D" -maxdepth 1 -name 'omabackup-*.tar.zst' 2>/dev/null | wc -l)" "1"

DH6X="$(mktemp -d)"; DR6X="$DH6X/repo"; _dest_repo "$DR6X"
DREMOTE6X="$DH6X/remote.git"; git init -q --bare "$DREMOTE6X"
git -C "$DR6X" remote add origin "$DREMOTE6X"
DLOCAL6X="$DH6X/local"; mkdir -p "$DLOCAL6X"
cat >"$DH6X/destinations.json" <<JSON
{"schemaVersion":1,"destinations":[{"id":"local","type":"dir","path":"$DLOCAL6X","keep":2}]}
JSON
_dest_env "$DH6X" "$DR6X" push local >/dev/null

it "an explicitly named local destination skips the implicit GitHub origin"
assert_eq "$(git -C "$DREMOTE6X" rev-list --all --count 2>/dev/null)" "0"
assert_eq "$(find "$DLOCAL6X" -maxdepth 1 -name 'omabackup-*.tar.zst' 2>/dev/null | wc -l)" "1"


# ── status --json is where the panel reads this, never verify --json ─────────
# A stale NAS must never be able to fail verify: cmd_sync refuses to commit when
# verify fails, so a disconnected drive would block the source of truth itself.
DSTATUS="$(_dest_env "$DH2" "$DR2" status --json)"

it "status --json reports each destination"
assert_contains "$(printf '%s' "$DSTATUS" | jq -r '.destinations[]?.id' 2>/dev/null)" "nas"

it "with the state the panel needs to draw it"
assert_eq "$(printf '%s' "$DSTATUS" | jq -r '[.destinations[] | select(has("lastSuccess") and has("enabled"))] | length > 0' 2>/dev/null)" "true"

# Issue #15 asked for the record to show in status and verify. Only the host is
# shown: the path of a remote can carry more than anyone meant to publish.
TRS1="$(mktemp -d)"; _gate_fixture "$TRS1" 'ssh://u:tok3n@nas.lan/secret-path/backup.git' 404
TRS1_BEFORE="$(_dest_env "$TRS1" "$TRS1/repo" status --json | jq -c '.config.github.trust' 2>/dev/null)"
_gate_accept "$TRS1" >/dev/null
TRS1_AFTER="$(_dest_env "$TRS1" "$TRS1/repo" status --json | jq -c '.config.github.trust' 2>/dev/null)"

it "status --json says untrusted, by host, before the origin is accepted"
assert_eq "$(jq -r '.state' <<<"$TRS1_BEFORE")" "untrusted"
assert_eq "$(jq -r '.hosts | join(",")' <<<"$TRS1_BEFORE")" "nas.lan"

it "status --json reports an accepted origin by host and accept time, never by URL"
assert_eq "$(jq -r '.state' <<<"$TRS1_AFTER")" "trusted"
assert_eq "$(jq -r '.accepted | type' <<<"$TRS1_AFTER")" "number"
assert_not_contains "$TRS1_AFTER" "secret-path"
assert_not_contains "$TRS1_AFTER" "tok3n"

TRS1_VERIFY="$(_dest_env "$TRS1" "$TRS1/repo" verify)"

it "verify shows an accepted origin as trusted by you, not proven private"
assert_contains "$TRS1_VERIFY" "origin at nas.lan is trusted by you, not proven private"
assert_not_contains "$TRS1_VERIFY" "secret-path"

TRS2="$(mktemp -d)"; _gate_fixture "$TRS2" 'ssh://nas.lan/backup.git' 404
TRS2_JSON="$(_dest_env "$TRS2" "$TRS2/repo" verify --json)"

it "verify warns, and never fails, when origin is not GitHub and not accepted"
assert_eq "$(jq -r '[.findings[] | select(.group == "remote")] | map(.level) | join(",")' <<<"$TRS2_JSON" 2>/dev/null)" "warn"
assert_eq "$(jq -r '[.findings[] | select(.group == "remote" and .level == "fail")] | length' <<<"$TRS2_JSON" 2>/dev/null)" "0"

it "verify --json stays clear of destinations -- a dead NAS cannot fail coverage"
assert_eq "$(_dest_env "$DH5" "$DR5" verify --json | jq -r '.findings[]? | select(.group=="push" or .group=="destinations") | .group' 2>/dev/null)" ""

# A manifest that passes on its own merits, so the only thing under test is
# whether the broken destination above can drag verify down with it. cmd_sync
# refuses to commit when verify fails, so if it could, a disconnected drive
# would block the source of truth -- the inverse of what §3 promises.
DG7="$DH5/minimal.json"
mkdir -p "$DH5/.config/app"; printf 'x\n' >"$DH5/.config/app/f.txt"
cat >"$DG7" <<'JSON'
{"schemaVersion":1,"supportedTargets":["4.*"],"groups":[
 {"id":"app","label":"App","mode":"copy","coupled":false,"critical":false,"paths":["~/.config/app"]}]}
JSON
HOME="$DH5" OMABACKUP_GROUPS="$DG7" OMABACKUP_STATE="$DH5/.state" OMABACKUP_REPO="$DR5" \
    OMABACKUP_DESTINATIONS="$DH5/destinations.json" XDG_RUNTIME_DIR=/nonexistent \
    "$OB" verify >/dev/null 2>&1
DRC7=$?

it "and a destination in error leaves verify's exit code alone"
[[ $DRC7 -eq 0 ]] && ok || fail "a broken destination made verify fail (exit $DRC7)"

# ── the stamp has to survive contact with _push_dir ─────────────────────────
# It did not. `_push_dir` created `.omabackup-destination` in whatever directory
# the config named, and *then* pruned -- so the protection documented as "the
# rule that matters most" stamped its own permission on the way in. The spec
# above never caught it because it calls prune_bundles directly and never goes
# through the driver, which is the same green-but-proves-nothing failure this
# suite has hit three times now.
#
# The rule now: a directory holding files this tool did not put there is never
# stamped, so it is never pruned. A NAS folder shared with real data keeps
# receiving bundles and simply never has anything deleted from it.
PH="$(mktemp -d)"; PR="$PH/repo"; _dest_repo "$PR"
PDOCS="$PH/somebodys-documents"; mkdir -p "$PDOCS"
printf 'a thesis\n' >"$PDOCS/thesis.odt"
printf 'x\n' >"$PDOCS/omabackup-$HOSTN-20200101-000000.tar.zst"
printf 'x\n' >"$PDOCS/omabackup-$HOSTN-20200102-000000.tar.zst"
cat >"$PH/destinations.json" <<JSON
{"schemaVersion":1,"destinations":[{"id":"oops","type":"dir","path":"$PDOCS","keep":1}]}
JSON
_dest_env "$PH" "$PR" push oops >/dev/null

it "a directory with unrelated content is never stamped"
[[ ! -f "$PDOCS/.omabackup-destination" ]] \
    && ok || fail "the driver stamped its own permission to delete"

it "so nothing in a wrongly-configured directory is deleted"
assert_eq "$(find "$PDOCS" -maxdepth 1 -name "omabackup-$HOSTN-*.tar.zst" | wc -l)" "3"

it "and the unrelated file is untouched"
[[ -f "$PDOCS/thesis.odt" ]] && ok || fail "deleted a file that was never ours"

it "the bundle still arrives -- refusing to prune is not refusing to back up"
[[ -n "$(find "$PDOCS" -maxdepth 1 -newer "$PDOCS/thesis.odt" -name 'omabackup-*.tar.zst' 2>/dev/null)" ]] \
    && ok || fail "nothing was written"

# ── an empty directory is ours to own ───────────────────────────────────────
QH="$(mktemp -d)"; QR="$QH/repo"; _dest_repo "$QR"
QNAS="$QH/nas"
cat >"$QH/destinations.json" <<JSON
{"schemaVersion":1,"destinations":[{"id":"nas","type":"dir","path":"$QNAS","keep":1}]}
JSON
_dest_env "$QH" "$QR" push nas >/dev/null

it "a fresh directory is stamped and managed normally"
[[ -f "$QNAS/.omabackup-destination" ]] && ok || fail "a directory we created was not stamped"

# A dangling stamp link is not `-f`, so the old direct redirect followed it and
# created a file outside the shared destination. It is hidden, which means the
# ownership gate otherwise lets it through; the stamp writer itself must not
# follow either the final name or its predictable temporary name.
STH="$(mktemp -d)"; STR="$STH/repo"; _dest_repo "$STR"
STNAS="$STH/nas"; STOUT="$STH/outside"; mkdir -p "$STNAS" "$STOUT"
ln -s "$STOUT/victim" "$STNAS/.omabackup-destination"
cat >"$STH/destinations.json" <<JSON
{"schemaVersion":1,"destinations":[{"id":"nas","type":"dir","path":"$STNAS","keep":1}]}
JSON
_dest_env "$STH" "$STR" push nas >/dev/null

it "a dangling destination stamp does not redirect a write outside the destination"
[[ ! -e "$STOUT/victim" ]] && ok || fail "the stamp redirect created $STOUT/victim"

it "and the dangling stamp is not treated as an ownership grant"
[[ -L "$STNAS/.omabackup-destination" ]] && ok || fail "the untrusted stamp was replaced"

# The final stamp guard is not enough by itself: a symlink planted at the
# predictable temporary name must never be opened after an unlink failure.
TFH="$(mktemp -d)"; TFR="$TFH/repo"; _dest_repo "$TFR"
TFNAS="$TFH/nas"; TFOUT="$TFH/outside"; TFBIN="$TFH/bin"; mkdir -p "$TFNAS" "$TFOUT" "$TFBIN"
printf 'bundle\n' >"$TFH/bundle.tar.zst"
printf 'unchanged\n' >"$TFOUT/victim"
TFSTAMP="$TFNAS/.omabackup-destination.tmp"
ln -s "$TFOUT/victim" "$TFSTAMP"
cat >"$TFBIN/rm" <<'SH'
#!/bin/bash
last="${!#}"
if [[ "$last" == "$OMABACKUP_TEST_STAMP_TMP" ]]; then
    exit 1
fi
exec /usr/bin/rm "$@"
SH
chmod +x "$TFBIN/rm"
cat >"$TFH/destinations.json" <<JSON
{"schemaVersion":1,"destinations":[{"id":"nas","type":"dir","path":"$TFNAS","keep":1}]}
JSON
TFRC=0
PATH="$TFBIN:$PATH" OMABACKUP_TEST_STAMP_TMP="$TFSTAMP" DESTINATIONS_FILE="$TFH/destinations.json" \
    bash -c 'source lib/bundle.sh; source lib/destinations.sh; _push_dir "nas" "$1" "omabackup-stamp-temp.tar.zst"' \
    _ "$TFH/bundle.tar.zst" >/dev/null 2>&1 || TFRC=$?

it "a failed stamp-temp unlink never writes through the planted symlink"
[[ $TFRC -eq 0 && "$(cat "$TFOUT/victim")" == unchanged ]] \
    && ok || fail "the failed unlink still redirected the stamp write"

# ── a hostname is not a regular expression ─────────────────────────────────
# ${host} went raw into the ERE, so a dot -- ordinary in a hostname -- matches
# any character and widens retention to other machines' bundles.
it "a hostname with a regex metacharacter does not match another host"
MH="$(mktemp -d)/nas"; mkdir -p "$MH"
printf 'stamped\n' >"$MH/.omabackup-destination"
printf 'x\n' >"$MH/omabackup-my.box-20200101-000000.tar.zst"
printf 'x\n' >"$MH/omabackup-my.box-20200102-000000.tar.zst"
printf 'x\n' >"$MH/omabackup-myxbox-20200101-000000.tar.zst"   # a DIFFERENT machine
OMABACKUP_ROOT="$PWD" bash -c '
  source lib/bundle.sh; source lib/destinations.sh
  prune_bundles "$1" "my.box" 1' _ "$MH" >/dev/null 2>&1
[[ -f "$MH/omabackup-myxbox-20200101-000000.tar.zst" ]] \
    && ok || fail "the dot matched any character and ate another host's backup"

# ── the two regexes must agree on our own filename ─────────────────────────
# They did not. Adding the short sha to the published name updated the pattern
# retention deletes by and left the one _dir_is_ours uses to decide ownership
# behind, so a folder holding this tool's own bundles read as foreign: never
# stamped, therefore never pruned, therefore growing forever. The realistic
# case is the one the specs above already promise -- two machines sharing a
# NAS folder, the second arriving to find the first's bundles.
SH2="$(mktemp -d)"; SR2="$SH2/repo"; _dest_repo "$SR2"
SNAS2="$SH2/nas"; mkdir -p "$SNAS2"
printf 'x\n' >"$SNAS2/omabackup-otherbox-20200101-000000-0123456789ab.tar.zst"
cat >"$SH2/destinations.json" <<JSON
{"schemaVersion":1,"destinations":[{"id":"nas","type":"dir","path":"$SNAS2","keep":1}]}
JSON
_dest_env "$SH2" "$SR2" push nas >/dev/null

it "a folder holding only omabackup bundles is recognised as ours"
[[ -f "$SNAS2/.omabackup-destination" ]] \
    && ok || fail "our own sha-suffixed filename read as a foreign file"

it "and the other machine's bundle is still not deleted"
[[ -f "$SNAS2/omabackup-otherbox-20200101-000000-0123456789ab.tar.zst" ]] \
    && ok || fail "pruned another host"

# ── our own leftovers must not lock us out of our own directory ────────────
# _push_dir writes "<name>.tmp" and then renames. An interrupted push leaves
# that .tmp behind, and _dir_is_ours counted it as a foreign file -- so the
# directory read as somebody else's forever after, and retention silently
# stopped running there. The tool poisoning its own destination.
TH="$(mktemp -d)"; TR="$TH/repo"; _dest_repo "$TR"
TNAS="$TH/nas"; mkdir -p "$TNAS"
printf 'half-written\n' >"$TNAS/omabackup-$HOSTN-20200101-000000-abc123456789.tar.zst.tmp"
cat >"$TH/destinations.json" <<JSON
{"schemaVersion":1,"destinations":[{"id":"nas","type":"dir","path":"$TNAS","keep":1}]}
JSON
_dest_env "$TH" "$TR" push nas >/dev/null

it "an interrupted write of our own does not make the directory foreign"
[[ -f "$TNAS/.omabackup-destination" ]] \
    && ok || fail "our own .tmp locked us out of our own destination"

it "and the stale .tmp is cleaned up rather than left to accumulate"
[[ -z "$(find "$TNAS" -maxdepth 1 -name '*.tar.zst.tmp' 2>/dev/null)" ]] \
    && ok || fail "the leftover is still there"

# ── filesystem machinery is not somebody's documents ───────────────────────
# A NAS share or a synced folder carries .snapshots, .Trash-1000, .stfolder.
# Treating those as foreign content meant retention never ran on exactly the
# kind of directory this feature exists for.
UH="$(mktemp -d)"; UR="$UH/repo"; _dest_repo "$UR"
UNAS="$UH/nas"; mkdir -p "$UNAS/.snapshots" "$UNAS/.stfolder"
cat >"$UH/destinations.json" <<JSON
{"schemaVersion":1,"destinations":[{"id":"nas","type":"dir","path":"$UNAS","keep":1}]}
JSON
_dest_env "$UH" "$UR" push nas >/dev/null

it "hidden filesystem machinery does not mark the directory as somebody else's"
[[ -f "$UNAS/.omabackup-destination" ]] \
    && ok || fail ".snapshots blocked a legitimate NAS destination"

# ── but visible content someone put there still does ──────────────────────
VH="$(mktemp -d)"; VR="$VH/repo"; _dest_repo "$VR"
VDOCS="$VH/documents"; mkdir -p "$VDOCS/holiday-photos"
cat >"$VH/destinations.json" <<JSON
{"schemaVersion":1,"destinations":[{"id":"oops","type":"dir","path":"$VDOCS","keep":1}]}
JSON
_dest_env "$VH" "$VR" push oops >/dev/null

it "a directory holding someone's own folders is still refused"
[[ ! -f "$VDOCS/.omabackup-destination" ]] \
    && ok || fail "stamped a directory full of somebody's work"

# ── nothing is deleted before we know the directory is ours ────────────────
# _push_dir cleared `*.tar.zst.tmp` right after mkdir -- before _dir_is_ours had
# said anything. Point the config at somebody's folder and the tool deleted
# their half-written archives on the way in, which is the exact failure the
# stamp exists to prevent, happening one line above the stamp.
WH="$(mktemp -d)"; WR="$WH/repo"; _dest_repo "$WR"
WDOCS="$WH/somebodys-folder"; mkdir -p "$WDOCS"
printf 'their work\n' >"$WDOCS/thesis.odt"
printf 'their partial download\n' >"$WDOCS/something.tar.zst.tmp"
cat >"$WH/destinations.json" <<JSON
{"schemaVersion":1,"destinations":[{"id":"oops","type":"dir","path":"$WDOCS","keep":1}]}
JSON
_dest_env "$WH" "$WR" push oops >/dev/null

it "a stranger's .tmp file is not deleted from an unowned directory"
[[ -f "$WDOCS/something.tar.zst.tmp" ]] \
    && ok || fail "deleted a half-written file belonging to somebody else"

it "and their real file is untouched too"
[[ -f "$WDOCS/thesis.odt" ]] && ok || fail "deleted their work"

# ── but our own leftovers are still cleared where we do own the place ──────
OH="$(mktemp -d)"; OR="$OH/repo"; _dest_repo "$OR"
ONAS="$OH/nas"; mkdir -p "$ONAS"
printf 'ours, interrupted\n' >"$ONAS/omabackup-$HOSTN-20200101-000000-abc123456789.tar.zst.tmp"
cat >"$OH/destinations.json" <<JSON
{"schemaVersion":1,"destinations":[{"id":"nas","type":"dir","path":"$ONAS","keep":1}]}
JSON
_dest_env "$OH" "$OR" push nas >/dev/null

it "our own interrupted write is still cleaned up in a directory we own"
[[ -z "$(find "$ONAS" -maxdepth 1 -name '*.tar.zst.tmp' 2>/dev/null)" ]] \
    && ok || fail "our leftover survived"

# ── two bundles in the same second: keep the newer format ──────────────────
# Retention sorts by filename descending. Within one second that decides by the
# suffix, and a legacy name (written before bundles carried a short sha) sorts
# AFTER the sha'd one -- so `sort -r` kept the legacy file and pruned the newer.
SSH="$(mktemp -d)/nas"; mkdir -p "$SSH"
printf 'stamped\n' >"$SSH/.omabackup-destination"
printf 'older format\n' >"$SSH/omabackup-h-20260101-120000.tar.zst"
printf 'newer format\n' >"$SSH/omabackup-h-20260101-120000-aaaaaaaaaaaa.tar.zst"
OMABACKUP_ROOT="$PWD" bash -c '
  source lib/bundle.sh; source lib/destinations.sh
  prune_bundles "$1" "h" 1' _ "$SSH" >/dev/null 2>&1

it "the one kept in a tie is the sha-suffixed name, not the legacy one"
[[ -f "$SSH/omabackup-h-20260101-120000-aaaaaaaaaaaa.tar.zst" ]] \
    && ok || fail "pruned the newer format and kept the older"

it "and the older one is the one removed"
[[ ! -e "$SSH/omabackup-h-20260101-120000.tar.zst" ]] \
    && ok || fail "kept both, or removed the wrong one"

# ── a hostname that looks like a timestamp ─────────────────────────────────
# The sort key took the FIRST `-YYYYMMDD-HHMMSS` in the filename, so a host
# whose own name carries that shape hijacked the extraction and retention
# ordered by the wrong field.
#
# The formats have to be MIXED for this to discriminate. Two legacy names sort
# correctly on the whole filename even with the key broken -- the first version
# of this spec used two, so it passed against the bug it was written for. With
# one legacy and one sha'd name every entry shares the hostname's stamp, the
# tie falls to the format column, and the older sha'd bundle wins.
HNH="$(mktemp -d)/nas"; mkdir -p "$HNH"
printf 'stamped\n' >"$HNH/.omabackup-destination"
HN='box-20200101-000000'
printf 'older\n' >"$HNH/omabackup-$HN-20260101-120000-aaaaaaaaaaaa.tar.zst"
printf 'newer\n' >"$HNH/omabackup-$HN-20260102-120000.tar.zst"
OMABACKUP_ROOT="$PWD" bash -c '
  source lib/bundle.sh; source lib/destinations.sh
  prune_bundles "$1" "$2" 1' _ "$HNH" "$HN" >/dev/null 2>&1

it "a host whose name contains a timestamp still prunes by the real one"
[[ -f "$HNH/omabackup-$HN-20260102-120000.tar.zst" ]] \
    && ok || fail "kept the older bundle -- the hostname hijacked the sort key"

it "and the older one is what went"
[[ ! -e "$HNH/omabackup-$HN-20260101-120000-aaaaaaaaaaaa.tar.zst" ]] \
    && ok || fail "removed the wrong file, or neither"

# ── a walk that stopped partway is not a listing ────────────────────────────
# mapfile through a process substitution threw find's status away, so a walk
# that stopped -- an unreadable subdirectory, a mount going away -- produced a
# partial list, and retention then decided which files were "oldest" from a
# fraction of what was there. Deleting on a partial reading of a backup
# directory is the one thing this function must never do.
PWH="$(mktemp -d)/dest"; mkdir -p "$PWH"
printf 'stamped\n' >"$PWH/.omabackup-destination"
printf 'older\n' >"$PWH/omabackup-h-20260101-120000.tar.zst"
printf 'newer\n' >"$PWH/omabackup-h-20260102-120000.tar.zst"
mkdir -p "$PWH/../stub"; PWSTUB="$(cd "$PWH/.." && pwd)/stub"
printf '#!/bin/bash\nexit 1\n' >"$PWSTUB/find"; chmod +x "$PWSTUB/find"
PWRC=0
PATH="$PWSTUB:$PATH" bash -c 'source lib/bundle.sh; source lib/destinations.sh
    prune_bundles "$1" h 1' _ "$PWH" >/dev/null 2>&1 || PWRC=$?

it "a find that fails makes prune refuse rather than report nothing removed"
[[ $PWRC -ne 0 ]] && ok || fail "reported success on a directory it could not list"

it "and nothing was deleted on the strength of a listing it never got"
assert_eq "$(ls "$PWH" | grep -c 'tar.zst')" "2"

# ── a prune failure during push is not swallowed to /dev/null ───────────────
# `removed="$(prune_bundles ... 2>/dev/null)" || removed=0` treated a real
# retention failure exactly like "nothing needed pruning" -- the new copy
# still lands (correctly: a retention hiccup should not turn into a backup
# outage), but the failure itself vanished with no diagnostic anywhere.
PFH="$(mktemp -d)"; PFR="$PFH/repo"; _dest_repo "$PFR"
PFNAS="$PFH/nas"; mkdir -p "$PFNAS"
printf 'stamped\n' >"$PFNAS/.omabackup-destination"
printf 'old\n' >"$PFNAS/omabackup-$(hostname 2>/dev/null || echo host)-20260101-120000.tar.zst"
cat >"$PFH/destinations.json" <<JSON
{"schemaVersion":1,"destinations":[{"id":"nas","type":"dir","path":"$PFNAS","keep":1}]}
JSON
mkdir -p "$PFH/stub"
printf '#!/bin/bash\nexit 2\n' >"$PFH/stub/sort"; chmod +x "$PFH/stub/sort"
PFOUT="$(PATH="$PFH/stub:$PATH" _dest_env "$PFH" "$PFR" push nas)"

it "the push itself still succeeds -- a retention hiccup is not a backup outage"
assert_contains "$PFOUT" "✓"

it "and the prune failure is visible, not silently discarded"
assert_contains "$PFOUT" "could not order"

# ── _push_dir must not follow a pre-planted symlink at its own temp path ────
# cp, given an existing symlink at the destination, follows it and writes
# THROUGH to whatever it points at -- confirmed directly. A `dir` destination
# is exactly the kind of path another process could plant something at
# first: a NAS mount, a removable drive, anything shared. A symlink
# pre-planted at the exact "<name>.tar.zst.tmp" path this function is about
# to write to, pointing anywhere this process can write, had its target
# silently overwritten with bundle content instead of the destination
# gaining a bundle.
PDH="$(mktemp -d)"
mkdir -p "$PDH/dir" "$PDH/outside"
printf 'sensitive\n' >"$PDH/outside/victim.txt"
ln -s "$PDH/outside/victim.txt" "$PDH/dir/omabackup-test-bundle.tar.zst.tmp"
printf 'bundle-content\n' >"$PDH/bundle.tar.zst"
cat >"$PDH/destinations.json" <<JSON
{"schemaVersion":1,"destinations":[{"id":"nas","type":"dir","path":"$PDH/dir","keep":5}]}
JSON

it "_push_dir does not write through a symlink planted at its temp path"
DESTINATIONS_FILE="$PDH/destinations.json" bash -c '
    source lib/bundle.sh; source lib/destinations.sh
    _push_dir "nas" "$1" "omabackup-test-bundle.tar.zst"
' _ "$PDH/bundle.tar.zst" >/dev/null 2>&1
assert_eq "$(cat "$PDH/outside/victim.txt")" "sensitive"

it "and the destination gained a real bundle, not a redirected write"
assert_eq "$(cat "$PDH/dir/omabackup-test-bundle.tar.zst" 2>/dev/null)" "bundle-content"

# --remove-destination protects the temporary name only. Between its copy and
# the final rename, a shared destination can replace the final name with a
# directory or a symlink to one. Plain mv then treats that name as a directory
# and nests the .tmp inside it; it neither replaces the final name nor leaves
# the bundle where this function promises it did.
PDFH="$(mktemp -d)"
mkdir -p "$PDFH/dir" "$PDFH/outside/redirected"
ln -s "$PDFH/outside/redirected" "$PDFH/dir/omabackup-final-bundle.tar.zst"
printf 'final-bundle-content\n' >"$PDFH/bundle.tar.zst"
cat >"$PDFH/destinations.json" <<JSON
{"schemaVersion":1,"destinations":[{"id":"nas","type":"dir","path":"$PDFH/dir","keep":5}]}
JSON
PDFRC=0
DESTINATIONS_FILE="$PDFH/destinations.json" bash -c '
    source lib/bundle.sh; source lib/destinations.sh
    _push_dir "nas" "$1" "omabackup-final-bundle.tar.zst"
' _ "$PDFH/bundle.tar.zst" >/dev/null 2>&1 || PDFRC=$?

it "_push_dir replaces a final symlink-to-directory instead of nesting its temp file"
[[ $PDFRC -eq 0 && -f "$PDFH/dir/omabackup-final-bundle.tar.zst" && ! -L "$PDFH/dir/omabackup-final-bundle.tar.zst" ]] \
    && ok || fail "the final path was treated as a directory instead of one file name"

it "and does not publish the temp file inside the symlink target"
[[ ! -e "$PDFH/outside/redirected/omabackup-final-bundle.tar.zst.tmp" ]] \
    && ok || fail "mv nested the temp file through the final symlink"

# ── _dir_is_ours must not answer "yes" from a walk that stopped partway ─────
# `done < <(find "$dir" -mindepth 1 -maxdepth 1 -print0 2>/dev/null)` had no
# `wait "$!"` afterward -- a walk that stopped early (an unreadable entry, a
# vanishing mount) enumerated fewer entries than the directory actually
# holds, and everything seen up to that point reading as "ours" answered yes
# for the whole directory. This gates the retention stamp -- described two
# functions away as "the rule that matters most" -- so a false yes here is
# not a smaller mistake than a false no.
DIH="$(mktemp -d)/nas"; mkdir -p "$DIH"
printf 'x\n' >"$DIH/omabackup-my.box-20200101-000000-abc123456789.tar.zst"
DISTUB="$(mktemp -d)"
cat >"$DISTUB/find" <<STUB
#!/bin/bash
printf '%s\0' "$DIH/omabackup-my.box-20200101-000000-abc123456789.tar.zst"
exit 9
STUB
chmod +x "$DISTUB/find"

it "_dir_is_ours refuses when its own walk fails, rather than answering yes"
PATH="$DISTUB:$PATH" bash -c '
    source lib/bundle.sh; source lib/destinations.sh
    _dir_is_ours "$1" "irrelevant"
' _ "$DIH" >/dev/null 2>&1 \
    && fail "answered yes from a walk that stopped partway" || ok

# ── an unparseable destinations.json is refused, not read as "nothing wrong" ─
# `bad="$(jq ... 2>/dev/null)"` had its own status discarded -- a
# destinations.json this cannot even PARSE (not just an unknown field)
# produced the same empty $bad a genuinely clean file does, and
# `[[ -z "$bad" ]] && return 0` read "could not check" as "checked fine".
# A PoC ({not-json) confirmed assert_destinations_understood returned 0
# silently.
DJH="$(mktemp -d)"
printf '{not-json' >"$DJH/destinations.json"

it "assert_destinations_understood refuses when destinations.json is not valid JSON"
bash -c '
    source lib/destinations.sh
    DESTINATIONS_FILE="$1"
    assert_destinations_understood
' _ "$DJH/destinations.json" >/dev/null 2>&1 \
    && fail "returned success against unparseable JSON" || ok

# ── prune_bundles' own rm failure is reflected in its return status ─────────
# `rm -f -- "$dir/$f" && removed=$((removed + 1))` only ever counted a
# SUCCESSFUL removal; the function's own return status, falling through to
# `printf '%s' "$removed"`, was always 0 regardless of whether a removal
# that SHOULD have happened actually failed. A PoC (rm stubbed to always
# fail, three bundles, keep=1) confirmed the result: removed=0, rc=0 --
# indistinguishable from "nothing needed pruning".
PBH="$(mktemp -d)"
touch "$PBH/.omabackup-destination"
touch -d "2020-01-01 00:00:00" "$PBH/omabackup-myhost-20200101-000000-abc111111111.tar.zst"
touch -d "2020-01-02 00:00:00" "$PBH/omabackup-myhost-20200102-000000-abc222222222.tar.zst"
touch -d "2020-01-03 00:00:00" "$PBH/omabackup-myhost-20200103-000000-abc333333333.tar.zst"
mkdir -p "$PBH/stub"
printf '#!/bin/bash\nexit 1\n' >"$PBH/stub/rm"; chmod +x "$PBH/stub/rm"

it "prune_bundles refuses when its own rm fails, rather than reporting a clean prune"
PATH="$PBH/stub:$PATH" bash -c '
    source lib/destinations.sh
    prune_bundles "$1" myhost 1 >/dev/null
' _ "$PBH" \
    && fail "prune_bundles reported success despite rm failing" || ok

# ── a dir destination receives the bundle readable by its owner only ────────
# cp gives a new file the source's mode filtered by the umask. A 0644 bundle
# under the usual 022 landed 0644 in a NAS mount or a removable drive, where
# other local users can read the whole dotfiles history (marketplace review on
# 55c0314). The copy is created private, not tightened after it exists.
PMD="$(mktemp -d)"
mkdir -p "$PMD/dir"
printf 'bundle-content\n' >"$PMD/bundle.tar.zst"; chmod 644 "$PMD/bundle.tar.zst"
cat >"$PMD/destinations.json" <<JSON
{"schemaVersion":1,"destinations":[{"id":"nas","type":"dir","path":"$PMD/dir","keep":5}]}
JSON
(umask 022; DESTINATIONS_FILE="$PMD/destinations.json" bash -c '
    source lib/bundle.sh; source lib/destinations.sh
    _push_dir "nas" "$1" "omabackup-mode-bundle.tar.zst"
' _ "$PMD/bundle.tar.zst" >/dev/null 2>&1)

it "_push_dir lands a 0644 bundle as 0600 under a 022 umask"
assert_eq "$(stat -c %a "$PMD/dir/omabackup-mode-bundle.tar.zst" 2>/dev/null)" "600"

# The copies an older version already left 0644 in a destination it owns stay
# readable until retention reaches them, and never in a directory without the
# stamp. A push tightens its own earlier bundles there, best effort: a drive
# that cannot chmod (vfat) must not turn this into a failed push.
PMO="$(mktemp -d)"
mkdir -p "$PMO/dir"
printf 'nas\nhost\n' >"$PMO/dir/.omabackup-destination"
printf 'old\n' >"$PMO/dir/omabackup-host-20200101-000000-abc111111111.tar.zst"
chmod 644 "$PMO/dir/omabackup-host-20200101-000000-abc111111111.tar.zst"
printf 'mine\n' >"$PMO/dir/notes.txt"; chmod 644 "$PMO/dir/notes.txt"
printf 'bundle-content\n' >"$PMO/bundle.tar.zst"
cat >"$PMO/destinations.json" <<JSON
{"schemaVersion":1,"destinations":[{"id":"nas","type":"dir","path":"$PMO/dir","keep":5}]}
JSON
(umask 022; DESTINATIONS_FILE="$PMO/destinations.json" bash -c '
    source lib/bundle.sh; source lib/destinations.sh
    _push_dir "nas" "$1" "omabackup-host-20200102-000000-abc222222222.tar.zst"
' _ "$PMO/bundle.tar.zst" >/dev/null 2>&1)

it "a push tightens the 0644 bundles an older version left in a destination it owns"
assert_eq "$(stat -c %a "$PMO/dir/omabackup-host-20200101-000000-abc111111111.tar.zst")" "600"

it "and leaves a file that is not one of its bundles alone"
assert_eq "$(stat -c %a "$PMO/dir/notes.txt")" "644"

PMF="$(mktemp -d)"
mkdir -p "$PMF/dir" "$PMF/stub"
printf 'nas\nhost\n' >"$PMF/dir/.omabackup-destination"
printf 'old\n' >"$PMF/dir/omabackup-host-20200101-000000-abc111111111.tar.zst"
printf 'bundle-content\n' >"$PMF/bundle.tar.zst"
printf '#!/bin/bash\nexit 1\n' >"$PMF/stub/chmod"; chmod +x "$PMF/stub/chmod"
cat >"$PMF/destinations.json" <<JSON
{"schemaVersion":1,"destinations":[{"id":"nas","type":"dir","path":"$PMF/dir","keep":5}]}
JSON
PMFRC=0
PATH="$PMF/stub:$PATH" DESTINATIONS_FILE="$PMF/destinations.json" bash -c '
    source lib/bundle.sh; source lib/destinations.sh
    _push_dir "nas" "$1" "omabackup-host-20200102-000000-abc222222222.tar.zst"
' _ "$PMF/bundle.tar.zst" >/dev/null 2>&1 || PMFRC=$?

it "a destination where chmod fails still receives the push"
[[ $PMFRC -eq 0 && -f "$PMF/dir/omabackup-host-20200102-000000-abc222222222.tar.zst" ]] \
    && ok || fail "push failed (rc $PMFRC) because chmod could not run"

# find picks the old bundle and chmod resolves the name again afterwards. A
# shared destination can swap the entry for a symlink in between, and plain
# chmod follows it to whatever it names outside the destination (review
# omabackup-82). The stub swaps the selected bundle for a link to a directory
# outside, then hands over to the real chmod.
PMS="$(mktemp -d)"
mkdir -p "$PMS/dir" "$PMS/outside" "$PMS/stub"; chmod 755 "$PMS/outside"
printf 'nas\nhost\n' >"$PMS/dir/.omabackup-destination"
printf 'old\n' >"$PMS/dir/omabackup-host-20200101-000000-abc111111111.tar.zst"
chmod 644 "$PMS/dir/omabackup-host-20200101-000000-abc111111111.tar.zst"
printf 'bundle-content\n' >"$PMS/bundle.tar.zst"
cat >"$PMS/stub/chmod" <<STUB
#!/bin/bash
for a in "\$@"; do
    if [[ "\$a" == *omabackup-host-20200101-000000-abc111111111.tar.zst ]]; then
        rm -f -- "\$a"; ln -s "$PMS/outside" "\$a"
    fi
done
exec /usr/bin/chmod "\$@"
STUB
chmod +x "$PMS/stub/chmod"
cat >"$PMS/destinations.json" <<JSON
{"schemaVersion":1,"destinations":[{"id":"nas","type":"dir","path":"$PMS/dir","keep":5}]}
JSON
PMSRC=0
PATH="$PMS/stub:$PATH" DESTINATIONS_FILE="$PMS/destinations.json" bash -c '
    source lib/bundle.sh; source lib/destinations.sh
    _push_dir "nas" "$1" "omabackup-host-20200102-000000-abc222222222.tar.zst"
' _ "$PMS/bundle.tar.zst" >/dev/null 2>&1 || PMSRC=$?

it "tightening old bundles never follows an entry swapped for a symlink"
assert_eq "$(stat -c %a "$PMS/outside")" "755"

it "and the push still lands"
[[ $PMSRC -eq 0 && -f "$PMS/dir/omabackup-host-20200102-000000-abc222222222.tar.zst" ]] \
    && ok || fail "push failed (rc $PMSRC)"
