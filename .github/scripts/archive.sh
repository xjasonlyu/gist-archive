#!/usr/bin/env bash
#
# Archive a gist on a local gist/<directory> branch, keeping its original commits.
# Run by .github/workflows/archive.yml, which then pushes the branch.
set -euo pipefail
export LC_ALL=C

fail() {
  echo "::error::$*"
  exit 1
}

input() {
  jq -r --arg name "$1" '.inputs[$name] // "" | tostring' "$GITHUB_EVENT_PATH"
}

tmp="${RUNNER_TEMP:-$(mktemp -d)}"

# Accept an ID or any gist URL.
id="$(input gist_id | tr -d '[:space:]')"
id="${id%%[#?]*}"
id="${id%/}"
id="${id##*/}"
id="${id%.git}"
[[ "$id" =~ ^[0-9a-f]+$ ]] || fail "The input is not a gist ID or URL."
echo "::add-mask::$id"

# --- Metadata ---

gist="$tmp/gist.json"
comments="$tmp/comments.json"
gh api "gists/$id" > "$gist"
gh api --paginate "gists/$id/comments" | jq -s 'add // []' > "$comments"

[[ "$(jq -r '.owner.login // ""' "$gist")" == "$GITHUB_REPOSITORY_OWNER" ]] ||
  fail "This gist does not belong to $GITHUB_REPOSITORY_OWNER."

# This repository is public, and closing a pull request does not unpublish it.
[[ "$(jq -r .public "$gist")" == true ]] ||
  fail "This gist is secret. Review it and make it public first."

# The title is the description, or the first file name if there is none.
title="$(jq -r '
  (.description // "" | gsub("\\s+"; " ") | sub("^ "; "") | sub(" $"; "")) as $description
  | if $description != "" then $description else (.files | keys_unsorted[0]) end
' "$gist")"

# A name with non-ASCII letters (such as Chinese) cannot become a useful slug,
# so fall back from the description to the first file name.
dir="$(input directory)"
if [[ -z "$dir" ]]; then
  dir="$(jq -r '
    def slug:
      if gsub("[\\x00-\\x7F]"; "") | test("[\\p{L}\\p{N}]") then ""
      else ascii_downcase | gsub("[^a-z0-9]+"; "-") | sub("^-"; "") | sub("-$"; "")
      end;
    [(.description // ""), (.files | keys_unsorted[0] | sub("(?<=.)\\.[^.]+$"; ""))]
    | map(slug) | map(select(. != "")) | first // ""
  ' "$gist")"
fi
[[ "$dir" =~ ^[a-z0-9]+(-[a-z0-9]+)*$ ]] ||
  fail "No usable directory name. Run again with a lowercase, hyphenated 'directory'."
[[ ! -e "$dir" ]] || fail "The directory $dir already exists. Run again with another 'directory'."

branch="gist/$dir"
if git ls-remote --exit-code --heads origin "refs/heads/$branch" > /dev/null; then
  fail "The branch $branch already exists. Merge or delete it first."
fi

# --- History ---

git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"

base="$(git rev-parse HEAD)"
git fetch --quiet --no-tags "https://gist.github.com/$id.git" HEAD
head="$(git rev-parse FETCH_HEAD)"
if git merge-base "$base" "$head" > /dev/null; then
  fail "The history of this gist is already in this repository."
fi

# Add one commit on top of the gist that moves its whole tree into the directory.
tree="$(printf '040000 tree %s\t%s\n' "$(git rev-parse "$head^{tree}")" "$dir" | git mktree)"
moved="$(git commit-tree "$tree" -p "$head" -m "Move gist files into $dir/")"

source="https://gist.github.com/$GITHUB_REPOSITORY_OWNER/$id"
git switch --quiet -c "$branch"
git merge --quiet --no-ff --allow-unrelated-histories "$moved" \
  -m "Archive gist: $title" \
  -m "Merge the full history of $source into $dir/."

# --- Comments ---

comment_count="$(jq length "$comments")"
if ((comment_count > 0)); then
  readme="$dir/README.md"
  if [[ -n "$(find "$dir" -maxdepth 1 -iname 'README*')" ]]; then
    readme="$dir/COMMENTS.md"
  fi
  [[ ! -e "$readme" ]] || fail "$readme already exists, so the comments have nowhere to go."
  jq -r --arg title "$title" '
    "# \($title)\n\n## Comments",
    (.[] |
      "\n**\(.user.login // "ghost")**, \(.created_at[:10]):\n",
      (.body | gsub("\r"; "") | sub("\\s+$"; "") | split("\n")[]
        | if . == "" then ">" else "> \(.)" end))
  ' "$comments" > "$readme"
  git add -- "$readme"
  git commit --quiet -m "Save gist comments for $dir"
fi

# --- Contents table ---

row="| [$dir]($dir) | ${title//|/\\|} |"
DIR="$dir" ROW="$row" awk '
  /^\| \[/ {
    name = $0
    sub(/^\| \[/, "", name)
    sub(/\].*/, "", name)
    if (!done && name > ENVIRON["DIR"]) { print ENVIRON["ROW"]; done = 1 }
    in_table = 1
    print
    next
  }
  in_table && !done { print ENVIRON["ROW"]; done = 1 }
  { print }
  END {
    if (in_table && !done) { print ENVIRON["ROW"]; done = 1 }
    exit !done
  }
' README.md > "$tmp/README.md" || fail "Could not find the Contents table in README.md."
cat "$tmp/README.md" > README.md
git add README.md
git commit --quiet -m "Add $dir to README contents"

# --- Leak scan ---

# Scan every new commit. Leaks (exit code 2) only add a warning to the pull
# request, since the gist is already public. Values are redacted in the log.
leaks=false
status=0
gitleaks git --no-banner --redact --verbose --ignore-gitleaks-allow --exit-code 2 \
  --log-opts="$base..HEAD" . || status=$?
if ((status == 2)); then
  leaks=true
elif ((status != 0)); then
  fail "The leak scan could not run."
fi

# Files that contain a public IPv4 address in any version. Only a hint.
# shellcheck disable=SC2016
ips="$(
  git rev-list "$head" | xargs -I{} git grep -IowE '([0-9]{1,3}\.){3}[0-9]{1,3}' {} -- |
    cut -d: -f2- |
    grep -vE ':(0|10|127|255|169\.254|192\.168|172\.(1[6-9]|2[0-9]|3[01]))\.[0-9.]+$' |
    sed 's/:[^:]*$//' | sort -u | sed 's/.*/`&`/' | paste -sd, - | sed 's/,/, /g'
)" || true

# --- Pull request ---

body="$tmp/body.md"
{
  if [[ "$leaks" == true ]]; then
    echo "> [!CAUTION]"
    echo "> The leak scan found possible secrets. See the [workflow log]($GITHUB_SERVER_URL/$GITHUB_REPOSITORY/actions/runs/$GITHUB_RUN_ID) before merging, and revoke any that are real."
    echo
  fi
  echo "Archive $source into \`$dir/\`, with its original commits."
  echo
  echo "- Files:"
  git ls-tree --name-only -z "$head" | while IFS= read -r -d '' file; do
    echo "  - \`$file\`"
  done
  echo "- Gist commits: $(git rev-list --count "$head")"
  echo "- Comments: $comment_count${readme:+, saved in \`$readme\`}"
  echo "- Files with public IP addresses in some version: ${ips:-none found}"
  echo
  echo "Before merging, check every commit for personal data, drop comments that are not useful, and edit the description in the root \`README.md\` if needed."
  echo
  echo "> [!IMPORTANT]"
  echo "> Use **Create a merge commit**. Squash and rebase would discard the original gist commits."
} > "$body"

{
  echo "branch=$branch"
  echo "title=Archive gist: $title"
  echo "body_file=$body"
} >> "$GITHUB_OUTPUT"
